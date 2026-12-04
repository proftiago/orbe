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
         "trash::orig-path,trash::deletion-date,unix::mode,owner::user")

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


def get_tags(path):
    try:
        raw = os.getxattr(path, "user.xdg.tags").decode()
    except OSError:
        return []
    return [t for t in raw.split(",") if t in TAGS]


def _index():
    try:
        return json.load(open(TAG_INDEX))
    except (OSError, ValueError):
        return {}


def _save_index(idx):
    os.makedirs(os.path.dirname(TAG_INDEX), exist_ok=True)
    json.dump(idx, open(TAG_INDEX, "w"))


def cmd_tag(paths, tag, on=True):
    if tag not in TAGS:
        raise Fail(_("Etiqueta desconhecida"))
    with _tag_lock:
        idx = _index()
        for p in paths:
            tags = [t for t in get_tags(p) if t != tag] + ([tag] if on else [])
            tags = [t for t in TAGS if t in tags]          # ordem fixa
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
                    counts[t] += 1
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
                       "blue": "Azul", "purple": "Roxo", "gray": "Cinza"}[tag])}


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
    }
    if trash:
        e["origPath"] = info.get_attribute_byte_string("trash::orig-path") or ""
        e["deleted"] = info.get_attribute_as_string("trash::deletion-date") or ""
    elif not is_dir and not e["image"] and child.get_path():
        e["thumb"] = existing_thumb(e["uri"], mtime)
        if not e["thumb"] and ctype in thumbnailers():
            e["needsThumb"] = True
    return e


def cmd_list(path, hidden=False):
    if path.startswith("tag:"):
        return list_tag(path[4:])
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


def cmd_transfer(sources, dest, move=False):
    """Copia/move em segundo plano, com progresso. Devolve o id do trabalho."""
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

        for s in sources:
            if move and os.path.dirname(os.path.abspath(s)) == os.path.abspath(dest):
                continue                                    # mover para a mesma pasta: nada
            target = free_name(dest, os.path.basename(s.rstrip("/")))
            if move:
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
                shutil.copytree(s, target, symlinks=True, copy_function=copy_file)
            else:
                copy_file(s, target)
            if move:
                shutil.rmtree(s) if os.path.isdir(s) and not os.path.islink(s) else os.unlink(s)
            moved.append([s, target])
        if move:
            for src, dst in moved:
                _tag_moved(src, dst)
        return {"pairs": moved, "move": move}
    return start_job(work, _("Movendo" if move else "Copiando"))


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


def cmd_search(path, query, hidden=False):
    _search_gen[0] += 1
    gen = _search_gen[0]
    q = query.lower()

    def work():
        batch, found = [], 0
        for root, dirs, files in os.walk(path):
            if gen != _search_gen[0]:
                return                                     # outra busca começou
            if not hidden:
                dirs[:] = [d for d in dirs if not d.startswith(".")]
            for n in dirs + files:
                if (hidden or not n.startswith(".")) and q in n.lower():
                    batch.append(os.path.join(root, n))
                    found += 1
            if len(batch) >= 40 or found >= 1000:
                emit({"event": "search", "gen": gen, "paths": batch})
                batch = []
            if found >= 1000:
                break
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


def volumes():
    out = []
    for v in _vm.get_volumes():
        m = v.get_mount()
        out.append({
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


def cmd_mount(id):
    v = _find_volume(id)
    done = threading.Event()
    err = []

    def cb(vol, res):
        try:
            vol.mount_finish(res)
        except GLib.Error as e:
            err.append(e.message)
        done.set()
    v.mount(Gio.MountMountFlags.NONE, Gio.MountOperation(), None, cb)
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


COMMANDS = {
    "list": cmd_list, "watch": cmd_watch, "mkdir": cmd_mkdir, "newfile": cmd_newfile, "rename": cmd_rename,
    "copy": lambda sources, dest: cmd_transfer(sources, dest, False),
    "move": lambda sources, dest: cmd_transfer(sources, dest, True),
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


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "serve":
        serve()
    elif len(sys.argv) > 2 and sys.argv[1] == "call":
        _vm = Gio.VolumeMonitor.get()
        handle(json.dumps({"id": 0, "cmd": sys.argv[2], "args": json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}}))
    else:
        sys.exit(__doc__)
