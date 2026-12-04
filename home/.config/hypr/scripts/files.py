#!/usr/bin/env python3
"""Motor do app Arquivos (quickshell/files/).

Roda como um processo que acompanha o app (`files.py serve`) e conversa por
JSON, uma mensagem por linha:
  pedido   {"id": 1, "cmd": "list", "args": {...}}
  resposta {"id": 1, "result": ...}   ou   {"id": 1, "error": "mensagem"}
  aviso    {"event": "changed" | "thumb" | "progress" | "jobdone" | "mounts" | "search", ...}

Usa o Gio (a mesma biblioteca do Nautilus): lixeira (trash:///), "abrir com",
tipos de arquivo, pendrives/discos e avisos de mudança nas pastas abertas.
Cópias, movimentos, compactação e busca rodam em segundo plano e mandam
progresso. Também dá para testar um comando só: `files.py call CMD '{"args"}'`.
"""
import hashlib
import datetime as dt
import errno
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.parse
import warnings

import gi

warnings.filterwarnings("ignore", category=DeprecationWarning)

gi.require_version("Gio", "2.0")
gi.require_version("GLib", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

from i18n import PT, _  # noqa: E402  (mensagens no idioma do sistema)

HOME = os.path.expanduser("~")
THUMBS = os.path.join(HOME, ".cache/thumbnails")
ATTRS = ("standard::name,standard::display-name,standard::type,standard::size,standard::is-hidden,"
         "standard::is-symlink,standard::content-type,standard::icon,standard::symbolic-icon,"
         "standard::target-uri,time::modified,access::can-write,access::can-execute,"
         "trash::orig-path,trash::deletion-date,unix::mode,owner::user,time::created,time::access")

_out_lock = threading.Lock()


def emit(obj):
    """Manda uma mensagem ao app (seguro entre threads)."""
    line = json.dumps(obj, ensure_ascii=False)
    with _out_lock:
        sys.stdout.write(line + "\n")
        sys.stdout.flush()


class Fail(Exception):
    pass


def gfile(path):
    return Gio.File.new_for_uri(path) if re.match(r"^[a-z]+://", path) else Gio.File.new_for_path(path)


def icon_names(icon):
    return list(icon.get_names()) if isinstance(icon, Gio.ThemedIcon) else []


# ---------------------------------------------------------------------------
# Miniaturas (padrão freedesktop: ~/.cache/thumbnails/{normal,large}/MD5.png)
# ---------------------------------------------------------------------------
def thumb_path(uri, large=True):
    return os.path.join(THUMBS, "large" if large else "normal", hashlib.md5(uri.encode()).hexdigest() + ".png")


def existing_thumb(uri, mtime):
    for large in (True, False):
        p = thumb_path(uri, large)
        if os.path.isfile(p) and os.path.getmtime(p) >= mtime:
            return p
    return None


_thumbnailers = None


def thumbnailers():
    """Lê os .thumbnailer do sistema: tipo → linha de comando."""
    global _thumbnailers
    if _thumbnailers is None:
        _thumbnailers = {}
        for d in ("/usr/share/thumbnailers", os.path.join(HOME, ".local/share/thumbnailers")):
            if not os.path.isdir(d):
                continue
            for f in sorted(os.listdir(d)):
                kf = GLib.KeyFile()
                try:
                    kf.load_from_file(os.path.join(d, f), GLib.KeyFileFlags.NONE)
                    exe = kf.get_string("Thumbnailer Entry", "Exec")
                    for mt in kf.get_string_list("Thumbnailer Entry", "MimeType"):
                        _thumbnailers.setdefault(mt, exe)
                except GLib.Error:
                    continue
    return _thumbnailers


_thumb_sem = threading.Semaphore(3)


def make_thumb(path, ctype, uri, mtime):
    """Gera a miniatura (vídeo, PDF, documento...) e avisa o app."""
    exe = thumbnailers().get(ctype)
    if not exe:
        return
    out = thumb_path(uri)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    tmp = out + f".{os.getpid()}.tmp.png"
    cmd = []
    for tok in GLib.shell_parse_argv(exe)[1]:
        tok = (tok.replace("%s", "256").replace("%u", uri).replace("%i", path).replace("%o", tmp))
        cmd.append(tok)
    with _thumb_sem:
        try:
            subprocess.run(cmd, capture_output=True, timeout=20)
            if os.path.isfile(tmp) and os.path.getsize(tmp) > 0:
                os.replace(tmp, out)
                os.utime(out, (mtime, mtime))
                emit({"event": "thumb", "path": path, "thumb": out})
        except Exception:
            pass
        finally:
            if os.path.exists(tmp):
                os.unlink(tmp)


# ---------------------------------------------------------------------------
# Etiquetas coloridas (como no macOS): guardadas no próprio arquivo, no
# atributo padrão user.xdg.tags (o mesmo do Dolphin), e num índice para a
# barra lateral listar "todos os vermelhos" sem varrer o disco.
# ---------------------------------------------------------------------------
TAGS = ["red", "orange", "yellow", "green", "blue", "purple", "gray"]
TAG_INDEX = os.path.join(HOME, ".local/share/orbe/tags.json")
_tag_lock = threading.Lock()


def tag_ok(t):
    """Etiquetas de cor (red, orange…) ou criadas pelo usuário ("c:nome")."""
    return t in TAGS or bool(re.match(r"^c:[^,\n]{1,40}$", t or ""))


def _tag_order(tags):
    return [t for t in TAGS if t in tags] + sorted(t for t in tags if t not in TAGS)


def get_tags(path):
    try:
        raw = os.getxattr(path, "user.xdg.tags").decode()
    except OSError:
        return []
    return [t for t in raw.split(",") if tag_ok(t)]


def _index():
    try:
        return json.load(open(TAG_INDEX))
    except (OSError, ValueError):
        return {}


def _save_index(idx):
    os.makedirs(os.path.dirname(TAG_INDEX), exist_ok=True)
    json.dump(idx, open(TAG_INDEX, "w"))


def cmd_tag(paths, tag, on=True):
    if not tag_ok(tag):
        raise Fail(_("Etiqueta desconhecida"))
    with _tag_lock:
        idx = _index()
        for p in paths:
            tags = [t for t in get_tags(p) if t != tag] + ([tag] if on else [])
            tags = _tag_order(set(tags))                    # ordem fixa
            try:
                if tags:
                    os.setxattr(p, "user.xdg.tags", ",".join(tags).encode())
                else:
                    os.removexattr(p, "user.xdg.tags")
            except OSError as e:
                if tags or e.errno != 61:                  # 61 = já não tinha
                    raise Fail(_("Não foi possível marcar “{}”").format(os.path.basename(p)))
            if tags:
                idx[p] = tags
            else:
                idx.pop(p, None)
        _save_index(idx)
    return True


def _tag_moved(src, dst):
    """Arquivo renomeado/movido pelo app: o índice acompanha (a etiqueta vai no arquivo)."""
    with _tag_lock:
        idx = _index()
        changed = False
        for p in list(idx):
            if p == src or p.startswith(src.rstrip("/") + "/"):
                idx[dst + p[len(src):]] = idx.pop(p)
                changed = True
        if changed:
            _save_index(idx)


def cmd_tag_counts():
    """Quantos arquivos em cada cor (confere no arquivo; o que sumiu sai do índice)."""
    with _tag_lock:
        idx = _index()
        counts = {t: 0 for t in TAGS}
        for p in list(idx):
            tags = get_tags(p) if os.path.lexists(p) else []
            if tags:
                idx[p] = tags
                for t in tags:
                    counts[t] = counts.get(t, 0) + 1
            else:
                idx.pop(p)
        _save_index(idx)
    return counts


def list_tag(tag):
    entries = []
    for p in _index():
        if os.path.lexists(p) and tag in get_tags(p):
            f = gfile(p)
            try:
                info = f.query_info(ATTRS, Gio.FileQueryInfoFlags.NONE, None)
            except GLib.Error:
                continue
            entries.append(entry(info, f.get_parent()))
    return {"path": "tag:" + tag, "uri": "tag:" + tag, "entries": entries, "parent": None,
            "writable": False, "trash": False, "tag": tag,
            "name": _({"red": "Vermelho", "orange": "Laranja", "yellow": "Amarelo", "green": "Verde",
                       "blue": "Azul", "purple": "Roxo", "gray": "Cinza"}.get(tag, tag[2:]))}


def cmd_tag_delete(tag):
    """Apaga uma etiqueta criada pelo usuário de todos os arquivos."""
    paths = [p for p, ts in _index().items() if tag in ts]
    if paths:
        cmd_tag(paths, tag, False)
    return len(paths)


# ---------------------------------------------------------------------------
# Listagem
# ---------------------------------------------------------------------------
def entry(info, parent, trash=False):
    name = info.get_name()
    child = parent.get_child(name)
    path = child.get_path() or child.get_uri()
    ctype = info.get_content_type() or ""
    is_dir = info.get_file_type() == Gio.FileType.DIRECTORY
    mtime = info.get_attribute_uint64("time::modified")
    e = {
        "name": info.get_display_name(), "path": path, "uri": child.get_uri(), "dir": is_dir,
        "size": info.get_size(), "mtime": mtime, "type": ctype,
        "desc": Gio.content_type_get_description(ctype) if ctype else "",
        "icon": icon_names(info.get_icon()) if info.get_icon() else [],
        "hidden": info.get_is_hidden() or name.startswith("."), "link": info.get_is_symlink(),
        "image": ctype.startswith("image/") and ctype not in ("image/x-xcf",),
        "thumb": None,
        "tags": get_tags(path) if child.get_path() else [],
        "ctime": info.get_attribute_uint64("time::created") or mtime,
        "atime": info.get_attribute_uint64("time::access") or mtime,
    }
    if trash:
        e["origPath"] = info.get_attribute_byte_string("trash::orig-path") or ""
        e["deleted"] = info.get_attribute_as_string("trash::deletion-date") or ""
    elif not is_dir and not e["image"] and child.get_path():
        e["thumb"] = existing_thumb(e["uri"], mtime)
        if not e["thumb"] and ctype in thumbnailers():
            e["needsThumb"] = True
    return e


def cmd_list(path, hidden=False, counts=False):
    if path.startswith("tag:"):
        return list_tag(path[4:])
    if path.startswith("recent:"):
        return list_recent()
    if path.startswith("apps:"):
        return list_apps()
    if path.startswith("smart:"):
        raise Fail(_("Pasta inteligente: use a busca"))
    f = gfile(path)
    try:
        info = f.query_info("standard::type,access::can-write,standard::display-name", 0, None)
    except GLib.Error as err:
        raise Fail(err.message)
    if info.get_file_type() != Gio.FileType.DIRECTORY:
        raise Fail(_("Não é uma pasta"))
    trash = f.get_uri().startswith("trash://")
    entries = []
    try:
        en = f.enumerate_children(ATTRS, Gio.FileQueryInfoFlags.NONE, None)
        for i in en:
            e = entry(i, f, trash)
            if hidden or not e["hidden"]:
                entries.append(e)
    except GLib.Error as err:
        raise Fail(err.message)
    # "Mostrar informações do item": quantos itens cada pasta tem
    if counts:
        for e in entries:
            if e["dir"] and e["path"].startswith("/"):
                try:
                    e["count"] = sum(1 for n in os.listdir(e["path"]) if hidden or not n.startswith("."))
                except OSError:
                    pass
    # Miniaturas que faltam: gera em segundo plano
    for e in entries:
        if e.pop("needsThumb", False):
            threading.Thread(target=make_thumb, args=(e["path"], e["type"], e["uri"], e["mtime"]), daemon=True).start()
    parent = f.get_parent()
    return {"path": f.get_path() or f.get_uri(), "uri": f.get_uri(), "entries": entries,
            "parent": (parent.get_path() or parent.get_uri()) if parent and not trash else None,
            "writable": info.get_attribute_boolean("access::can-write"), "trash": trash,
            "name": info.get_display_name()}


# ---------------------------------------------------------------------------
# Avisos de mudança nas pastas abertas
# ---------------------------------------------------------------------------
_monitors = {}


def cmd_watch(paths):
    for p in list(_monitors):
        if p not in paths:
            _monitors.pop(p).cancel()
    for p in paths:
        if p in _monitors:
            continue
        try:
            m = gfile(p).monitor_directory(Gio.FileMonitorFlags.WATCH_MOVES, None)
        except GLib.Error:
            continue
        m.set_rate_limit(400)
        m.connect("changed", lambda mon, a, b, ev, p=p: emit({"event": "changed", "path": p}))
        _monitors[p] = m
    return True


# ---------------------------------------------------------------------------
# Operações
# ---------------------------------------------------------------------------
def free_name(dest_dir, name):
    """"foto.jpg" → "foto (2).jpg" se já existir."""
    base, ext = os.path.splitext(name)
    if name.startswith(".") and ext == name:
        base, ext = name, ""
    cand, n = name, 1
    while os.path.lexists(os.path.join(dest_dir, cand)):
        n += 1
        cand = f"{base} ({n}){ext}"
    return os.path.join(dest_dir, cand)


def valid_name(name):
    name = name.strip()
    if not name or "/" in name or name in (".", "..") or "\0" in name:
        raise Fail(_("Nome inválido"))
    return name


def cmd_mkdir(dir, name=None):
    p = free_name(dir, valid_name(name or _("Nova pasta")))
    os.mkdir(p)
    return p


def cmd_newfile(dir, name=None):
    p = free_name(dir, valid_name(name or _("Novo arquivo.txt")))
    open(p, "x").close()
    return p


def cmd_rename(path, name):
    name = valid_name(name)
    dest = os.path.join(os.path.dirname(path), name)
    if os.path.lexists(dest):
        raise Fail(_("Já existe “{}” aqui").format(name))
    os.rename(path, dest)
    _tag_moved(path, dest)
    return dest


def _size_of(paths):
    total = 0
    for p in paths:
        if os.path.isdir(p) and not os.path.islink(p):
            for root, _, files in os.walk(p):
                for f in files:
                    try:
                        total += os.lstat(os.path.join(root, f)).st_size
                    except OSError:
                        pass
        else:
            try:
                total += os.lstat(p).st_size
            except OSError:
                pass
    return total


# Erros em português, sem "[Errno 13]" nem nomes de exceção (aparecem no aviso
# do Orbe Arquivos). O nome do arquivo vai junto, só o nome, não o caminho.
_ERRNO_PT = {
    errno.EACCES: "Sem permissão para mexer em “{n}”",
    errno.EPERM: "Sem permissão para mexer em “{n}”",
    errno.ENOENT: "“{n}” não existe mais (foi movido ou apagado?)",
    errno.EEXIST: "Já existe um item chamado “{n}” aqui",
    errno.ENOTEMPTY: "A pasta “{n}” não está vazia",
    errno.ENOSPC: "Disco cheio: libere espaço e tente de novo",
    errno.EROFS: "Este disco é somente leitura",
    errno.EXDEV: "Não dá para mover direto entre discos; copie e depois apague",
    errno.ENAMETOOLONG: "Nome grande demais: “{n}”",
    errno.EISDIR: "“{n}” é uma pasta",
    errno.ENOTDIR: "“{n}” não é uma pasta",
    errno.EBUSY: "“{n}” está em uso por outro programa",
    errno.EIO: "Erro de leitura no disco (o pendrive saiu?)",
    errno.ETIMEDOUT: "O dispositivo demorou demais para responder",
    errno.EHOSTUNREACH: "Sem conexão com o dispositivo",
    errno.ENETUNREACH: "Sem conexão com a rede",
}


def amigavel(err):
    if isinstance(err, Fail):
        return str(err)
    if isinstance(err, OSError) and err.errno in _ERRNO_PT:
        nome = os.path.basename(str(err.filename or "").rstrip("/")) or _("item")
        return _(_ERRNO_PT[err.errno]).format(n=nome)
    msg = getattr(err, "message", None) or getattr(err, "strerror", None) or str(err)
    msg = re.sub(r"^\[Errno \d+\]\s*", "", str(msg))
    return msg[:1].upper() + msg[1:] if msg else _("Algo deu errado")


_job_id = 0


def start_job(fn, label):
    global _job_id
    _job_id += 1
    jid = _job_id

    def run():
        try:
            result = fn(jid)
            emit({"event": "jobdone", "job": jid, "label": label, "result": result})
        except Exception as err:  # noqa: BLE001
            emit({"event": "jobdone", "job": jid, "label": label, "error": amigavel(err)})
    threading.Thread(target=run, daemon=True).start()
    return jid


_cancel = set()


class Cancelled(Exception):
    pass


def cmd_cancel(job):
    _cancel.add(job)
    return True


def cmd_conflicts(sources, dest):
    """Nomes que já existem no destino (para perguntar Substituir / Manter os dois)."""
    out = []
    for s in sources:
        name = os.path.basename(s.rstrip("/"))
        if os.path.dirname(os.path.abspath(s)) == os.path.abspath(dest):
            continue
        t = os.path.join(dest, name)
        if os.path.lexists(t):
            out.append({"name": name, "dir": os.path.isdir(s) and os.path.isdir(t)})
    return out


def cmd_transfer(sources, dest, move=False, policy="keep", label=None, names=None):
    """Copia/move em segundo plano, com progresso. Devolve o id do trabalho.
    policy (quando o nome já existe no destino): keep = "nome (2)", replace =
    o antigo vai para a lixeira, merge = junta as pastas, skip = pula.
    names: {origem: nome no destino} (Duplicar usa "x cópia")."""
    if not os.path.isdir(dest):
        raise Fail(_("Destino não é uma pasta"))
    for s in sources:
        if os.path.isdir(s) and (os.path.realpath(dest) + "/").startswith(os.path.realpath(s) + "/"):
            raise Fail(_("Não dá para colocar uma pasta dentro dela mesma"))

    def work(jid):
        total = max(1, _size_of(sources))
        done = [0]
        last = [0.0]
        moved = []

        def tick(n, name):
            if jid in _cancel:
                raise Cancelled()
            done[0] += n
            now = time.time()
            if now - last[0] > 0.2:
                last[0] = now
                emit({"event": "progress", "job": jid, "done": done[0], "total": total, "name": name})

        def copy_file(src, dst):
            with open(src, "rb") as fi, open(dst, "wb") as fo:
                while True:
                    buf = fi.read(1024 * 1024)
                    if not buf:
                        break
                    fo.write(buf)
                    tick(len(buf), os.path.basename(src))
            shutil.copystat(src, dst)

        try:
            for s in sources:
                same = os.path.dirname(os.path.abspath(s)) == os.path.abspath(dest)
                if move and same:
                    continue                                    # mover para a mesma pasta: nada
                name = (names or {}).get(s) or os.path.basename(s.rstrip("/"))
                target = os.path.join(dest, name)
                merge = False
                if os.path.lexists(target):
                    if same or policy == "keep":
                        target = free_name(dest, name)
                    elif policy == "skip":
                        continue
                    elif policy == "merge" and os.path.isdir(s) and os.path.isdir(target):
                        merge = True
                    else:                                       # replace: o antigo vai para a lixeira
                        try:
                            gfile(target).trash(None)
                        except GLib.Error:
                            shutil.rmtree(target) if os.path.isdir(target) and not os.path.islink(target) else os.unlink(target)
                if move and not merge:
                    try:
                        os.rename(s, target)                     # mesmo disco: instantâneo
                        moved.append([s, target])
                        tick(_size_of([target]), os.path.basename(s))
                        continue
                    except OSError:
                        pass                                     # outro disco: copia e apaga
                if os.path.islink(s):
                    os.symlink(os.readlink(s), target)
                elif os.path.isdir(s):
                    shutil.copytree(s, target, symlinks=True, copy_function=copy_file, dirs_exist_ok=merge)
                else:
                    copy_file(s, target)
                if move:
                    shutil.rmtree(s) if os.path.isdir(s) and not os.path.islink(s) else os.unlink(s)
                moved.append([s, target])
        except Cancelled:
            _cancel.discard(jid)
            return {"pairs": moved, "move": move, "cancelled": True}
        if move:
            for src, dst in moved:
                _tag_moved(src, dst)
        return {"pairs": moved, "move": move}
    return start_job(work, label or _("Movendo" if move else "Copiando"))


def _copy_name(path):
    """"foto.jpg" → "foto cópia.jpg" (como o Duplicar do Finder)."""
    d, name = os.path.split(path.rstrip("/"))
    base, ext = os.path.splitext(name)
    if os.path.isdir(path) or (name.startswith(".") and ext == name):
        base, ext = name, ""
    w = _("cópia")
    cand, n = f"{base} {w}{ext}", 1
    while os.path.lexists(os.path.join(d, cand)):
        n += 1
        cand = f"{base} {w} {n}{ext}"
    return cand


def cmd_duplicate(paths):
    if not paths:
        raise Fail(_("Nada para duplicar"))
    dest = os.path.dirname(paths[0].rstrip("/"))
    return cmd_transfer(paths, dest, False, "keep", _("Duplicando itens"), {p: _copy_name(p) for p in paths})


def cmd_alias(paths, dest=None):
    """Atalho (link simbólico), como "Criar Atalho" do Finder."""
    out = []
    for p in paths:
        d = dest or os.path.dirname(p.rstrip("/"))
        name = os.path.basename(p.rstrip("/"))
        t = free_name(d, name + " " + _("atalho") if d == os.path.dirname(p.rstrip("/")) else name)
        os.symlink(os.path.abspath(p), t)
        out.append(t)
    return out


def cmd_link_target(path):
    t = os.path.realpath(path)
    if not os.path.lexists(t):
        raise Fail(_("O original não existe mais"))
    return t


def cmd_folder_with(paths, name=None):
    """Nova pasta com os itens selecionados dentro."""
    if not paths:
        raise Fail(_("Nada selecionado"))
    parent = os.path.dirname(paths[0].rstrip("/"))
    d = free_name(parent, valid_name(name or _("Nova pasta com itens")))
    os.mkdir(d)
    pairs = []
    for p in paths:
        t = os.path.join(d, os.path.basename(p.rstrip("/")))
        os.rename(p, t)
        _tag_moved(p, t)
        pairs.append([p, t])
    return {"path": d, "pairs": pairs}


def cmd_rename_many(pairs):
    """Renomear vários de uma vez: [[caminho, novo nome], ...]. Confere tudo antes."""
    plan, seen = [], set()
    for p, n in pairs:
        n = valid_name(n)
        dest = os.path.join(os.path.dirname(p), n)
        if dest in seen or (os.path.lexists(dest) and os.path.abspath(dest) != os.path.abspath(p)
                            and dest not in [x for x, _ in pairs]):
            raise Fail(_("Já existe “{}” aqui").format(n))
        seen.add(dest)
        plan.append((p, dest))
    # Em dois passos (nomes temporários): permite trocar nomes entre si
    tmp = []
    for p, dest in plan:
        if p == dest:
            continue
        t = p + ".orbe-ren-" + str(os.getpid())
        os.rename(p, t)
        tmp.append((t, p, dest))
    done = []
    for t, p, dest in tmp:
        os.rename(t, dest)
        _tag_moved(p, dest)
        done.append([p, dest])
    return done


def cmd_trash(paths):
    done = []
    for p in paths:
        try:
            gfile(p).trash(None)
            done.append(p)
        except GLib.Error as err:
            raise Fail(f"{os.path.basename(p)}: {err.message}")
    return done


def cmd_restore(uris):
    """Da lixeira de volta para o lugar de origem."""
    restored = []
    for u in uris:
        f = gfile(u)
        info = f.query_info("trash::orig-path", 0, None)
        orig = info.get_attribute_byte_string("trash::orig-path")
        if not orig:
            continue
        dest = orig if not os.path.lexists(orig) else free_name(os.path.dirname(orig), os.path.basename(orig))
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        f.move(Gio.File.new_for_path(dest), Gio.FileCopyFlags.NONE, None, None, None)
        restored.append(dest)
    return restored


def cmd_delete(uris):
    """Apaga de vez (usado na lixeira)."""
    for u in uris:
        f = gfile(u)
        if f.get_uri().startswith("trash://"):
            f.delete(None)
        else:
            p = f.get_path()
            shutil.rmtree(p) if os.path.isdir(p) and not os.path.islink(p) else os.unlink(p)
    return True


def cmd_empty_trash():
    t = Gio.File.new_for_uri("trash:///")
    for i in t.enumerate_children("standard::name", 0, None):
        t.get_child(i.get_name()).delete(None)
    return True


# ---------------------------------------------------------------------------
# Abrir, abrir com, informações
# ---------------------------------------------------------------------------
def cmd_open(paths, app=None):
    ctx = None
    for p in paths:
        uri = gfile(p).get_uri()
        if app:
            ai = Gio.DesktopAppInfo.new(app)
            if not ai:
                raise Fail(_("App não encontrado"))
            ai.launch_uris([uri], ctx)
        else:
            try:
                Gio.AppInfo.launch_default_for_uri(uri, ctx)
            except GLib.Error as err:
                raise Fail(_("Nenhum app abre este arquivo ({})").format(err.message))
    return True


def cmd_openwith(path):
    info = gfile(path).query_info("standard::content-type", 0, None)
    ct = info.get_content_type()
    default = Gio.AppInfo.get_default_for_type(ct, False)
    apps = []
    for a in Gio.AppInfo.get_all_for_type(ct):
        if not a.should_show():
            continue
        apps.append({"id": a.get_id(), "name": a.get_display_name(),
                     "icon": icon_names(a.get_icon()) if a.get_icon() else [],
                     "default": bool(default and default.get_id() == a.get_id())})
    return {"type": ct, "desc": Gio.content_type_get_description(ct), "apps": apps}


def cmd_set_default(path, app):
    ct = gfile(path).query_info("standard::content-type", 0, None).get_content_type()
    ai = Gio.DesktopAppInfo.new(app)
    if not ai:
        raise Fail(_("App não encontrado"))
    ai.set_as_default_for_type(ct)
    return True


def cmd_info(paths):
    items = []
    for p in paths:
        f = gfile(p)
        i = f.query_info(ATTRS, 0, None)
        ct = i.get_content_type() or ""
        items.append({
            "name": i.get_display_name(), "path": f.get_path() or f.get_uri(), "dir": i.get_file_type() == Gio.FileType.DIRECTORY,
            "type": ct, "desc": Gio.content_type_get_description(ct) if ct else "",
            "mtime": i.get_attribute_uint64("time::modified"),
            "mode": oct(i.get_attribute_uint32("unix::mode") & 0o777)[2:] if i.has_attribute("unix::mode") else "",
            "owner": i.get_attribute_string("owner::user") or "", "writable": i.get_attribute_boolean("access::can-write"),
        })
    local = [x["path"] for x in items if x["path"].startswith("/")]
    total = _size_of(local)
    count = sum(len(fs) for p in local if os.path.isdir(p) for _, _, fs in os.walk(p))
    return {"items": items, "size": total, "files": count}


# ---------------------------------------------------------------------------
# Busca (em segundo plano, resultados aos poucos)
# ---------------------------------------------------------------------------
_search_gen = [0]


KINDS = {
    "image": r"\.(jpe?g|png|gif|webp|heic|heif|avif|bmp|tiff?|svg|jxl|raw|cr2|nef|dng)$",
    "video": r"\.(mp4|mkv|webm|mov|avi|m4v|wmv|flv|3gp|ts)$",
    "audio": r"\.(mp3|flac|ogg|opus|m4a|wav|aac|wma|aiff?)$",
    "pdf": r"\.pdf$",
    "doc": r"\.(docx?|odt|rtf|txt|md|pages|xlsx?|ods|csv|pptx?|odp|key|epub)$",
    "archive": r"\.(zip|rar|7z|tar|gz|tgz|xz|bz2|zst)$",
}


def _text_of(p, limit=60000):
    """Texto de um arquivo: texto puro, PDF (pdftotext), imagem (OCR do tesseract,
    guardado em cache), .docx/.odt (XML de dentro do zip)."""
    ext = os.path.splitext(p)[1].lower()
    try:
        if ext == ".pdf":
            r = subprocess.run(["pdftotext", "-l", "40", "-q", p, "-"], capture_output=True, text=True, timeout=40)
            return r.stdout[:limit]
        if re.search(KINDS["image"], p, re.I):
            st = os.stat(p)
            key = hashlib.sha1(f"{p}:{st.st_mtime}:{st.st_size}".encode()).hexdigest()
            cache = os.path.join(HOME, ".cache/orbe/ocr", key + ".txt")
            if os.path.exists(cache):
                return open(cache, encoding="utf-8").read()[:limit]
            r = subprocess.run(["tesseract", p, "-", "-l", "por+eng"], capture_output=True, text=True, timeout=60)
            os.makedirs(os.path.dirname(cache), exist_ok=True)
            with open(cache, "w", encoding="utf-8") as f:
                f.write(r.stdout)
            return r.stdout[:limit]
        if ext in (".docx", ".odt", ".pptx", ".xlsx", ".ods", ".odp"):
            import zipfile
            with zipfile.ZipFile(p) as z:
                names = [n for n in z.namelist() if n in ("word/document.xml", "content.xml") or re.match(r"(ppt/slides/slide\d+|xl/sharedStrings)\.xml$", n)]
                xml = " ".join(z.read(n).decode("utf-8", "replace") for n in names)
            return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", xml))[:limit]
        with open(p, "rb") as f:
            data = f.read(limit)
        if b"\0" in data[:4000]:
            return ""
        return data.decode("utf-8", "replace")
    except (OSError, subprocess.SubprocessError, ValueError):
        return ""


def cmd_search(path, query, hidden=False, kind=None, days=None, content=False, terms=None):
    """Busca por nome (e, com content, dentro dos arquivos: texto, PDF, documentos
    e texto das imagens por OCR). kind filtra o tipo; days = modificado nos
    últimos N dias (0 = hoje)."""
    _search_gen[0] += 1
    gen = _search_gen[0]
    q = query.lower().strip()
    words = [t.lower().strip() for t in (terms or []) if t and t.strip()] or ([q] if q else [])
    q = words[0] if words else ""

    def hit(text):
        return any(w in text for w in words)
    kre = re.compile(KINDS[kind], re.I) if kind in KINDS else None
    if days is not None:
        today = dt.datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
        since = (today - dt.timedelta(days=days)).timestamp()
    else:
        since = None

    def kind_ok(n, is_dir):
        if kind == "folder":
            return is_dir
        if kre:
            return not is_dir and bool(kre.search(n))
        return True

    def date_ok(full):
        if since is None:
            return True
        try:
            return os.lstat(full).st_mtime >= since
        except OSError:
            return False

    def work():
        batch, found, seen = [], 0, set()

        def add(full):
            nonlocal found, batch
            if full in seen:
                return
            seen.add(full)
            batch.append(full)
            found += 1
            if len(batch) >= 40:
                emit({"event": "search", "gen": gen, "paths": batch})
                batch = []

        for root, dirs, files in os.walk(path):
            if gen != _search_gen[0]:
                return                                     # outra busca começou
            if not hidden:
                dirs[:] = [d for d in dirs if not d.startswith(".")]
            for n, isd in [(d, True) for d in dirs] + [(f, False) for f in files]:
                if not hidden and n.startswith("."):
                    continue
                if words and not hit(n.lower()):
                    continue
                full = os.path.join(root, n)
                if kind_ok(n, isd) and date_ok(full):
                    add(full)
            if found >= 1000:
                break
        if batch:
            emit({"event": "search", "gen": gen, "paths": batch})
            batch = []
        # Dentro dos arquivos
        if content and q and gen == _search_gen[0] and found < 1000:
            # Textos (ripgrep: rápido)
            cmd = ["rg", "-l", "-i", "-F", "--max-filesize", "20M", "--no-messages"]
            if hidden:
                cmd.append("--hidden")
            for w in words:
                cmd += ["-e", w]
            try:
                r = subprocess.run(cmd + ["--", path], capture_output=True, text=True, timeout=60)
                for full in r.stdout.splitlines():
                    if gen != _search_gen[0]:
                        return
                    if kind_ok(os.path.basename(full), False) and date_ok(full):
                        add(full)
            except subprocess.SubprocessError:
                pass
            # PDFs, documentos e imagens (OCR): mais lentos, com limite
            heavy, n_heavy = re.compile(r"\.(pdf|docx|odt|pptx|xlsx|ods|odp)$|" + KINDS["image"][2:-1] + "$", re.I), 0
            for root, dirs, files in os.walk(path):
                if gen != _search_gen[0]:
                    return
                if not hidden:
                    dirs[:] = [d for d in dirs if not d.startswith(".")]
                for n in files:
                    full = os.path.join(root, n)
                    if full in seen or not heavy.search(n) or not kind_ok(n, False) or not date_ok(full):
                        continue
                    try:
                        if os.path.getsize(full) > 40 * 1024 * 1024:
                            continue
                    except OSError:
                        continue
                    is_img = bool(re.search(KINDS["image"], n, re.I))
                    n_heavy += 1
                    if n_heavy > 400 or (is_img and n_heavy > 120):
                        continue
                    if hit(_text_of(full).lower()):
                        add(full)
                if batch:
                    emit({"event": "search", "gen": gen, "paths": batch})
                    batch = []
        emit({"event": "search", "gen": gen, "paths": batch, "done": True})
    threading.Thread(target=work, daemon=True).start()
    return gen


def cmd_peek(path, limit=6000):
    """Começo de um arquivo de texto (para a pré-visualização)."""
    ct = gfile(path).query_info("standard::content-type", 0, None).get_content_type() or ""
    if not (ct.startswith("text/") or ct in ("application/json", "application/xml", "application/x-shellscript",
                                             "application/javascript", "application/toml", "application/x-yaml")):
        return None
    with open(path, "rb") as f:
        data = f.read(limit)
    return data.decode("utf-8", "replace")


def cmd_stat_many(paths):
    """Informações de uma lista de caminhos (para os resultados da busca)."""
    res = []
    for p in paths:
        f = gfile(p)
        try:
            i = f.query_info(ATTRS, 0, None)
            res.append(entry(i, f.get_parent()))
        except GLib.Error:
            continue
    return res


# ---------------------------------------------------------------------------
# Pendrives e discos
# ---------------------------------------------------------------------------
_vm = None


def _luks_devices():
    """dispositivos com LUKS (lsblk), para mostrar o cadeado e pedir a senha."""
    try:
        r = subprocess.run(["lsblk", "-J", "-p", "-o", "PATH,FSTYPE"], capture_output=True, text=True, timeout=3)
        out = set()
        def walk(items):
            for b in items or []:
                if (b.get("fstype") or "").startswith("crypto_LUKS"):
                    out.add(b["path"])
                walk(b.get("children"))
        walk(json.loads(r.stdout).get("blockdevices"))
        return out
    except Exception:
        return set()


def volumes():
    out = []
    luks = _luks_devices()
    for v in _vm.get_volumes():
        m = v.get_mount()
        out.append({
            "encrypted": v.get_identifier("unix-device") in luks,
            "id": v.get_identifier("unix-device") or v.get_uuid() or v.get_name(),
            "name": v.get_name(), "icon": icon_names(v.get_symbolic_icon()) if v.get_symbolic_icon() else [],
            "mounted": m is not None, "path": m.get_root().get_path() if m else None,
            "canEject": v.can_eject() or bool(m and m.can_unmount()), "removable": bool(v.get_drive() and v.get_drive().is_removable()),
        })
    return out


def _find_volume(vid):
    for v in _vm.get_volumes():
        if vid in (v.get_identifier("unix-device"), v.get_uuid(), v.get_name()):
            return v
    raise Fail(_("Disco não encontrado"))


def cmd_mount(id, password=None, remember=False):
    """monta um disco. Disco criptografado (LUKS): sem senha devolve o erro PASSWORD (o app pergunta);
    senha errada devolve WRONG_PASSWORD. remember = lembrar a senha até sair da sessão."""
    v = _find_volume(id)
    done = threading.Event()
    err = []
    asked = []
    op = Gio.MountOperation()

    def ask_password(o, message, user, domain, flags):
        asked.append(message)
        if password is None or len(asked) > 1:     # sem senha, ou o gvfs pediu de novo (senha errada)
            err.append("PASSWORD" if password is None else "WRONG_PASSWORD")
            o.reply(Gio.MountOperationResult.ABORTED)
            return
        o.set_password(password)
        o.set_password_save(Gio.PasswordSave.FOR_SESSION if remember else Gio.PasswordSave.NEVER)
        o.reply(Gio.MountOperationResult.HANDLED)

    def ask_question(o, message, choices):
        o.set_choice(0)
        o.reply(Gio.MountOperationResult.HANDLED)
    op.connect("ask-password", ask_password)
    op.connect("ask-question", ask_question)

    def cb(vol, res):
        try:
            vol.mount_finish(res)
        except GLib.Error as e:
            msg = e.message or ""
            if not err:
                low = msg.lower()
                if password is not None and any(k in low for k in ("passphrase", "senha", "password", "no key available", "failed to activate", "incorrect")):
                    err.append("WRONG_PASSWORD")
                elif e.matches(Gio.io_error_quark(), Gio.IOErrorEnum.FAILED_HANDLED):
                    err.append("PASSWORD" if password is None else "WRONG_PASSWORD")
                else:
                    err.append(msg)
        done.set()
    v.mount(Gio.MountMountFlags.NONE, op, None, cb)
    return _wait(done, err, lambda: v.get_mount().get_root().get_path() if v.get_mount() else None)


def cmd_eject(id):
    v = _find_volume(id)
    m = v.get_mount()
    done = threading.Event()
    err = []

    def cb(obj, res):
        try:
            obj.eject_with_operation_finish(res) if v.can_eject() else obj.unmount_with_operation_finish(res)
        except GLib.Error as e:
            err.append(e.message)
        done.set()
    if v.can_eject():
        v.eject_with_operation(Gio.MountUnmountFlags.NONE, Gio.MountOperation(), None, cb)
    elif m:
        m.unmount_with_operation(Gio.MountUnmountFlags.NONE, Gio.MountOperation(), None, cb)
    else:
        return True
    return _wait(done, err, lambda: True)


def _wait(done, err, result):
    # As operações do Gio terminam no laço principal: espera sem travá-lo
    ctx = GLib.MainContext.default()
    deadline = time.time() + 60
    while not done.is_set() and time.time() < deadline:
        ctx.iteration(True)
    if err:
        raise Fail(err[0])
    return result()


# ---------------------------------------------------------------------------
# Compactar e extrair
# ---------------------------------------------------------------------------
ARCHIVE_RE = re.compile(r"\.(zip|tar|tar\.gz|tgz|tar\.xz|txz|tar\.bz2|tbz2|tar\.zst|7z|rar|gz|xz|bz2|zst)$", re.I)


TAR_RE = re.compile(r"\.(tar|tar\.gz|tgz|tar\.xz|txz|tar\.bz2|tbz2|tar\.zst)$", re.I)
PASSWORD = "PASSWORD"          # erro especial: o QML pede a senha e tenta de novo


def _password_error(text):
    t = (text or "").lower()
    return any(k in t for k in ("wrong password", "can not open encrypted", "cannot open encrypted", "enter password", "encrypted"))


def cmd_compress(paths, name, fmt="zip", password=None):
    if not paths:
        raise Fail(_("Nada para compactar"))
    fmt = {"zip": "zip", "tar.gz": "tar.gz", "tar.xz": "tar.xz", "7z": "7z"}.get(fmt)
    if not fmt:
        raise Fail(_("Formato inválido"))
    if password and fmt not in ("zip", "7z"):
        raise Fail(_("Senha só funciona em .zip e .7z"))
    parent = os.path.dirname(paths[0])
    dest = free_name(parent, valid_name(name) + "." + fmt)
    rel = [os.path.relpath(p, parent) for p in paths]

    def work(jid):
        emit({"event": "progress", "job": jid, "done": 0, "total": 0, "name": os.path.basename(dest)})
        if fmt == "7z" or password:
            cmd = ["7z", "a", "-y", "-tzip" if fmt == "zip" else "-t7z", dest, *rel]
            if password:
                cmd += ["-p" + password] + (["-mhe=on"] if fmt == "7z" else ["-mem=AES256"])
        else:
            cmd = ["bsdtar", "-a", "-cf", dest, *rel]           # -a: formato pela extensão
        r = subprocess.run(cmd, cwd=parent, capture_output=True, text=True)
        if r.returncode != 0:
            raise Exception((r.stderr or r.stdout).strip().splitlines()[-1])
        return {"path": dest}
    return start_job(work, _("Compactando"))


def cmd_archive_list(path, password=None):
    """O que tem dentro do compactado: [{path, dir, size, mtime}] (sem extrair)."""
    entries, encrypted = [], False
    if TAR_RE.search(path):
        r = subprocess.run(["bsdtar", "-tvf", path], capture_output=True, text=True)
        if r.returncode != 0:
            raise Fail((r.stderr or r.stdout).strip().splitlines()[-1] if (r.stderr or r.stdout).strip() else _("Não consegui ler"))
        for line in r.stdout.splitlines():
            parts = line.split(None, 8)
            if len(parts) < 9:
                continue
            name = parts[8].split(" -> ")[0]
            isdir = line.startswith("d") or name.endswith("/")
            try:
                size = int(parts[4])
            except ValueError:
                size = 0
            entries.append({"path": name.rstrip("/"), "dir": isdir, "size": 0 if isdir else size, "mtime": 0})
    else:
        r = subprocess.run(["7z", "l", "-slt", "-ba", "-p" + (password or ""), path], capture_output=True, text=True)
        out = r.stdout + r.stderr
        if r.returncode != 0 and not r.stdout.strip():
            if _password_error(out):
                raise Fail(PASSWORD)
            raise Fail(out.strip().splitlines()[-1] if out.strip() else _("Não consegui ler"))
        for block in r.stdout.split("\n\n"):
            f = dict(l.split(" = ", 1) for l in block.splitlines() if " = " in l)
            if not f.get("Path"):
                continue
            isdir = f.get("Folder") == "+" or "D" in f.get("Attributes", "")[:1]
            if f.get("Encrypted") == "+":
                encrypted = True
            mt = 0
            try:
                mt = int(dt.datetime.strptime(f.get("Modified", "")[:19], "%Y-%m-%d %H:%M:%S").timestamp())
            except ValueError:
                pass
            entries.append({"path": f["Path"].replace("\\", "/").rstrip("/"), "dir": isdir,
                            "size": 0 if isdir else int(f.get("Size") or 0), "mtime": mt})
    # Pastas que só aparecem dentro dos caminhos (ex.: zip sem entrada de pasta)
    known = {e["path"] for e in entries}
    for e in list(entries):
        parts = e["path"].split("/")
        for i in range(1, len(parts)):
            d = "/".join(parts[:i])
            if d not in known:
                known.add(d)
                entries.append({"path": d, "dir": True, "size": 0, "mtime": 0})
    return {"entries": entries, "encrypted": encrypted}


def _extract_cmd(path, dest, password=None, members=None):
    if TAR_RE.search(path):                                   # .tar.*: bsdtar (pastas vêm inteiras)
        return ["bsdtar", "-xf", path, "-C", dest] + (members or [])
    cmd = ["7z", "x", "-y", f"-o{dest}", "-p" + (password or ""), path]   # zip, 7z, rar, gz…
    for m in members or []:
        cmd += [m, m + "/*"]
    return cmd


def cmd_extract(path, dest=None, password=None, members=None):
    """Extrai o compactado (inteiro ou só `members`) em `dest` (padrão: uma pasta ao lado)."""
    parent = os.path.dirname(path)
    chosen = bool(dest)
    if not dest:
        base = ARCHIVE_RE.sub("", os.path.basename(path)) or _("extraído")
        dest = free_name(parent, base)

    def work(jid):
        emit({"event": "progress", "job": jid, "done": 0, "total": 0, "name": os.path.basename(path)})
        created = not os.path.exists(dest)
        os.makedirs(dest, exist_ok=True)
        r = subprocess.run(_extract_cmd(path, dest, password, members), capture_output=True, text=True)
        if r.returncode != 0:
            if created:
                shutil.rmtree(dest, ignore_errors=True)
            out = (r.stderr or r.stdout).strip()
            raise Exception(PASSWORD if _password_error(out) else out.splitlines()[-1] if out else _("Falhou"))
        if chosen or members:
            return {"path": dest}
        # Se tudo veio dentro de uma pasta só, não cria pasta dentro de pasta
        inner = os.listdir(dest)
        if len(inner) == 1 and os.path.isdir(os.path.join(dest, inner[0])):
            final = free_name(parent, inner[0]) if inner[0] != os.path.basename(dest) else None
            tmp = dest + ".tmp-extract"
            os.rename(dest, tmp)
            final = final or dest
            os.rename(os.path.join(tmp, inner[0]), final)
            os.rmdir(tmp)
            return {"path": final}
        return {"path": dest}
    return start_job(work, _("Extraindo"))


def cmd_archive_open(path, member, password=None):
    """Abre um arquivo de dentro do compactado (extrai só ele numa pasta temporária)."""
    import hashlib
    tmp = os.path.join(os.path.expanduser("~/.cache/orbe/archive-open"),
                       hashlib.sha1((path + "|" + member).encode()).hexdigest()[:12])
    os.makedirs(tmp, exist_ok=True)
    r = subprocess.run(_extract_cmd(path, tmp, password, [member]), capture_output=True, text=True)
    out = (r.stderr or r.stdout).strip()
    if r.returncode != 0:
        raise Fail(PASSWORD if _password_error(out) else out.splitlines()[-1] if out else _("Falhou"))
    target = os.path.join(tmp, member)
    if not os.path.exists(target):
        raise Fail(_("Não encontrei o arquivo dentro do compactado"))
    return cmd_open([target])


# ---------------------------------------------------------------------------
# Área de transferência (compatível com Nautilus e navegadores)
# ---------------------------------------------------------------------------
def cmd_clip_set(paths, cut=False):
    uris = [Gio.File.new_for_path(p).get_uri() for p in paths]
    gnome = ("cut" if cut else "copy") + "\n" + "\n".join(uris)
    # Um wl-copy por tipo seria sobrescrito; o tipo do GNOME leva a informação de "recortar"
    subprocess.Popen(["wl-copy", "--type", "x-special/gnome-copied-files"], stdin=subprocess.PIPE,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).communicate(gnome.encode())
    return True


def cmd_clip_get():
    types = subprocess.run(["wl-paste", "--list-types"], capture_output=True, text=True).stdout.split()
    for t, cut_aware in (("x-special/gnome-copied-files", True), ("text/uri-list", False)):
        if t in types:
            data = subprocess.run(["wl-paste", "--no-newline", "--type", t], capture_output=True, text=True).stdout
            lines = [l for l in data.splitlines() if l and not l.startswith("#")]
            cut = False
            if cut_aware and lines and lines[0] in ("copy", "cut"):
                cut = lines.pop(0) == "cut"
            paths = [urllib.parse.unquote(urllib.parse.urlparse(l).path) for l in lines if l.startswith("file://")]
            return {"paths": [p for p in paths if os.path.lexists(p)], "cut": cut}
    return {"paths": [], "cut": False}


# ---------------------------------------------------------------------------
# Lugares da barra lateral
# ---------------------------------------------------------------------------
def cmd_places():
    dirs = []
    for key, label, icon in (("DESKTOP", "Área de trabalho", "user-desktop"), ("DOCUMENTS", "Documentos", "folder-documents"),
                             ("DOWNLOAD", "Downloads", "folder-download"), ("PICTURES", "Imagens", "folder-pictures"),
                             ("MUSIC", "Músicas", "folder-music"), ("VIDEOS", "Vídeos", "folder-videos"),
                             ("PROJECTS", "Projetos", "folder")):
        r = subprocess.run(["xdg-user-dir", key], capture_output=True, text=True).stdout.strip()
        if r and r != HOME and os.path.isdir(r):
            dirs.append({"name": _(label), "path": r, "icon": icon})
    # Google Drive montado pelo rclone (orbe-gdrive.service)
    gdrive = os.path.join(HOME, "Google Drive")
    if os.path.ismount(gdrive):
        dirs.append({"name": "Google Drive", "path": gdrive, "icon": "folder-gdrive"})
    return {"home": HOME, "places": dirs}


# ---------------------------------------------------------------------------
# Recentes, Aplicativos, ações rápidas, conectar a servidor... (estilo Finder)
# ---------------------------------------------------------------------------
RECENT_OWN = os.path.join(HOME, ".local/state/orbe/files-recent.json")


def _own_recent():
    try:
        with open(RECENT_OWN) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def cmd_note_open(paths):
    d = _own_recent()
    now = int(time.time())
    for p in paths:
        if p.startswith("/"):
            d[p] = now
    d = dict(sorted(d.items(), key=lambda kv: -kv[1])[:300])
    os.makedirs(os.path.dirname(RECENT_OWN), exist_ok=True)
    with open(RECENT_OWN + ".tmp", "w") as f:
        json.dump(d, f)
    os.replace(RECENT_OWN + ".tmp", RECENT_OWN)
    return True


def list_recent():
    import xml.etree.ElementTree as ET
    seen = dict(_own_recent())
    try:
        root = ET.parse(os.path.join(HOME, ".local/share/recently-used.xbel")).getroot()
        for b in root.iter("bookmark"):
            href = b.get("href", "")
            if not href.startswith("file://"):
                continue
            p = urllib.parse.unquote(urllib.parse.urlparse(href).path)
            stamp = b.get("visited") or b.get("modified") or ""
            try:
                t = int(dt.datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp())
            except ValueError:
                t = 0
            seen[p] = max(seen.get(p, 0), t)
    except (OSError, ET.ParseError):
        pass
    entries = []
    for p, t in sorted(seen.items(), key=lambda kv: -kv[1]):
        if len(entries) >= 150:
            break
        if not os.path.isfile(p) or "/." in p:
            continue
        f = gfile(p)
        try:
            e = entry(f.query_info(ATTRS, 0, None), f.get_parent())
        except GLib.Error:
            continue
        e["atime"] = t or e["atime"]
        entries.append(e)
    return {"path": "recent:", "uri": "recent:", "entries": entries, "parent": None, "writable": False,
            "trash": False, "virtual": True, "name": _("Recentes")}


def list_apps():
    entries = []
    for a in Gio.AppInfo.get_all():
        if not a.should_show():
            continue
        fn = a.get_filename() if hasattr(a, "get_filename") else None
        entries.append({
            "name": a.get_display_name(), "path": fn or ("app:" + a.get_id()), "uri": "app:" + a.get_id(),
            "app": a.get_id(), "dir": False, "size": 0, "mtime": 0, "ctime": 0, "atime": 0,
            "type": "application/x-desktop", "desc": _("Aplicativo"),
            "icon": icon_names(a.get_icon()) if a.get_icon() else ["application-x-executable"],
            "hidden": False, "link": False, "image": False, "thumb": None, "tags": [],
        })
    entries.sort(key=lambda e: e["name"].lower())
    return {"path": "apps:", "uri": "apps:", "entries": entries, "parent": None, "writable": False,
            "trash": False, "virtual": True, "name": _("Aplicativos")}


def cmd_launch(app):
    ai = Gio.DesktopAppInfo.new(app)
    if not ai:
        raise Fail(_("App não encontrado"))
    ai.launch([], None)
    return True


def cmd_rotate(paths, deg=-90):
    out = []
    for p in paths:
        r = subprocess.run(["magick", "mogrify", "-auto-orient", "-rotate", str(deg), p], capture_output=True, text=True)
        if r.returncode:
            raise Fail(_("Não deu para girar “{}”").format(os.path.basename(p)))
        out.append(p)
    return out


def cmd_make_pdf(paths, name=None):
    if not paths:
        raise Fail(_("Nada selecionado"))
    parent = os.path.dirname(paths[0])
    dest = free_name(parent, valid_name(name or os.path.splitext(os.path.basename(paths[0]))[0]) + ".pdf")

    def work(jid):
        emit({"event": "progress", "job": jid, "done": 0, "total": 0, "name": os.path.basename(dest)})
        r = subprocess.run(["magick", *paths, "-auto-orient", dest], capture_output=True, text=True)
        if r.returncode:
            raise Fail(_("Não deu para criar o PDF"))
        return {"path": dest}
    return start_job(work, _("Criando PDF"))


def cmd_convert_image(paths, fmt="jpg"):
    fmt = {"jpg": "jpg", "png": "png", "webp": "webp", "heic": "heic"}.get(fmt, "jpg")

    def work(jid):
        out = []
        for i, p in enumerate(paths):
            emit({"event": "progress", "job": jid, "done": i, "total": len(paths), "name": os.path.basename(p)})
            d = free_name(os.path.dirname(p), os.path.splitext(os.path.basename(p))[0] + "." + fmt)
            r = subprocess.run(["magick", p, "-auto-orient", d], capture_output=True, text=True)
            if r.returncode:
                raise Fail(_("Não deu para converter “{}”").format(os.path.basename(p)))
            out.append(d)
        return {"path": out[-1] if out else None}
    return start_job(work, _("Convertendo"))


def cmd_meta(path):
    """Dimensões, duração e outros detalhes (painel de prévia / Obter informações)."""
    f = gfile(path)
    i = f.query_info(ATTRS, 0, None)
    ct = i.get_content_type() or ""
    out = {"ctime": i.get_attribute_uint64("time::created"), "atime": i.get_attribute_uint64("time::access")}
    p = f.get_path()
    if not p:
        return out
    try:
        out["comment"] = os.getxattr(p, "user.xdg.comment").decode("utf-8", "replace")
    except OSError:
        out["comment"] = ""
    st = os.stat(p)
    out["locked"] = not (st.st_mode & 0o222)
    if ct.startswith("image/"):
        r = subprocess.run(["magick", "identify", "-ping", "-format", "%w %h|", p + "[0]"], capture_output=True, text=True, timeout=10)
        try:
            w, h = r.stdout.split("|")[0].split()
            out["dims"] = f"{w} × {h}"
        except ValueError:
            pass
    elif ct.startswith(("video/", "audio/")):
        r = subprocess.run(["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", p],
                           capture_output=True, text=True, timeout=15)
        try:
            j = json.loads(r.stdout)
            d = float(j.get("format", {}).get("duration") or 0)
            if d:
                out["duration"] = "%d:%02d:%02d" % (d // 3600, d % 3600 // 60, d % 60) if d >= 3600 else "%d:%02d" % (d // 60, d % 60)
            for stv in j.get("streams", []):
                if stv.get("codec_type") == "video" and stv.get("width"):
                    out["dims"] = f'{stv["width"]} × {stv["height"]}'
                    out["codecs"] = stv.get("codec_name", "")
                    break
            br = j.get("format", {}).get("bit_rate")
            if br:
                out["bitrate"] = f"{int(br) // 1000} kbps"
        except (ValueError, KeyError):
            pass
    elif ct == "application/pdf":
        r = subprocess.run(["pdfinfo", p], capture_output=True, text=True, timeout=10)
        m = re.search(r"^Pages:\s+(\d+)", r.stdout, re.M)
        if m:
            out["pages"] = int(m.group(1))
    return out


def cmd_set_comment(path, text):
    if text:
        os.setxattr(path, "user.xdg.comment", text.encode())
    else:
        try:
            os.removexattr(path, "user.xdg.comment")
        except OSError:
            pass
    return True


def cmd_set_locked(path, on):
    st = os.stat(path)
    os.chmod(path, (st.st_mode & ~0o222) if on else (st.st_mode | 0o200))
    return True


def cmd_dir_sizes(paths):
    """Tamanho das pastas (Lista › Calcular todos os tamanhos), em segundo plano."""
    def work():
        for p in paths:
            emit({"event": "dirsize", "path": p, "size": _size_of([p])})
    threading.Thread(target=work, daemon=True).start()
    return True


def cmd_complete(prefix):
    """Ir para a pasta: sugestões de pastas para o que foi digitado."""
    prefix = os.path.expanduser(prefix or "~/")
    d, part = os.path.split(prefix)
    if not os.path.isdir(d or "/"):
        return []
    out = []
    try:
        for n in sorted(os.listdir(d or "/"), key=str.lower):
            if n.lower().startswith(part.lower()) and (part.startswith(".") or not n.startswith(".")):
                full = os.path.join(d or "/", n)
                if os.path.isdir(full):
                    out.append(full)
            if len(out) >= 12:
                break
    except OSError:
        pass
    return out


def cmd_connect(uri, user=None, password=None):
    """Conectar ao servidor (smb://, sftp://, ftp://, dav://...), pelo gvfs."""
    f = Gio.File.new_for_uri(uri)
    op = Gio.MountOperation()
    if user:
        op.set_username(user)
    if password:
        op.set_password(password)
    asked = [0]

    def ask(o, msg, user_def, domain, flags):
        asked[0] += 1
        if asked[0] > 1 or (flags & Gio.AskPasswordFlags.NEED_PASSWORD and not password and not
                            flags & Gio.AskPasswordFlags.ANONYMOUS_SUPPORTED):
            o.reply(Gio.MountOperationResult.ABORTED)
            return
        if not user and not password and flags & Gio.AskPasswordFlags.ANONYMOUS_SUPPORTED:
            o.set_anonymous(True)
        o.reply(Gio.MountOperationResult.HANDLED)
    op.connect("ask-password", ask)
    done = threading.Event()
    err = []

    def cb(obj, res):
        try:
            obj.mount_enclosing_volume_finish(res)
        except GLib.Error as e:
            if not e.matches(Gio.io_error_quark(), Gio.IOErrorEnum.ALREADY_MOUNTED):
                err.append(e.message)
        done.set()
    f.mount_enclosing_volume(Gio.MountMountFlags.NONE, op, None, cb)
    try:
        return _wait(done, err, lambda: f.get_path() or f.get_uri())
    except Fail as e:
        if asked[0] and not password:
            raise Fail("PASSWORD")
        raise e


def cmd_share_phone(paths):
    ponte = os.path.join(os.path.dirname(os.path.abspath(__file__)), "orbe-ponte")
    for p in paths:
        r = subprocess.run([ponte, "enviar", p], capture_output=True, text=True, timeout=120)
        if r.returncode:
            raise Fail(_("Não deu para enviar ao celular: {}").format((r.stderr or r.stdout).strip()[:120]))
    return True


def cmd_trash_purge(days=30):
    """Apaga da lixeira o que está lá há mais de N dias (Ajustes › Avançado)."""
    t = Gio.File.new_for_uri("trash:///")
    limit = time.time() - days * 86400
    n = 0
    for i in t.enumerate_children("standard::name,trash::deletion-date", 0, None):
        d = i.get_attribute_as_string("trash::deletion-date") or ""
        try:
            when = dt.datetime.fromisoformat(d).timestamp()
        except ValueError:
            continue
        if when < limit:
            try:
                t.get_child(i.get_name()).delete(None)
                n += 1
            except GLib.Error:
                pass
    return n


def cmd_new_from(dir, kind):
    """Novo documento (texto, Markdown...), como os modelos do Finder/Nautilus."""
    names = {"txt": _("Novo documento") + ".txt", "md": _("Novo documento") + ".md", "html": _("Nova página") + ".html"}
    p = free_name(dir, names.get(kind, names["txt"]))
    open(p, "x").close()
    return p



# ---------------------------------------------------------------------------
# IA: resumir / perguntar sobre um arquivo (API do Claude, só quando pedido)
# ---------------------------------------------------------------------------
AI_KEY = os.path.join(HOME, ".config/orbe/anthropic.key")
AI_MODEL = "claude-opus-5-5"
_ai_n = [0]


def cmd_ai(paths, question=None):
    """Roda em segundo plano; a resposta chega no aviso {"event": "ai", "token", "text"|"error"}."""
    _ai_n[0] += 1
    token = _ai_n[0]

    def work():
        try:
            import anthropic
            parts = []
            for p in paths[:10]:
                t = _text_of(p, 80000 // max(1, len(paths)))
                if os.path.isdir(p):
                    t = "\n".join(sorted(os.listdir(p))[:300])
                parts.append(f"### {os.path.basename(p)}\n{t.strip() or _('(sem texto legível)')}")
            if not any(len(x) > 40 for x in parts):
                raise Fail(_("Não achei texto nesse arquivo para a IA ler"))
            system = ("Você ajuda o usuário com os arquivos dele no gerenciador de arquivos. Responda em português do Brasil, "
                      "direto, sem introdução. Use listas curtas quando ajudar. Não invente o que não está no arquivo.")
            ask = question or "Resuma este conteúdo em até 6 tópicos curtos: do que se trata, pontos principais e o que for acionável."
            client = anthropic.Anthropic(api_key=open(AI_KEY).read().strip(), timeout=120.0)
            kwargs = dict(model=AI_MODEL, max_tokens=4000, system=system,
                          messages=[{"role": "user", "content": "\n\n".join(parts) + "\n\n---\n" + ask}])
            try:
                resp = client.beta.messages.create(betas=["server-side-fallback-2026-07-01"], fallbacks="default", **kwargs)
            except TypeError:
                resp = client.messages.create(**kwargs)
            text = "".join(getattr(b, "text", "") for b in resp.content).strip()
            emit({"event": "ai", "token": token, "text": text})
        except Exception as err:  # noqa: BLE001
            emit({"event": "ai", "token": token, "error": amigavel(err) if not isinstance(err, OSError) or os.path.exists(AI_KEY) else _("Falta a chave da API em ~/.config/orbe/anthropic.key")})
    threading.Thread(target=work, daemon=True).start()
    return token


def cmd_folder_summary(path):
    """Visualização Rápida de uma pasta: tamanho total, itens e data."""
    n_files = n_dirs = 0
    for root, dirs, files in os.walk(path):
        n_files += len(files)
        n_dirs += len(dirs)
        if n_files + n_dirs > 200000:
            break
    return {"size": _size_of([path]), "files": n_files, "dirs": n_dirs}


def cmd_root_name():
    """Nome do disco do sistema (como o "Macintosh HD")."""
    try:
        r = subprocess.run(["findmnt", "-no", "LABEL,SOURCE", "/"], capture_output=True, text=True, timeout=5).stdout.split()
        label = r[0] if len(r) > 1 else ""
    except (OSError, subprocess.SubprocessError):
        label = ""
    return label or (os.uname().nodename + " HD")


def cmd_ai_search(query):
    """Busca inteligente: a IA transforma o pedido em palavras, tipo e data."""
    _ai_n[0] += 1
    token = _ai_n[0]

    def work():
        try:
            import anthropic
            system = ("Você converte um pedido de busca de arquivos (em qualquer idioma) em filtros. Responda SÓ um JSON: "
                      '{"terms": [3 a 10 palavras ou trechos curtos que provavelmente aparecem no NOME ou no TEXTO dos arquivos, '
                      'incluindo sinônimos e variações em português e inglês], "kind": um de image|video|audio|pdf|doc|archive|folder ou null, '
                      '"days": número de dias para trás se o pedido falar de tempo (hoje=0, semana=7, mês=30, ano=365) ou null}. '
                      "Hoje é " + dt.date.today().isoformat() + ".")
            client = anthropic.Anthropic(api_key=open(AI_KEY).read().strip(), timeout=60.0)
            kwargs = dict(model=AI_MODEL, max_tokens=600, system=system, messages=[{"role": "user", "content": query}])
            try:
                resp = client.beta.messages.create(betas=["server-side-fallback-2026-07-01"], fallbacks="default", **kwargs)
            except TypeError:
                resp = client.messages.create(**kwargs)
            text = "".join(getattr(b, "text", "") for b in resp.content)
            m = re.search(r"\{.*\}", text, re.S)
            data = json.loads(m.group(0)) if m else {}
            emit({"event": "aiq", "token": token, "terms": [str(t) for t in data.get("terms") or []][:12],
                  "kind": data.get("kind"), "days": data.get("days")})
        except Exception as err:  # noqa: BLE001
            emit({"event": "aiq", "token": token, "error": amigavel(err)})
    threading.Thread(target=work, daemon=True).start()
    return token


def cmd_replace_with(path, tmp):
    """Salva a imagem marcada no lugar da original; a original vai para a Lixeira."""
    if not os.path.exists(tmp):
        raise Fail(_("Nada para salvar"))
    try:
        gfile(path).trash(None)
    except GLib.Error:
        pass
    shutil.move(tmp, path)
    return path


def cmd_markup_save(tmp, path, geom, copy=False):
    """Marcação: recorta, converte para o formato certo e salva (no lugar ou como cópia)."""
    d, name = os.path.split(path)
    base, ext = os.path.splitext(name)
    if copy:
        out = free_name(d, base + " " + _("marcado") + ".png")
    else:
        out = path
    fmt_ext = os.path.splitext(out)[1].lower() or ".png"
    staged = tmp + ".out" + fmt_ext
    r = subprocess.run(["magick", tmp, "-crop", geom, "+repage", staged], capture_output=True, text=True, timeout=120)
    try:
        os.unlink(tmp)
    except OSError:
        pass
    if r.returncode:
        raise Fail(_("Não deu para salvar a marcação"))
    if not copy:
        try:
            gfile(path).trash(None)
        except GLib.Error:
            pass
    shutil.move(staged, out)
    return out


def cmd_remove_bg(paths):
    venv = os.path.join(HOME, ".local/share/orbe/rembg-venv/bin/python")
    if not os.path.exists(venv):
        raise Fail(_("O removedor de fundo ainda está sendo instalado"))

    def work(jid):
        out = []
        for i, p in enumerate(paths):
            emit({"event": "progress", "job": jid, "done": i, "total": len(paths), "name": os.path.basename(p)})
            d = free_name(os.path.dirname(p), os.path.splitext(os.path.basename(p))[0] + " " + _("sem fundo") + ".png")
            code = ("import sys; from rembg import remove; from PIL import Image, ImageOps; "
                    "im = ImageOps.exif_transpose(Image.open(sys.argv[1])); remove(im).save(sys.argv[2])")
            r = subprocess.run([venv, "-c", code, p, d], capture_output=True, text=True, timeout=600)
            if r.returncode:
                raise Fail(_("Não deu para remover o fundo de “{}”").format(os.path.basename(p)))
            out.append(d)
        return {"path": out[-1] if out else None}
    return start_job(work, _("Removendo fundo"))

COMMANDS = {
    "list": cmd_list, "watch": cmd_watch, "mkdir": cmd_mkdir, "newfile": cmd_newfile, "rename": cmd_rename,
    "copy": lambda sources, dest, policy="keep": cmd_transfer(sources, dest, False, policy),
    "move": lambda sources, dest, policy="keep": cmd_transfer(sources, dest, True, policy),
    "conflicts": cmd_conflicts, "cancel": cmd_cancel, "duplicate": cmd_duplicate, "alias": cmd_alias,
    "link_target": cmd_link_target, "folder_with": cmd_folder_with, "rename_many": cmd_rename_many,
    "note_open": cmd_note_open, "launch": cmd_launch, "rotate": cmd_rotate, "make_pdf": cmd_make_pdf,
    "convert_image": cmd_convert_image, "meta": cmd_meta, "set_comment": cmd_set_comment,
    "set_locked": cmd_set_locked, "dir_sizes": cmd_dir_sizes, "complete": cmd_complete,
    "connect": cmd_connect, "share_phone": cmd_share_phone, "trash_purge": cmd_trash_purge,
    "new_from": cmd_new_from, "tag_delete": cmd_tag_delete, "ai_search": cmd_ai_search,
    "replace_with": cmd_replace_with, "markup_save": cmd_markup_save, "remove_bg": cmd_remove_bg, "ai": cmd_ai, "folder_summary": cmd_folder_summary, "root_name": cmd_root_name,
    "trash": cmd_trash, "restore": cmd_restore, "delete": cmd_delete, "empty_trash": cmd_empty_trash,
    "open": cmd_open, "openwith": cmd_openwith, "set_default": cmd_set_default, "info": cmd_info,
    "search": cmd_search, "stat_many": cmd_stat_many, "volumes": lambda: volumes(),
    "mount": cmd_mount, "eject": cmd_eject, "compress": cmd_compress, "extract": cmd_extract,
    "archive_list": cmd_archive_list, "archive_open": cmd_archive_open,
    "clip_set": cmd_clip_set, "clip_get": cmd_clip_get, "places": cmd_places, "peek": cmd_peek,
    "tag": cmd_tag, "tag_counts": cmd_tag_counts,
}


def handle(line):
    try:
        req = json.loads(line)
    except json.JSONDecodeError:
        return
    rid = req.get("id")
    try:
        fn = COMMANDS[req["cmd"]]
        emit({"id": rid, "result": fn(**(req.get("args") or {}))})
    except Fail as err:
        emit({"id": rid, "error": str(err)})
    except (KeyError, TypeError) as err:
        emit({"id": rid, "error": _("Pedido inválido: {}").format(err)})
    except (OSError, GLib.Error) as err:
        emit({"id": rid, "error": amigavel(err)})


def serve():
    global _vm
    _vm = Gio.VolumeMonitor.get()
    for sig in ("volume-added", "volume-removed", "volume-changed", "mount-added", "mount-removed"):
        _vm.connect(sig, lambda *a: emit({"event": "mounts", "volumes": volumes()}))
    loop = GLib.MainLoop()
    fd = sys.stdin.fileno()
    buf = bytearray()

    # Lê os bytes direto e separa as linhas aqui: o readline() do Python puxa
    # vários pedidos para a memória de uma vez e o GLib não avisaria de novo,
    # deixando os pedidos seguintes presos
    def on_input(_fd, cond):
        data = os.read(fd, 65536) if cond & GLib.IOCondition.IN else b""
        if not data:
            loop.quit()
            return False
        buf.extend(data)
        while True:
            i = buf.find(b"\n")
            if i < 0:
                break
            line = bytes(buf[:i]).decode("utf-8", "replace")
            del buf[:i + 1]
            if line.strip():
                handle(line)
        return True
    GLib.unix_fd_add_full(GLib.PRIORITY_DEFAULT, fd, GLib.IOCondition.IN | GLib.IOCondition.HUP | GLib.IOCondition.ERR, on_input)
    emit({"event": "ready"})
    loop.run()


def mac_icons_index():
    """Índice dos ícones do tema MacTahoe (visual do Finder no app Arquivos)."""
    out = {}
    for variant in ("MacTahoe", "MacTahoe-dark"):
        base = f"/usr/share/icons/{variant}"
        idx = {}
        for cat in ("places", "mimes", "apps", "devices", "status", "actions", "categories", "preferences"):
            for sub in ("scalable", "48", "32", "24", "22", "16"):
                d = os.path.join(base, cat, sub)
                if not os.path.isdir(d):
                    continue
                for f in os.listdir(d):
                    n, ext = os.path.splitext(f)
                    if ext in (".svg", ".png") and n not in idx and not n.endswith("-symbolic"):
                        full = os.path.join(d, f)
                        if os.path.exists(full):
                            idx[n] = full
        out[variant] = idx
    dest = os.path.join(HOME, ".cache/orbe/mactahoe-icons.json")
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    with open(dest + ".tmp", "w") as f:
        json.dump(out, f)
    os.replace(dest + ".tmp", dest)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "macicons":
        mac_icons_index()
    elif len(sys.argv) > 1 and sys.argv[1] == "serve":
        serve()
    elif len(sys.argv) > 2 and sys.argv[1] == "call":
        _vm = Gio.VolumeMonitor.get()
        handle(json.dumps({"id": 0, "cmd": sys.argv[2], "args": json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}}))
    else:
        sys.exit(__doc__)
