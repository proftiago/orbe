#!/usr/bin/env python3
"""Motor do app de Configurações do Hyprland (quickshell/settings/).

Inspirado no HyprMod: as mudanças valem na hora (ao vivo) e ficam salvas num
arquivo próprio, sem mexer nos módulos escritos à mão:
  ~/.config/hypr/modules/settings.json   dados (lidos/gravados por este script)
  ~/.config/hypr/modules/settings.lua    gerado a partir do .json; carregado por
                                         último no hyprland.lua, então vence
Exceção: os atalhos moram no binds.lua e são editados lá (com backup).

Comandos (saída em JSON):
  schema                         opções com valores atuais
  set CHAVE VALOR_JSON           aplica ao vivo e salva (ex.: set general:gaps_in 10)
  set-many JSON                  várias de uma vez: {"chave": valor, ...}
  reset CHAVE                    volta ao valor dos módulos (tira do settings)
  monitors                       telas, modos disponíveis e ajustes salvos
  monitor-set NOME JSON          {"mode","scale","position"} ao vivo e salvo
  monitor-auto                   apaga os ajustes de tela (volta ao automático)
  cursors                        temas de cursor instalados
  cursor-set TEMA TAMANHO        troca o cursor (ao vivo e salvo)
  icons                          temas de ícones instalados (com prévia)
  icon-set TEMA                  troca os ícones (apps na hora; barra/menu ao reiniciar a interface)
  layouts | variants LAYOUT      layouts/variações de teclado
  binds                          atalhos do binds.lua
  bind-set LINHA TEXTO COMBO     troca a combinação da linha (TEXTO = a linha
                                 como foi lida, para não editar linha errada)

  locale-info | locale-set IDIOMA FORMATOS     idioma e formatos regionais
  time-info | timezones | time-tz ZONA | time-ntp on|off | time-set "AAAA-MM-DD HH:MM"
  net-info                        conexões ativas, IP, gateway e DNS
  printers | printer-default N | printer-test N | printer-remove N
  apps | app-preview PACOTE | app-remove PACOTE | shortcut-remove ARQUIVO
  storage | clean ALVO           ALVO: pkgcache | orphans | thumbnails | trash | journal
  fonts                           fontes instaladas (todas e monoespaçadas) e as atuais
  font-set ui|mono FAMÍLIA TAM    interface (GTK + rofi) ou terminal (kitty + GTK mono)
  font-install NOME               baixa uma família do Google Fonts (sem senha)

Ações de administrador usam o pkexec (o sistema pede a senha numa janela);
todo argumento é validado antes de chegar a elas.
"""
import glob
import json
import os
import re
import shutil
import subprocess
import sys

from i18n import PT, _  # noqa: E402  (mensagens no idioma do sistema)

HYPR = os.path.expanduser("~/.config/hypr")
DATA = os.path.join(HYPR, "modules/settings.json")
LUA = os.path.join(HYPR, "modules/settings.lua")
BINDS = os.path.join(HYPR, "modules/binds.lua")

# ---------------------------------------------------------------------------
# Opções. type: bool | int | float | choice | gap | alpha | offsety
# ---------------------------------------------------------------------------
FOLLOW = [["0", "Não"], ["1", "Sempre"], ["2", "Só ao clicar"], ["3", "Só o teclado"]]
SCHEMA = [
    {"id": "look", "title": "Aparência", "icon": "palette", "groups": [
        {"title": "Janelas", "options": [
            {"key": "general:gaps_in", "label": "Espaço entre janelas", "type": "gap", "min": 0, "max": 40, "unit": "px"},
            {"key": "general:gaps_out", "label": "Margem da tela", "type": "gap", "min": 0, "max": 60, "unit": "px"},
            {"key": "decoration:rounding", "label": "Arredondamento", "type": "int", "min": 0, "max": 32, "unit": "px"},
            {"key": "general:border_size", "label": "Borda", "type": "int", "min": 0, "max": 8, "unit": "px"},
            {"key": "general:layout", "label": "Organização das janelas", "type": "choice",
             "choices": [["dwindle", "Espiral"], ["master", "Mestre"]]},
            {"key": "general:resize_on_border", "label": "Redimensionar arrastando a borda", "type": "bool"},
        ]},
        {"title": "Transparência", "options": [
            {"key": "decoration:active_opacity", "label": "Janela em foco", "type": "float", "min": 0.5, "max": 1, "step": 0.01, "unit": "%"},
            {"key": "decoration:inactive_opacity", "label": "Janelas sem foco", "type": "float", "min": 0.5, "max": 1, "step": 0.01, "unit": "%"},
            {"key": "decoration:dim_inactive", "label": "Escurecer janelas sem foco", "type": "bool"},
        ]},
        {"title": "Sombra", "options": [
            {"key": "decoration:shadow:enabled", "label": "Sombra nas janelas", "type": "bool"},
            {"key": "decoration:shadow:range", "label": "Tamanho", "type": "int", "min": 0, "max": 60, "unit": "px"},
            {"key": "decoration:shadow:color", "label": "Intensidade", "type": "alpha", "min": 0, "max": 255, "unit": "%"},
            {"key": "decoration:shadow:offset", "label": "Distância", "type": "offsety", "min": 0, "max": 30, "unit": "px"},
            {"key": "decoration:shadow:render_power", "label": "Suavidade", "type": "int", "min": 1, "max": 4},
        ]},
        {"title": "Desfoque", "options": [
            {"key": "decoration:blur:enabled", "label": "Desfoque atrás de janelas transparentes", "type": "bool"},
            {"key": "decoration:blur:size", "label": "Tamanho", "type": "int", "min": 1, "max": 20},
            {"key": "decoration:blur:passes", "label": "Passadas", "type": "int", "min": 1, "max": 6},
            {"key": "decoration:blur:vibrancy", "label": "Vivacidade", "type": "float", "min": 0, "max": 1, "step": 0.01, "unit": "%"},
        ]},
        {"title": "Animações", "options": [
            {"key": "animations:enabled", "label": "Animações", "type": "bool"},
        ]},
    ]},
    {"id": "input", "title": "Teclado, mouse e touchpad", "icon": "keyboard", "groups": [
        {"title": "Teclado", "options": [
            {"key": "input:kb_layout", "label": "Layout", "type": "choice", "choices": "layouts"},
            {"key": "input:kb_variant", "label": "Variação", "type": "choice", "choices": "variants"},
            {"key": "input:repeat_delay", "label": "Atraso para repetir tecla", "type": "int", "min": 150, "max": 1000, "step": 10, "unit": "ms"},
            {"key": "input:repeat_rate", "label": "Velocidade de repetição", "type": "int", "min": 10, "max": 80, "unit": "/s"},
            {"key": "input:numlock_by_default", "label": "Num Lock ligado ao iniciar", "type": "bool"},
        ]},
        {"title": "Mouse", "options": [
            {"key": "input:sensitivity", "label": "Velocidade do ponteiro", "type": "float", "min": -1, "max": 1, "step": 0.05},
            {"key": "input:accel_profile", "label": "Aceleração", "type": "choice",
             "choices": [["", "Padrão"], ["adaptive", "Adaptativa"], ["flat", "Sem aceleração"]]},
            {"key": "input:natural_scroll", "label": "Rolagem natural", "type": "bool"},
            {"key": "input:scroll_factor", "label": "Velocidade da rolagem", "type": "float", "min": 0.2, "max": 3, "step": 0.1, "unit": "×"},
            {"key": "input:left_handed", "label": "Modo canhoto", "type": "bool"},
            {"key": "input:follow_mouse", "label": "Foco segue o mouse", "type": "choice", "choices": FOLLOW},
            {"key": "cursor:hide_on_key_press", "label": "Esconder o cursor ao digitar", "type": "bool"},
            {"key": "cursor:inactive_timeout", "label": "Esconder o cursor parado (0 = nunca)", "type": "float", "min": 0, "max": 30, "step": 1, "unit": " s"},
        ]},
        {"title": "Touchpad", "options": [
            {"key": "input:touchpad:natural_scroll", "label": "Rolagem natural", "type": "bool"},
            {"key": "input:touchpad:tap_to_click", "label": "Tocar para clicar", "type": "bool"},
            {"key": "input:touchpad:disable_while_typing", "label": "Desligar enquanto digita", "type": "bool"},
            {"key": "input:touchpad:clickfinger_behavior", "label": "Dois dedos = clique direito", "type": "bool"},
            {"key": "input:touchpad:scroll_factor", "label": "Velocidade da rolagem", "type": "float", "min": 0.2, "max": 3, "step": 0.1, "unit": "×"},
        ]},
    ]},
    {"id": "monitors", "title": "Monitores", "icon": "monitor", "special": "monitors"},
    {"id": "binds", "title": "Atalhos de teclado", "icon": "keys", "special": "binds"},
]
OPTIONS = {o["key"]: o for s in SCHEMA for g in s.get("groups", []) for o in g["options"]}


def out(obj):
    print(json.dumps(obj, ensure_ascii=False))


def fail(msg):
    print(msg, file=sys.stderr)
    sys.exit(1)


def hyprctl(*args):
    r = subprocess.run(["hyprctl", *args], capture_output=True, text=True)
    return r.stdout


def live(lua):
    """Roda Lua no Hyprland em execução (o dispatch exige devolver uma ação)."""
    r = hyprctl("dispatch", f'(function() {lua} return hl.dsp.exec_cmd("true") end)()')
    if r.strip() != "ok":
        fail(_("Hyprland recusou: ") + r.strip())


# ---------------------------------------------------------------------------
# Leitura dos valores atuais
# ---------------------------------------------------------------------------
def current(key):
    try:
        j = json.loads(hyprctl("getoption", key, "-j"))
    except json.JSONDecodeError:
        return None
    t = OPTIONS[key]["type"]
    if "css" in j:                                   # gaps: "8 8 8 8"
        return int(j["css"].split()[0])
    if "gradient" in j:                              # cor: "80000000 0deg" → alfa
        return int(j["gradient"].split()[0][:2], 16)
    if "vec2" in j:                                  # deslocamento: [0, 8] → y
        return int(j["vec2"][1])
    if "bool" in j:
        return bool(j["bool"])
    if "int" in j:
        return bool(j["int"]) if t == "bool" else (str(j["int"]) if t == "choice" else j["int"])
    if "float" in j:
        return round(j["float"], 3)
    if "str" in j:
        return "" if j["str"] == "[[EMPTY]]" else j["str"]
    return None


def schema():
    saved = load()["options"]
    res = []
    for s in SCHEMA:
        s = json.loads(json.dumps(s))
        s["title"] = _(s["title"])
        for g in s.get("groups", []):
            g["title"] = _(g["title"])
            for o in g["options"]:
                o["label"] = _(o["label"])
                if isinstance(o.get("choices"), list):
                    o["choices"] = [[k, _(v)] for k, v in o["choices"]]
                o["value"] = current(o["key"])
                o["custom"] = o["key"] in saved
                if o.get("choices") == "layouts":
                    o["choices"] = layouts()
                elif o.get("choices") == "variants":
                    o["choices"] = variants(current("input:kb_layout") or "us")
        res.append(s)
    return res


# ---------------------------------------------------------------------------
# Gravação: settings.json → settings.lua
# ---------------------------------------------------------------------------
def load():
    try:
        with open(DATA) as f:
            d = json.load(f)
    except (OSError, json.JSONDecodeError):
        d = {}
    d.setdefault("options", {})
    d.setdefault("monitors", {})
    d.setdefault("cursor", {})
    d.setdefault("icons", {})
    return d


def lua_value(key, v):
    """Valor já no formato que o hl.config espera."""
    t = OPTIONS[key]["type"]
    if t == "alpha":
        return f"0x{int(v):02x}000000"
    if t == "offsety":
        return json.dumps(f"0 {int(v)}")
    if t == "bool":
        return "true" if v else "false"
    if t == "choice" and key == "input:follow_mouse":
        return str(int(v))
    if isinstance(v, str):
        return json.dumps(v)
    return repr(round(v, 3)) if isinstance(v, float) else str(v)


def lua_table(key, v):
    """"decoration:shadow:range", 24 → { decoration = { shadow = { range = 24 } } }"""
    parts = key.split(":")
    s = lua_value(key, v)
    for p in reversed(parts):
        s = f"{{ {p} = {s} }}"
    return s


def save(d):
    tmp = DATA + ".tmp"
    with open(tmp, "w") as f:
        json.dump(d, f, ensure_ascii=False, indent=2)
    os.replace(tmp, DATA)
    lines = [
        "-- Gerado pelo app Configurações (hypr/scripts/hyprsettings.py) a partir do",
        "-- settings.json. Não edite à mão: é reescrito a cada mudança. Para voltar",
        "-- tudo ao que está nos outros módulos, apague settings.json e settings.lua.",
        "",
        "HYPR_SETTINGS = {",
        "    monitors = {",
    ]
    for name, m in sorted(d["monitors"].items()):
        fields = ", ".join(f"{k} = {json.dumps(v)}" for k, v in m.items())
        lines.append(f"        [{json.dumps(name)}] = {{ {fields} }},")
    lines += ["    },", "}", ""]
    # Telas escolhidas no app valem já ao carregar (o monitors.lua também as
    # respeita quando uma tela é plugada/desplugada)
    for name, m in sorted(d["monitors"].items()):
        lines.append("hl.monitor({ output = %s, mode = %s, position = %s, scale = %s })" % (
            json.dumps(name), json.dumps(m["mode"]), json.dumps(m["position"]), repr(float(m["scale"]))))
    for key in sorted(d["options"]):
        if key in OPTIONS:
            lines.append(f"hl.config({lua_table(key, d['options'][key])})")
    c = d["cursor"]
    if c.get("theme"):
        lines += ["", f'hl.env("XCURSOR_THEME", {json.dumps(c["theme"])})',
                  f'hl.env("XCURSOR_SIZE", "{int(c.get("size", 24))}")',
                  f'hl.env("HYPRCURSOR_SIZE", "{int(c.get("size", 24))}")']
    if d.get("icons", {}).get("theme"):
        lines += ["", f'hl.env("QS_ICON_THEME", {json.dumps(d["icons"]["theme"])})']
    lines.append("")
    with open(LUA + ".tmp", "w") as f:
        f.write("\n".join(lines))
    os.replace(LUA + ".tmp", LUA)


def coerce(key, v):
    o = OPTIONS[key]
    if o["type"] in ("int", "gap", "alpha", "offsety"):
        v = int(round(max(o["min"], min(o["max"], float(v)))))
    elif o["type"] == "float":
        v = round(max(o["min"], min(o["max"], float(v))), 3)
    elif o["type"] == "bool":
        v = bool(v)
    else:
        v = str(v)
    return v


def set_many(values):
    """Aplica tudo num só comando ao vivo e grava uma vez."""
    for key in values:
        if key not in OPTIONS:
            fail(_("Opção desconhecida: {}").format(key))
    values = {k: coerce(k, v) for k, v in values.items()}
    live(" ".join(f"hl.config({lua_table(k, v)})" for k, v in values.items()))
    d = load()
    d["options"].update(values)
    save(d)
    return values


def set_option(key, raw):
    return set_many({key: json.loads(raw)})[key]


def reset_option(key):
    d = load()
    d["options"].pop(key, None)
    save(d)
    hyprctl("reload")


# ---------------------------------------------------------------------------
# Monitores
# ---------------------------------------------------------------------------
def monitors():
    mons = json.loads(hyprctl("monitors", "-j") or "[]")
    saved = load()["monitors"]
    res = []
    for m in mons:
        modes = []
        for md in m.get("availableModes", []):
            mm = re.match(r"(\d+)x(\d+)@([\d.]+)Hz", md)
            if mm:
                w, h, r = int(mm[1]), int(mm[2]), float(mm[3])
                label = f"{w}×{h} · {round(r)} Hz"
                value = f"{w}x{h}@{r:.2f}"
                if not any(x["label"] == label for x in modes):
                    modes.append({"label": label, "value": value, "w": w, "h": h, "r": r})
        modes.sort(key=lambda x: (-x["w"] * x["h"], -x["r"]))
        res.append({
            "name": m["name"], "description": m.get("description", ""),
            "width": m["width"], "height": m["height"], "refresh": round(m["refreshRate"], 2),
            "scale": m["scale"], "x": m["x"], "y": m["y"], "focused": m.get("focused", False),
            "modes": modes, "saved": saved.get(m["name"]),
            "current": f"{m['width']}x{m['height']}@{m['refreshRate']:.2f}",
        })
    return res


def monitor_set(name, raw):
    want = json.loads(raw)
    mons = {m["name"]: m for m in monitors()}
    if name not in mons:
        fail(_("Tela não encontrada: {}").format(name))
    m = mons[name]
    cfg = {
        "mode": want.get("mode") or m["current"],
        "scale": float(want.get("scale") or m["scale"]),
        "position": want.get("position") or f"{m['x']}x{m['y']}",
    }
    live("hl.monitor({ output = %s, mode = %s, position = %s, scale = %s })" % (
        json.dumps(name), json.dumps(cfg["mode"]), json.dumps(cfg["position"]), repr(cfg["scale"])))
    d = load()
    d["monitors"][name] = cfg
    save(d)
    return cfg


def monitor_auto():
    d = load()
    d["monitors"] = {}
    save(d)
    hyprctl("reload")


# ---------------------------------------------------------------------------
# Cursor e teclado
# ---------------------------------------------------------------------------
def cursors():
    themes = set()
    for base in (os.path.expanduser("~/.local/share/icons"), os.path.expanduser("~/.icons"), "/usr/share/icons"):
        for d in glob.glob(os.path.join(base, "*", "cursors")):
            name = os.path.basename(os.path.dirname(d))
            if name != "default":
                themes.add(name)
    gs = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "cursor-theme"],
                        capture_output=True, text=True).stdout.strip().strip("'")
    cur = load()["cursor"].get("theme") or os.environ.get("XCURSOR_THEME") or gs
    size = load()["cursor"].get("size", int(os.environ.get("XCURSOR_SIZE", 24)))
    themes = sorted(themes, key=str.lower)
    info = {}
    for t in themes:
        try:
            info[t] = cursor_preview(t)
        except Exception:
            pass
    return {"themes": themes, "current": cur, "size": size, "info": info}


# Miniaturas dos cursores (Configurações › Aparência › Cursor): a seta em PNG e o
# "carregando" em GIF quando o tema é animado. Ficam em ~/.cache/orbe/cursor-previews.
PREVIEW_DIR = os.path.expanduser("~/.cache/orbe/cursor-previews")


def _theme_dir(theme):
    for base in (os.path.expanduser("~/.local/share/icons"), os.path.expanduser("~/.icons"), "/usr/share/icons"):
        d = os.path.join(base, theme, "cursors")
        if os.path.isdir(d):
            return d
    return None


def _xcursor_frames(path, want=48):
    import struct
    data = open(path, "rb").read()
    if data[:4] != b"Xcur":
        return []
    hsize, _ver, ntoc = struct.unpack_from("<III", data, 4)
    toc = [struct.unpack_from("<III", data, 16 + i * 12) for i in range(ntoc)]
    imgs = [(sub, pos) for typ, sub, pos in toc if typ == 0xFFFD0002]
    if not imgs:
        return []
    best = min({s for s, _ in imgs}, key=lambda s: (abs(s - want), -s))
    frames = []
    from PIL import Image
    for sub, pos in imgs:
        if sub != best:
            continue
        _h, _t, _s, _v, w, h, _xh, _yh, delay = struct.unpack_from("<IIIIIIIII", data, pos)
        px = data[pos + 36: pos + 36 + w * h * 4]
        im = Image.frombuffer("RGBA", (w, h), px, "raw", "BGRA", 0, 1)
        frames.append((im.copy(), max(20, delay or 50)))
    return frames


def cursor_preview(theme):
    d = _theme_dir(theme)
    if not d:
        return {}
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    stamp = str(int(os.path.getmtime(d)))
    out = {}
    for kind, names in (("ptr", ("left_ptr", "default", "arrow")), ("wait", ("watch", "wait", "progress", "left_ptr_watch"))):
        src = next((os.path.join(d, n) for n in names if os.path.exists(os.path.join(d, n))), None)
        if not src:
            continue
        png = os.path.join(PREVIEW_DIR, f"{theme}.{kind}.{stamp}.png")
        gif = os.path.join(PREVIEW_DIR, f"{theme}.{kind}.{stamp}.webp")
        if os.path.exists(gif):
            out[kind] = gif; out[kind + "Anim"] = True; continue
        if os.path.exists(png):
            out[kind] = png; continue
        for old in glob.glob(os.path.join(PREVIEW_DIR, f"{glob.escape(theme)}.{kind}.*")):
            os.remove(old)
        fr = _xcursor_frames(src)
        if not fr:
            continue
        if len(fr) > 1:
            # WebP animado: mantém a transparência (o Qt toca com AnimatedImage)
            fr[0][0].save(gif, format="WEBP", save_all=True, append_images=[im for im, _ in fr[1:]],
                          duration=[dl for _, dl in fr], loop=0, lossless=True)
            out[kind] = gif; out[kind + "Anim"] = True
        else:
            fr[0][0].save(png)
            out[kind] = png
    out["animated"] = bool(out.get("ptrAnim") or out.get("waitAnim"))
    return out


def cursor_set(theme, size):
    size = int(size)
    subprocess.run(["hyprctl", "setcursor", theme, str(size)], capture_output=True)
    for k, v in (("cursor-theme", theme), ("cursor-size", str(size))):
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", k, v], capture_output=True)
    for gtk in ("gtk-3.0", "gtk-4.0"):
        p = os.path.expanduser(f"~/.config/{gtk}/settings.ini")
        if os.path.isfile(p):
            s = open(p).read()
            s = re.sub(r"(?m)^gtk-cursor-theme-name=.*$", f"gtk-cursor-theme-name={theme}", s)
            s = re.sub(r"(?m)^gtk-cursor-theme-size=.*$", f"gtk-cursor-theme-size={size}", s)
            open(p, "w").write(s)
    default = os.path.expanduser("~/.local/share/icons/default")
    os.makedirs(default, exist_ok=True)
    with open(os.path.join(default, "index.theme"), "w") as f:
        f.write(f"[Icon Theme]\nInherits={theme}\n")
    d = load()
    d["cursor"] = {"theme": theme, "size": size}
    save(d)


# ---------------------------------------------------------------------------
# Ícones
# ---------------------------------------------------------------------------
ICON_AUTO = "MacTahoe-accent"   # gerado pelo apply-theme na cor de destaque
ICON_BASES = (os.path.expanduser("~/.local/share/icons"), os.path.expanduser("~/.icons"), "/usr/share/icons")
ICON_HIDE = {"default", "hicolor", "locolor", "orbe-appimage", "AdwaitaLegacy"}
ICON_PREVIEW = [["folder", "Places"], ["user-home", "Places"],
                ["org.gnome.Nautilus", "Applications", "system-file-manager"],
                ["firefox", "Applications", "web-browser"],
                ["utilities-terminal", "Applications", "kitty"],
                ["preferences-system", "Applications", "org.gnome.Settings"]]


def _icon_index(name):
    for base in ICON_BASES:
        p = os.path.join(base, name, "index.theme")
        if os.path.isfile(p):
            return os.path.dirname(p)
    return None


def _ini(path):
    sec, out_ = None, {}
    try:
        for line in open(path, errors="replace"):
            line = line.strip()
            if line.startswith("["):
                sec = line[1:-1]; out_.setdefault(sec, {})
            elif "=" in line and sec:
                k, _sp, v = line.partition("="); out_[sec][k.strip()] = v.strip()
    except OSError:
        pass
    return out_


def _find_icon(theme, names, context, depth=0, seen=None):
    seen = seen if seen is not None else set()
    if depth > 4 or theme in seen:
        return None
    seen.add(theme)
    root = _icon_index(theme)
    if not root:
        return None
    ini = _ini(os.path.join(root, "index.theme"))
    dirs = [d for d in ini.get("Icon Theme", {}).get("Directories", "").split(",") if d]
    def rank(d):
        info = ini.get(d, {})
        size = int(info.get("Size", "0") or 0)
        scal = info.get("Type", "") == "Scalable"
        return (0 if scal else 1, abs(size - 48))
    cand = sorted([d for d in dirs if ini.get(d, {}).get("Context", "") == context
                   and "symbolic" not in d], key=rank)
    for name in names:
        for d in cand:
            for ext in (".svg", ".png"):
                f = os.path.join(root, d, name + ext)
                if os.path.exists(f):
                    return os.path.realpath(f)
    for parent in ini.get("Icon Theme", {}).get("Inherits", "").split(","):
        if parent.strip() and parent.strip() != "hicolor":
            r = _find_icon(parent.strip(), names, context, depth + 1, seen)
            if r:
                return r
    return None


def icons():
    found = {}
    for base in ICON_BASES:
        for idx in glob.glob(os.path.join(base, "*", "index.theme")):
            name = os.path.basename(os.path.dirname(idx))
            if name in ICON_HIDE or name in found:
                continue
            # MacTahoe colorido: a opção "Automático" já escolhe a cor do destaque
            if re.match(r"MacTahoe-(blue|green|grey|nord|orange|purple|red|yellow)", name):
                continue
            ini = _ini(idx).get("Icon Theme", {})
            dirs = [d for d in ini.get("Directories", "").split(",") if d]
            if not dirs and name != ICON_AUTO:
                continue   # só cursor
            found[name] = ini.get("Name", name)
    names = sorted(found, key=lambda n: (n != ICON_AUTO, n.lower()))
    out_ = []
    for n in names:
        prev = [_find_icon(n, e[:1] + e[2:], e[1]) for e in ICON_PREVIEW]
        label = (_("Automático (cor de destaque)") if PT else "Automatic (accent color)") if n == ICON_AUTO else found[n]
        out_.append({"id": n, "name": label, "preview": [p for p in prev if p][:5]})
    cur = load()["icons"].get("theme") or ICON_AUTO
    return {"themes": out_, "current": cur}


def icon_set(theme):
    if not _icon_index(theme):
        raise SystemExit(json.dumps({"error": "tema não encontrado"}))
    for gtk in ("gtk-3.0", "gtk-4.0"):
        p = os.path.expanduser(f"~/.config/{gtk}/settings.ini")
        if os.path.isfile(p):
            s = open(p).read()
            if re.search(r"(?m)^gtk-icon-theme-name=", s):
                s = re.sub(r"(?m)^gtk-icon-theme-name=.*$", f"gtk-icon-theme-name={theme}", s)
            else:
                s = s.replace("[Settings]", f"[Settings]\ngtk-icon-theme-name={theme}", 1)
            open(p, "w").write(s)
    q = os.path.expanduser("~/.config/qt6ct/qt6ct.conf")
    if os.path.isfile(q):
        s = open(q).read()
        s = re.sub(r"(?m)^icon_theme=.*$", f"icon_theme={theme}", s)
        open(q, "w").write(s)
    # GTK relê os ícones quando o nome muda
    subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", "Adwaita"], capture_output=True)
    subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", theme], capture_output=True)
    d = load()
    d["icons"] = {"theme": theme}
    save(d)
    # Apps fora do pacote ganham o formato do tema novo
    subprocess.run(["python3", "-I", os.path.join(os.path.dirname(os.path.abspath(__file__)), "orbe-uniform-icons")],
                   capture_output=True)


def layouts():
    r = subprocess.run(["localectl", "list-x11-keymap-layouts"], capture_output=True, text=True)
    names = {"br": "Português (Brasil)", "us": "Inglês (EUA)", "pt": "Português (Portugal)",
             "es": "Espanhol", "latam": "Espanhol (América Latina)", "gb": "Inglês (Reino Unido)",
             "de": "Alemão", "fr": "Francês", "it": "Italiano", "jp": "Japonês"}
    all_ = r.stdout.split()
    if not PT:
        # Descrições do próprio xkb (em inglês): "br Portuguese (Brazil)"
        xkb = {}
        try:
            sect = False
            for line in open("/usr/share/X11/xkb/rules/evdev.lst"):
                if line.startswith("!"):
                    sect = line.strip() == "! layout"
                elif sect and line.strip():
                    k, _sp, desc = line.strip().partition(" ")
                    xkb[k] = desc.strip()
        except OSError:
            pass
        common = [k for k in ("us", "br", "gb", "pt", "es", "latam", "de", "fr", "it", "jp") if k in all_]
        return [[k, f"{xkb.get(k, k)} ({k})"] for k in common + [k for k in all_ if k not in common]]
    first = [k for k in names if k in all_]
    return [[k, f"{names[k]} ({k})"] for k in first] + [[k, k] for k in all_ if k not in names]


def variants(layout):
    r = subprocess.run(["localectl", "list-x11-keymap-variants", layout], capture_output=True, text=True)
    return [["", _("Padrão")]] + [[v, v] for v in r.stdout.split()]


# ---------------------------------------------------------------------------
# Atalhos (binds.lua)
# ---------------------------------------------------------------------------
ACTIONS = [
    (r'window\.close', "Fechar janela"), (r'window\.float', "Janela flutuante (liga/desliga)"),
    (r'window\.fullscreen', "Tela cheia"), (r'window\.pseudo', "Pseudo-lado a lado"),
    (r'layout\("togglesplit"\)', "Alternar divisão"), (r'dsp\.exit', "Sair do Hyprland"),
    (r'lock-session', "Bloquear a tela"), (r'hyprctl reload', "Recarregar configuração"),
    (r'island launcher', "Lançador de apps"), (r'cliphist|island clipboard', "Histórico da área de transferência"),
    (r'island emoji', "Seletor de emojis"), (r'island system', "Monitor do sistema"),
    (r'island power', "Menu de energia"), (r'keybinds toggle', "Guia de atalhos"),
    (r'recorder toggle', "Gravar a tela (de novo para parar)"), (r'recorder area', "Gravar uma área da tela"),
    (r'snap left', "Encaixar na metade esquerda"), (r'snap right', "Encaixar na metade direita"),
    (r'snap up', "Ocupar a tela toda"), (r'snap down', "Voltar para o lado a lado"),
    (r'snap center', "Centralizar janela"),
    (r'files-open', "Abrir o gerenciador de arquivos"),
    (r'wallhaven', "Novo wallpaper"), (r'screenshot\.sh area', "Captura de uma área"),
    (r'screenshot\.sh full', "Captura da tela inteira"), (r'toggle_special', "Mostrar/esconder rascunho"),
    (r'special:magic', "Mover janela para o rascunho"), (r'"m\+1"', "Próximo workspace"),
    (r'"m-1"', "Workspace anterior"), (r'window\.drag', "Mover janela com o mouse"),
    (r'window\.resize', "Redimensionar com o mouse"), (r'5%\+"\)?, \{ locked = true, repeating = true \}\)?$|set-volume -l 1', "Aumentar volume"),
    (r'set-volume @DEFAULT_AUDIO_SINK@ 5%-', "Diminuir volume"), (r'SINK@ toggle', "Silenciar som"),
    (r'SOURCE@ toggle', "Silenciar microfone"), (r'set 5%\+', "Aumentar brilho"), (r'set 5%-', "Diminuir brilho"),
    (r'playerctl next', "Próxima música"), (r'playerctl previous', "Música anterior"),
    (r'play-pause', "Tocar/pausar"),
]
DIRS = {"left": "esquerda", "right": "direita", "up": "cima", "down": "baixo"}


def describe(line, locals_):
    m = re.search(r'focus\(\{ direction = "(\w+)" \}\)', line)
    if m:
        return _("Foco para {}").format(_(DIRS.get(m[1], m[1])))
    m = re.search(r'exec_cmd\((\w+)\)', line)
    if m and m[1] in locals_:
        return _("Abrir {}").format(locals_[m[1]])
    for pat, label in ACTIONS:
        if re.search(pat, line):
            return _(label)
    m = re.search(r'exec_cmd\("([^"]+)"\)', line)
    return _("Executar: {}").format(m[1]) if m else re.sub(r"\s+", " ", line.split(",", 1)[1].strip())[:60]


def lua_combo(expr, locals_):
    """Avalia a combinação: mod .. " + D" → "SUPER + D". None se não der."""
    parts = [p.strip() for p in expr.split("..")]
    res = ""
    for p in parts:
        if re.fullmatch(r'"[^"]*"', p):
            res += p[1:-1]
        elif p in locals_:
            res += locals_[p]
        else:
            return None
    return res


def binds():
    lines = open(BINDS).read().split("\n")
    locals_, res, section, depth, submap = {}, [], "", 0, 0
    prev_comment = False
    for i, line in enumerate(lines):
        s = line.strip()
        m = re.match(r'local (\w+)\s*=\s*"([^"]*)"', s)
        if m:
            locals_[m[1]] = m[2]
        code = s.split("--", 1)[0]
        # Blocos: for/if/function abrem, "end" fecha (as funções dos atalhos
        # do Alt+Tab também contam, senão as seções seguintes se perdem)
        opens = len(re.findall(r'\b(for|if|function)\b', code))
        # Atalhos internos de um submapa (ex.: o seletor do Alt+Tab) não aparecem
        if "define_submap(" in code:
            submap = depth + 1
        depth += opens
        if re.match(r'end\b', code):
            depth -= 1
            if submap and depth < submap:
                submap = 0
        is_comment = s.startswith("-- ")
        # Seção = primeira linha de um bloco de comentários, sem os detalhes
        if is_comment and depth == 0 and not prev_comment and not s.startswith("-- Atalhos"):
            section = re.split(r"\s\(|:", s[3:], maxsplit=1)[0].strip()
        prev_comment = is_comment
        if submap:
            continue
        # Alt+Tab: o atalho chama uma função Lua (switcher) em vez de um dispatcher
        m = re.match(r'hl\.bind\((.+?),\s*switcher\((-?1)\)\)', s)
        if m:
            res.append({"line": i, "text": line, "section": _(section), "combo": lua_combo(m[1], locals_) or m[1],
                        "label": _("Alternar janelas" if m[2] == "1" else "Alternar janelas (voltando)"),
                        "note": _("Segure Alt; soltar troca de janela"), "editable": False, "mouse": False,
                        "search": "alt tab janelas seletor windows switcher"})
            continue
        m = re.match(r'hl\.bind\((.+?),\s*(hl\.dsp\..*)$', s)
        if not m:
            continue
        combo = lua_combo(m[1], locals_)
        comment = re.search(r'\)\s*--\s*(.+)$', s)
        # Atalhos gerados num laço (workspaces 1–5): mostrados, mas não editáveis
        if combo is None and m[1].endswith(".. i") and "workspace = i" in s:
            base = lua_combo(m[1][:m[1].rindex("..")].strip(), locals_) or ""
            label = "Mover janela para o workspace" if "window.move" in s else "Ir para o workspace"
            res.append({"line": i, "text": line, "section": _(section), "combo": base + "1–5",
                        "label": _(label), "note": "", "editable": False, "mouse": False,
                        "search": label + " " + section})
            continue
        lab = describe(s, {k: v for k, v in locals_.items() if k not in ("mod", "scripts")})
        note = _(comment[1]) if comment else ""
        # Comando sem nome conhecido ("Executar: qs ipc call …"): o comentário da linha vira o nome
        # (também "exec_cmd(scripts .. "app")", que antes aparecia como código)
        if comment and "exec_cmd(" in s and (lab.startswith(_("Executar: {}").split("{")[0]) or "exec_cmd" in lab):
            raw = re.split(r"\s*[:(…]\s*", comment[1], maxsplit=1)[0].strip() or comment[1]
            cap = raw[:1].upper() + raw[1:]
            lab, note = _(cap), ""
        res.append({
            "line": i, "text": line, "section": _(section), "combo": combo or m[1],
            "label": lab,
            "note": note,
            "editable": combo is not None and depth == 0,
            "mouse": "mouse" in (combo or ""),
            # Busca também pelos textos originais (em português), além dos traduzidos
            "search": " ".join([describe_pt(s), section, comment[1] if comment else ""]),
        })
    return res


def describe_pt(line):
    """O nome da ação sem tradução (para a busca achar em português também)."""
    for pat, label in ACTIONS:
        if re.search(pat, line):
            return label
    return ""


def bind_set(line_no, original, combo):
    combo = re.sub(r"\s*\+\s*", " + ", combo.strip())
    if not re.fullmatch(r"[A-Za-z0-9_:+ ]+", combo):
        fail(_("Combinação inválida: {}").format(combo))
    with open(BINDS) as f:
        lines = f.read().split("\n")
    line_no = int(line_no)
    if line_no >= len(lines) or lines[line_no] != original:
        fail("O binds.lua mudou desde que foi lido. Abra a lista de novo.")
    for b in binds():
        if b["combo"] == combo and b["line"] != line_no:
            fail(_("{} já é usado por: {}").format(combo, b['label']))
    expr = ('mod .. " + ' + combo[len("SUPER + "):] + '"') if combo.startswith("SUPER + ") else json.dumps(combo)
    new = re.sub(r'hl\.bind\((.+?),(\s*hl\.dsp\.)', lambda m: f"hl.bind({expr},{m[2]}", original, count=1)
    backup = BINDS + ".bak"
    shutil.copyfile(BINDS, backup)
    lines[line_no] = new
    with open(BINDS, "w") as f:
        f.write("\n".join(lines))
    hyprctl("reload")
    errors = hyprctl("configerrors").strip()
    if errors:
        shutil.copyfile(backup, BINDS)
        hyprctl("reload")
        fail(_("O Hyprland recusou a mudança (desfeita): {}").format(errors.splitlines()[0]))
    return {"combo": combo, "text": new}


# ---------------------------------------------------------------------------
# Utilitários
# ---------------------------------------------------------------------------
def run(*cmd, check=False, env=None):
    r = subprocess.run(cmd, capture_output=True, text=True,
                       env=dict(os.environ, LC_ALL="C", **(env or {})))
    if check and r.returncode != 0:
        fail((r.stderr or r.stdout).strip().splitlines()[-1] if (r.stderr or r.stdout).strip() else "Falhou")
    return r


def as_root(*cmd):
    """Roda como administrador: o polkit mostra a janela de senha."""
    r = subprocess.run(["pkexec", *cmd], capture_output=True, text=True, env=dict(os.environ, LC_ALL="C"))
    if r.returncode in (126, 127):           # janela de senha fechada ou negada
        fail(_("Cancelado: a senha não foi confirmada"))
    if r.returncode != 0:
        msg = (r.stderr or r.stdout).strip().splitlines()
        fail(msg[-1] if msg else "Falhou")
    return r


def human(n):
    for u in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024 or u == "TB":
            return f"{n:.1f} {u}" if u not in ("B", "KB") else f"{n:.0f} {u}"
        n /= 1024


# ---------------------------------------------------------------------------
# Idioma e região
# ---------------------------------------------------------------------------
LOCALE_RE = re.compile(r"^[a-z]{2,3}_[A-Z]{2}\.UTF-8$")
LOCALE_NAMES = {
    "pt_BR.UTF-8": "Português (Brasil)", "pt_PT.UTF-8": "Português (Portugal)",
    "en_US.UTF-8": "English (United States)", "en_GB.UTF-8": "English (United Kingdom)",
    "es_ES.UTF-8": "Español (España)", "es_MX.UTF-8": "Español (México)",
    "fr_FR.UTF-8": "Français", "de_DE.UTF-8": "Deutsch", "it_IT.UTF-8": "Italiano",
    "ja_JP.UTF-8": "日本語", "zh_CN.UTF-8": "中文 (简体)",
}


def locale_info():
    conf = {}
    try:
        for line in open("/etc/locale.conf"):
            k, _, v = line.strip().partition("=")
            if k:
                conf[k] = v.strip('"')
    except OSError:
        pass
    generated = run("localectl", "list-locales").stdout.split()
    available = []
    try:
        for line in open("/etc/locale.gen"):
            m = re.match(r"^#?\s*([a-z]{2,3}_[A-Z]{2}\.UTF-8) UTF-8", line)
            if m:
                available.append(m[1])
    except OSError:
        pass
    order = list(LOCALE_NAMES) + sorted(set(available) - set(LOCALE_NAMES))
    return {
        "lang": conf.get("LANG", "C.UTF-8"),
        "formats": conf.get("LC_TIME", conf.get("LANG", "C.UTF-8")),
        "locales": [{"id": l, "name": LOCALE_NAMES.get(l, l), "generated": l in generated}
                    for l in order if l in available or l in generated],
    }


def locale_set(lang, formats):
    for l in (lang, formats):
        if not LOCALE_RE.match(l):
            fail(_("Idioma inválido: {}").format(l))
    info = locale_info()
    ids = {x["id"] for x in info["locales"]}
    if lang not in ids or formats not in ids:
        fail(_("Idioma não disponível neste sistema"))
    need = sorted({l for l in (lang, formats) if not any(x["id"] == l and x["generated"] for x in info["locales"])})
    # Um único pkexec: ativa no locale.gen (se preciso), gera e grava o locale.conf
    script = ""
    for l in need:
        script += f"sed -i 's/^#\\s*{re.escape(l)} UTF-8/{l} UTF-8/' /etc/locale.gen && "
    if need:
        script += "locale-gen >/dev/null && "
    fmt = " ".join(f"{k}={formats}" for k in ("LC_TIME", "LC_NUMERIC", "LC_MONETARY", "LC_MEASUREMENT", "LC_PAPER"))
    script += f"localectl set-locale LANG={lang} {fmt}"
    as_root("sh", "-c", script)
    return {"ok": True, "needsRelogin": True}


# ---------------------------------------------------------------------------
# Data e hora
# ---------------------------------------------------------------------------
def time_info():
    props = {}
    for line in run("timedatectl", "show").stdout.splitlines():
        k, _, v = line.partition("=")
        props[k] = v
    return {"timezone": props.get("Timezone", ""), "ntp": props.get("NTP") == "yes",
            "synced": props.get("NTPSynchronized") == "yes", "canNtp": props.get("CanNTP") == "yes"}


def timezones():
    return run("timedatectl", "list-timezones").stdout.split()


def time_tz(tz):
    if tz not in timezones():
        fail(_("Fuso inválido: {}").format(tz))
    run("timedatectl", "set-timezone", tz, check=True)


def time_ntp(on):
    run("timedatectl", "set-ntp", "true" if on == "on" else "false", check=True)


def time_set(value):
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2} \d{2}:\d{2}(:\d{2})?", value):
        fail(_("Use o formato AAAA-MM-DD HH:MM"))
    run("timedatectl", "set-time", value, check=True)


# ---------------------------------------------------------------------------
# Rede
# ---------------------------------------------------------------------------
def net_info():
    conns = []
    for line in run("nmcli", "-t", "-f", "NAME,TYPE,DEVICE", "con", "show", "--active").stdout.splitlines():
        parts = re.split(r"(?<!\\):", line)
        if len(parts) >= 3 and parts[1] not in ("loopback", "bridge"):
            dev = parts[2]
            show = {}
            for l in run("nmcli", "-t", "-f", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,GENERAL.HWADDR", "dev", "show", dev).stdout.splitlines():
                k, _, v = l.partition(":")
                show.setdefault(re.sub(r"\[\d+\]$", "", k), []).append(v.replace("\\:", ":"))
            conns.append({
                "name": parts[0].replace("\\:", ":"), "type": {"802-11-wireless": "Wi-Fi", "802-3-ethernet": "Cabo",
                                                              "vpn": "VPN", "wireguard": "WireGuard"}.get(parts[1], parts[1]),
                "device": dev, "ip": (show.get("IP4.ADDRESS") or [""])[0],
                "gateway": (show.get("IP4.GATEWAY") or [""])[0], "dns": [d for d in show.get("IP4.DNS", []) if d],
                "mac": (show.get("GENERAL.HWADDR") or [""])[0],
            })
    return {"connections": conns}


# ---------------------------------------------------------------------------
# Impressoras (CUPS)
# ---------------------------------------------------------------------------
PRINTER_RE = re.compile(r"^[A-Za-z0-9_.@-]+$")


def printers():
    default = run("lpstat", "-d").stdout
    m = re.search(r"destination: (\S+)", default)
    user_default = ""
    try:
        for line in open(os.path.expanduser("~/.cups/lpoptions")):
            if line.startswith("Default "):
                user_default = line.split()[1]
    except OSError:
        pass
    res = []
    for line in run("lpstat", "-p").stdout.splitlines():
        mm = re.match(r"printer (\S+) (is idle|now printing|disabled)", line)
        if mm:
            res.append({"name": mm[1], "state": {"is idle": "Pronta", "now printing": "Imprimindo",
                                                 "disabled": "Desativada"}[mm[2]]})
    running = run("systemctl", "is-active", "cups").stdout.strip() == "active"
    return {"printers": res, "default": user_default or (m[1] if m else ""), "cups": running,
            "hasTool": shutil.which("system-config-printer") is not None}


def printer_check(name):
    if not PRINTER_RE.match(name) or name not in {p["name"] for p in printers()["printers"]}:
        fail(_("Impressora não encontrada: {}").format(name))


def printer_default(name):
    printer_check(name)
    run("lpoptions", "-d", name, check=True)       # padrão do usuário, sem senha


def printer_test(name):
    printer_check(name)
    page = "/usr/share/cups/data/testprint"
    run("lp", "-d", name, "-t", "Página de teste", page, check=True)


def printer_remove(name):
    printer_check(name)
    as_root("lpadmin", "-x", name)


# ---------------------------------------------------------------------------
# Apps
# ---------------------------------------------------------------------------
# Nunca desinstalar por aqui: o sistema e esta própria interface dependem deles
PROTECTED = {"hyprland", "quickshell", "quickshell-git", "linux", "linux-cachyos", "linux-firmware", "systemd",
             "glibc", "pacman", "sudo", "polkit", "hyprpolkitagent", "networkmanager", "pipewire", "wireplumber",
             "mesa", "kitty", "python", "qt6-base", "qt6-declarative", "bash", "coreutils", "filesystem",
             "base", "cachyos-settings", "grub", "limine", "xdg-desktop-portal-hyprland", "hyprpaper", "awww", "matugen", "hypridle"}
PKG_RE = re.compile(r"^[a-z0-9@._+-]+$")


USER_APPS = os.path.expanduser("~/.local/share/applications")
SYSTEM_APP_DIRS = ("/usr/share/applications", "/usr/local/share/applications",
                   "/var/lib/flatpak/exports/share/applications", os.path.expanduser("~/.local/share/flatpak/exports/share/applications"))
HIDE_MARK = "X-Orbe-Hidden"     # escondido da busca pelo app de Configurações


def desktop_info(path):
    info, sect = {}, ""
    for line in open(path, errors="replace"):
        line = line.strip()
        if line.startswith("["):
            sect = line
        elif sect == "[Desktop Entry]" and "=" in line:
            k, _, v = line.partition("=")
            info.setdefault(k, v)
    return info


def system_desktop(fid):
    return next((os.path.join(d, fid) for d in SYSTEM_APP_DIRS if os.path.isfile(os.path.join(d, fid))), "")


def app_hide(fid):
    """Esconde da busca: uma cópia do .desktop do sistema com NoDisplay (os
    nossos apps e web apps ganham a marca no próprio arquivo)."""
    if "/" in fid or not fid.endswith(".desktop"):
        fail(_("App inválido"))
    user = os.path.join(USER_APPS, fid)
    src = user if os.path.isfile(user) else system_desktop(fid)
    if not src:
        fail(_("App não encontrado"))
    mode = "inplace" if src == user else "copy"
    lines = [l for l in open(src, errors="replace").read().splitlines()
             if not l.startswith(("NoDisplay=", HIDE_MARK + "="))]
    i = next((k for k, l in enumerate(lines) if l.strip() == "[Desktop Entry]"), 0)
    lines[i + 1:i + 1] = ["NoDisplay=true", f"{HIDE_MARK}={mode}"]
    os.makedirs(USER_APPS, exist_ok=True)
    with open(user, "w") as f:
        f.write("\n".join(lines) + "\n")


def app_show(fid):
    user = os.path.join(USER_APPS, fid)
    if "/" in fid or not os.path.isfile(user):
        return
    mode = desktop_info(user).get(HIDE_MARK, "")
    if mode == "copy":
        os.remove(user)
    elif mode == "inplace":
        lines = [l for l in open(user).read().splitlines() if not l.startswith(("NoDisplay=", HIDE_MARK + "="))]
        with open(user, "w") as f:
            f.write("\n".join(lines) + "\n")


def apps():
    """Apps do lançador, com o pacote dono (pacman) ou atalho do usuário.
    Os escondidos pelo Orbe vêm com "hidden": true (para mostrar de novo)."""
    entries = {}
    for d in (SYSTEM_APP_DIRS[0], SYSTEM_APP_DIRS[1], USER_APPS) + SYSTEM_APP_DIRS[2:]:
        for f in glob.glob(os.path.join(d, "*.desktop")):
            entries[os.path.basename(f)] = f        # o do usuário sobrepõe o do sistema
    apps_, sys_files = [], []
    for fid, path in entries.items():
        try:
            info = desktop_info(path)
        except OSError:
            continue
        mark = info.get(HIDE_MARK, "")
        hidden = bool(mark)
        if mark == "copy":
            path = system_desktop(fid) or path       # o pacote é o do original
        if not hidden and (info.get("NoDisplay") == "true" or info.get("Hidden") == "true"):
            continue
        if info.get("Type", "Application") != "Application":
            continue
        a = {"id": fid, "file": path, "name": info.get("Name", fid), "icon": info.get("Icon", ""),
             "comment": info.get("Comment", info.get("GenericName", "")), "kind": "system", "package": "",
             "hidden": hidden}
        if path.startswith(os.path.expanduser("~")):
            a["kind"] = "webapp" if "launch-webapp" in info.get("Exec", "") else "user"
        elif "flatpak" in path:
            a["kind"] = "flatpak"
            a["package"] = fid[:-len(".desktop")]
        else:
            sys_files.append(path)
        apps_.append(a)
    # Pacote dono de cada .desktop do sistema (uma chamada só)
    owner = {}
    for line in run("pacman", "-Qo", *sys_files).stdout.splitlines():
        m = re.match(r"(\S+) is owned by (\S+) (\S+)", line)
        if m:
            owner[m[1]] = (m[2], m[3])
    pkgs = sorted({o[0] for o in owner.values()})
    sizes = {}
    if pkgs:
        cur = None
        for line in run("pacman", "-Qi", *pkgs).stdout.splitlines():
            if line.startswith("Name"):
                cur = line.split(":", 1)[1].strip()
            elif line.startswith("Installed Size") and cur:
                sizes[cur] = line.split(":", 1)[1].strip()
    for a in apps_:
        if a["file"] in owner:
            a["package"], a["version"] = owner[a["file"]]
            a["size"] = sizes.get(a["package"], "")
            a["protected"] = a["package"] in PROTECTED
    apps_.sort(key=lambda a: a["name"].lower())
    return apps_


def app_preview(pkg):
    """O que sai junto (dependências que ninguém mais usa) e o espaço liberado."""
    if not PKG_RE.match(pkg):
        fail(_("Pacote inválido"))
    if pkg in PROTECTED:
        fail(_("{} é parte do sistema e não pode ser desinstalado por aqui").format(pkg))
    r = run("pacman", "-Rsp", "--print-format", "%n", pkg)
    if r.returncode != 0:
        msg = (r.stderr or r.stdout).strip()
        m = re.search(r"removing (\S+) breaks dependency '([^']+)' required by (\S+)", msg)
        fail(_("Não dá para remover: {} precisa de {}").format(m[3], m[1]) if m else (msg.splitlines()[-1] if msg else "Falhou"))
    targets = r.stdout.split()
    total = 0
    for line in run("pacman", "-Qi", *targets).stdout.splitlines():
        if line.startswith("Installed Size"):
            num, unit = line.split(":", 1)[1].split()
            total += float(num) * {"B": 1, "KiB": 1024, "MiB": 1024 ** 2, "GiB": 1024 ** 3}.get(unit, 1)
    blocked = [t for t in targets if t in PROTECTED]
    if blocked:
        fail(_("Isso removeria parte do sistema ({})").format(', '.join(blocked)))
    return {"package": pkg, "removes": targets, "frees": human(total)}


def app_remove(pkg):
    prev = app_preview(pkg)                          # mesmas verificações
    as_root("pacman", "-Rns", "--noconfirm", pkg)
    return prev


def shortcut_remove(path):
    real = os.path.realpath(path)
    base = os.path.realpath(os.path.expanduser("~/.local/share/applications")) + "/"
    if not real.startswith(base) or not real.endswith(".desktop"):
        fail(_("Só atalhos do usuário podem ser removidos assim"))
    os.unlink(real)
    run("update-desktop-database", base)


# ---------------------------------------------------------------------------
# Armazenamento
# ---------------------------------------------------------------------------
def du(path):
    r = run("du", "-sb", path)
    try:
        return int(r.stdout.split()[0])
    except (IndexError, ValueError):
        return 0


def about():
    """Página Sobre: o computador e as versões do sistema."""
    def read(path):
        try:
            return open(path).read().strip()
        except OSError:
            return ""
    vendor = read("/sys/class/dmi/id/sys_vendor").title()
    model = read("/sys/class/dmi/id/product_version") or read("/sys/class/dmi/id/product_name")
    cpu = ""
    for line in read("/proc/cpuinfo").splitlines():
        if line.startswith("model name"):
            cpu = re.sub(r"\s+", " ", line.split(":", 1)[1]).replace("(R)", "").replace("(TM)", "").strip()
            cpu = re.sub(r"^\d+th Gen ", "", cpu)
            break
    gpu = ""
    for line in run("lspci").stdout.splitlines():
        if re.search(r"VGA|3D|Display", line):
            g = line.split(": ", 1)[1]
            m = re.search(r"\[([^\]]+)\]", g)
            gpu = (g.split(" Corporation")[0] + " " + m.group(1)) if m else g
            break
    mem = 0
    for line in read("/proc/meminfo").splitlines():
        if line.startswith("MemTotal:"):
            mem = int(line.split()[1]) * 1024
    st = os.statvfs("/")
    osr = dict(l.split("=", 1) for l in read("/etc/os-release").splitlines() if "=" in l)
    try:
        hypr = json.loads(hyprctl("version", "-j")).get("version", "")
    except ValueError:
        hypr = ""
    qs = run("qs", "--version").stdout.split()
    up = int(float(read("/proc/uptime").split()[0] or 0))
    return {
        "device": (vendor + " " + model).strip(),
        "host": os.uname().nodename,
        "cpu": cpu,
        "gpu": gpu,
        "memory": mem,
        "disk": st.f_blocks * st.f_frsize,
        "base": osr.get("PRETTY_NAME", "Linux").strip('"'),
        "kernel": os.uname().release,
        "hyprland": hypr,
        "quickshell": qs[1] if len(qs) > 1 else "",
        "uptime": up,
    }


def storage():
    disks = []
    for line in run("df", "-B1", "--output=target,size,used,avail", "-x", "tmpfs", "-x", "devtmpfs",
                    "-x", "efivarfs", "-x", "overlay", "-x", "fuse.rclone", "-x", "fuse.gocryptfs").stdout.splitlines()[1:]:
        # Pelo fim: o ponto de montagem pode ter espaço ("Google Drive")
        t, size, used, avail = line.rsplit(None, 3)
        if t.startswith(("/run", "/sys", "/proc", "/dev")) or t in {d["mount"] for d in disks}:
            continue
        disks.append({"mount": t, "size": int(size), "used": int(used), "avail": int(avail),
                      "sizeH": human(int(size)), "usedH": human(int(used)), "availH": human(int(avail))})
    home = os.path.expanduser("~")
    dirs = []
    for name in ("Downloads", "Documents", "Pictures", "Videos", "Music", "Desktop", "Projects",
                 ".cache", ".local/share", ".config"):
        p = os.path.join(home, name)
        if os.path.isdir(p) and not os.path.islink(p):
            n = du(p)
            dirs.append({"name": name, "path": p, "bytes": n, "human": human(n)})
    dirs.sort(key=lambda d: -d["bytes"])
    orphans = run("pacman", "-Qtdq").stdout.split()
    journal = re.search(r"take up ([\d.]+[KMGT]?)", run("journalctl", "--disk-usage").stdout)
    trash = os.path.join(home, ".local/share/Trash")
    thumbs = os.path.join(home, ".cache/thumbnails")
    return {
        "disks": disks, "dirs": dirs,
        "cleanups": [
            {"id": "pkgcache", "label": _("Cache de pacotes"), "detail": _("Mantém só a versão atual de cada pacote"),
             "size": human(du("/var/cache/pacman/pkg")), "root": True},
            {"id": "orphans", "label": _("Pacotes órfãos"), "detail": _("{} dependências que nada mais usa").format(len(orphans)),
             "size": "", "root": True, "empty": not orphans},
            {"id": "journal", "label": _("Registros do sistema"), "detail": _("Deixa só os últimos 100 MB"),
             "size": (journal[1] + "B") if journal else "", "root": True},
            {"id": "thumbnails", "label": _("Miniaturas"), "detail": _("Recriadas quando precisar"),
             "size": human(du(thumbs)) if os.path.isdir(thumbs) else "0 B", "root": False},
            {"id": "trash", "label": _("Lixeira"), "detail": _("Apaga de vez os arquivos da lixeira"),
             "size": human(du(trash)) if os.path.isdir(trash) else "0 B", "root": False},
        ],
    }


def clean(target):
    home = os.path.expanduser("~")
    if target == "pkgcache":
        as_root("sh", "-c", "paccache -rk1 && paccache -ruk0")
    elif target == "orphans":
        orphans = run("pacman", "-Qtdq").stdout.split()
        orphans = [o for o in orphans if PKG_RE.match(o) and o not in PROTECTED]
        if orphans:
            as_root("pacman", "-Rns", "--noconfirm", *orphans)
    elif target == "journal":
        as_root("journalctl", "--vacuum-size=100M")
    elif target == "thumbnails":
        shutil.rmtree(os.path.join(home, ".cache/thumbnails"), ignore_errors=True)
    elif target == "trash":
        for sub in ("files", "info", "expunged"):
            p = os.path.join(home, ".local/share/Trash", sub)
            if os.path.isdir(p):
                shutil.rmtree(p, ignore_errors=True)
                os.makedirs(p, exist_ok=True)
    else:
        fail(_("Alvo desconhecido: {}").format(target))


# ---------------------------------------------------------------------------
# Fontes
# ---------------------------------------------------------------------------
KITTY = os.path.expanduser("~/.config/kitty/kitty.conf")
ROFI = os.path.expanduser("~/.config/rofi/config.rasi")
FONT_RE = re.compile(r"^[\w .'+-]{1,64}$", re.UNICODE)


def families(*pattern):
    fams = set()
    for line in run("fc-list", *(pattern or (":",)), "family").stdout.splitlines():
        f = line.split(",")[0].strip()
        if f and not f.startswith("."):
            fams.add(f)
    return fams


def fonts():
    def gs(key):
        v = run("gsettings", "get", "org.gnome.desktop.interface", key).stdout.strip().strip("'")
        m = re.match(r"(.+?)\s+(\d+(?:\.\d+)?)$", v)
        return (m[1], float(m[2])) if m else (v, 11)
    ui, ui_size = gs("font-name")
    mono, mono_size = gs("monospace-font-name")
    kitty_font, kitty_size = "", 11
    try:
        for line in open(KITTY):
            if line.startswith("font_family "):
                kitty_font = line.split(None, 1)[1].strip()
            elif line.startswith("font_size "):
                kitty_size = float(line.split()[1])
    except OSError:
        pass
    all_ = families()
    monos = families(":spacing=100") | {f for f in all_ if re.search(r"\bMono\b", f)}
    # Nerd Fonts têm três variantes (Mono/Propo/normal): some com as duplicadas
    clean = lambda fs: sorted({f for f in fs if not re.search(r"Nerd Font (Mono|Propo)$", f)} , key=str.lower)
    return {"all": clean(all_), "mono": clean(monos),
            "ui": ui.removesuffix(" Bold"), "uiSize": ui_size,
            "mono_current": kitty_font or mono, "monoSize": kitty_size if kitty_font else mono_size}


def font_set(kind, family, size):
    if not FONT_RE.match(family) or family not in families():
        fail(_("Fonte não instalada: {}").format(family))
    size = float(size)
    if not 6 <= size <= 32:
        fail("Tamanho fora do intervalo (6 a 32)")
    sz = f"{size:g}"
    if kind == "ui":
        run("gsettings", "set", "org.gnome.desktop.interface", "font-name", f"{family} {sz}")
        for gtk in ("gtk-3.0", "gtk-4.0"):
            p = os.path.expanduser(f"~/.config/{gtk}/settings.ini")
            if os.path.isfile(p):
                t = open(p).read()
                t = re.sub(r"(?m)^gtk-font-name=.*$", f"gtk-font-name={family} {sz}", t) if "gtk-font-name=" in t \
                    else t.rstrip("\n") + f"\ngtk-font-name={family} {sz}\n"
                open(p, "w").write(t)
        if os.path.isfile(ROFI):
            t = open(ROFI).read()
            t = re.sub(r'(?m)^(\s*font:\s*)"[^"]*";', lambda m: f'{m[1]}"{family} {int(size) + 1}";', t)
            open(ROFI, "w").write(t)
    elif kind == "mono":
        run("gsettings", "set", "org.gnome.desktop.interface", "monospace-font-name", f"{family} {sz}")
        lines = open(KITTY).read().split("\n") if os.path.isfile(KITTY) else []
        lines = [l for l in lines if not l.startswith(("font_family ", "font_size "))]
        while lines and lines[-1] == "":
            lines.pop()
        lines += ["", "# Fonte do terminal (Configurações › Fontes)", f"font_family {family}", f"font_size {sz}", ""]
        # Tira um comentário repetido de uma troca anterior
        text = "\n".join(lines)
        text = re.sub(r"(# Fonte do terminal \(Configurações › Fontes\)\n)(?:\n?# Fonte do terminal \(Configurações › Fontes\)\n)+", r"\1", text)
        open(KITTY, "w").write(text)
        # O kitty relê a configuração com SIGUSR1 (terminais abertos já mudam)
        run("pkill", "-USR1", "-x", "kitty")
    else:
        fail(_("Use ui ou mono"))


def font_install(name):
    """Baixa os .ttf de uma família do repositório oficial do Google Fonts."""
    name = name.strip()
    if not FONT_RE.match(name):
        fail(_("Nome de fonte inválido"))
    slug = re.sub(r"[^a-z0-9]", "", name.lower())
    import urllib.request
    files = None
    for lic in ("ofl", "apache", "ufl"):
        try:
            req = urllib.request.Request(f"https://api.github.com/repos/google/fonts/contents/{lic}/{slug}",
                                         headers={"User-Agent": "hyprsettings"})
            with urllib.request.urlopen(req, timeout=15) as r:
                files = json.load(r)
            break
        except Exception:
            continue
    if not files:
        fail(_("“{}” não foi encontrada no Google Fonts").format(name))
    ttfs = [f for f in files if f["name"].endswith(".ttf")]
    # Com fonte variável disponível, baixa só ela (tem todos os pesos)
    variable = [f for f in ttfs if "[" in f["name"]]
    ttfs = variable or ttfs
    family_dir = os.path.expanduser(f"~/.local/share/fonts/{name.title().replace(' ', '')}")
    os.makedirs(family_dir, exist_ok=True)
    for f in ttfs:
        with urllib.request.urlopen(f["download_url"], timeout=60) as r:
            data = r.read()
        with open(os.path.join(family_dir, f["name"]), "wb") as out_f:
            out_f.write(data)
    for f in files:
        if f["name"] in ("OFL.txt", "LICENSE.txt"):
            with urllib.request.urlopen(f["download_url"], timeout=30) as r:
                open(os.path.join(family_dir, f["name"]), "wb").write(r.read())
    run("fc-cache", "-f", family_dir)
    installed = sorted({fam.split(",")[0] for fam in run("fc-scan", "--format", "%{family}\n", family_dir).stdout.splitlines() if fam})
    return {"family": installed[0] if installed else name, "files": len(ttfs)}


if __name__ == "__main__":
    cmd, a = (sys.argv[1] if len(sys.argv) > 1 else ""), sys.argv[2:]
    if cmd == "schema":
        out(schema())
    elif cmd == "set-many" and len(a) == 1:
        out(set_many(json.loads(a[0])))
    elif cmd == "set" and len(a) == 2:
        out({"value": set_option(a[0], a[1])})
    elif cmd == "reset" and len(a) == 1:
        reset_option(a[0]); out({"ok": True})
    elif cmd == "monitors":
        out(monitors())
    elif cmd == "monitor-set" and len(a) == 2:
        out(monitor_set(a[0], a[1]))
    elif cmd == "monitor-auto":
        monitor_auto(); out({"ok": True})
    elif cmd == "cursors":
        out(cursors())
    elif cmd == "cursor-set" and len(a) == 2:
        cursor_set(a[0], a[1]); out({"ok": True})
    elif cmd == "icons":
        out(icons())
    elif cmd == "icon-set" and len(a) == 1:
        icon_set(a[0]); out({"ok": True})
    elif cmd == "layouts":
        out(layouts())
    elif cmd == "variants" and len(a) == 1:
        out(variants(a[0]))
    elif cmd == "binds":
        out(binds())
    elif cmd == "bind-set" and len(a) == 3:
        out(bind_set(*a))
    elif cmd == "locale-info":
        out(locale_info())
    elif cmd == "locale-set" and len(a) == 2:
        out(locale_set(*a))
    elif cmd == "time-info":
        out(time_info())
    elif cmd == "timezones":
        out(timezones())
    elif cmd == "time-tz" and len(a) == 1:
        time_tz(a[0]); out({"ok": True})
    elif cmd == "time-ntp" and len(a) == 1 and a[0] in ("on", "off"):
        time_ntp(a[0]); out({"ok": True})
    elif cmd == "time-set" and len(a) == 1:
        time_set(a[0]); out({"ok": True})
    elif cmd == "net-info":
        out(net_info())
    elif cmd == "printers":
        out(printers())
    elif cmd in ("printer-default", "printer-test", "printer-remove") and len(a) == 1:
        {"printer-default": printer_default, "printer-test": printer_test, "printer-remove": printer_remove}[cmd](a[0])
        out({"ok": True})
    elif cmd == "apps":
        out(apps())
    elif cmd in ("app-hide", "app-show") and a:
        for fid in a:
            (app_hide if cmd == "app-hide" else app_show)(fid)
        out({"ok": True})
    elif cmd == "app-preview" and len(a) == 1:
        out(app_preview(a[0]))
    elif cmd == "app-remove" and len(a) == 1:
        out(app_remove(a[0]))
    elif cmd == "shortcut-remove" and len(a) == 1:
        shortcut_remove(a[0]); out({"ok": True})
    elif cmd == "about":
        out(about())
    elif cmd == "storage":
        out(storage())
    elif cmd == "clean" and len(a) == 1:
        clean(a[0]); out({"ok": True})
    elif cmd == "fonts":
        out(fonts())
    elif cmd == "font-set" and len(a) == 3:
        font_set(*a); out({"ok": True})
    elif cmd == "font-install" and len(a) == 1:
        out(font_install(a[0]))
    else:
        sys.exit(__doc__)
