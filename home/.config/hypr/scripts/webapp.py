#!/usr/bin/env python3
"""Cria e gerencia web apps no formato do Omarchy (omarchy-webapp-install):
sites abertos numa janela própria do navegador, com ícone e atalho no sistema.

Uso:
  webapp.py search NOME                 procura o site de um app na internet (JSON)
  webapp.py icon URL SAIDA.png          baixa o ícone: URL de imagem direta, ou o
                                        melhor ícone do site
  webapp.py create NOME URL [ICONE]     cria o web app. ICONE: arquivo .png, URL de
                                        imagem ou nome de ícone do sistema; sem
                                        ICONE, baixa do site
  webapp.py list                        lista os web apps em JSON
  webapp.py delete NOME                 apaga o web app (atalho e ícone)

Formato (igual ao do Omarchy):
  ~/.local/share/applications/<Nome>.desktop   Exec=launch-webapp "<URL>"
  ~/.local/share/icons/hicolor/256x256/apps/<nome>.png   Icon=<nome>
O launch-webapp abre no navegador padrão (se for Chromium), então trocar o
navegador padrão troca o de todos os web apps.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from html.parser import HTMLParser

from i18n import PT, _  # noqa: E402  (mensagens no idioma do sistema)

APPS = os.path.expanduser("~/.local/share/applications")
HICOLOR = os.path.expanduser("~/.local/share/icons/hicolor")
ICONS = os.path.join(HICOLOR, "256x256/apps")
LAUNCHER = os.path.join(os.path.dirname(os.path.realpath(__file__)), "launch-webapp")
UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140 Safari/537.36"
TIMEOUT = 12


def normalize(url):
    url = url.strip()
    if not re.match(r"^[a-z]+://", url, re.I):
        url = "https://" + url
    return url


def fetch(url, limit=4_000_000, timeout=TIMEOUT):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read(limit), r.geturl(), r.headers.get_content_type()


class IconFinder(HTMLParser):
    """Junta os candidatos a ícone do <head>: apple-touch-icon, icon e manifest."""

    def __init__(self):
        super().__init__()
        self.icons, self.manifest = [], None

    def handle_starttag(self, tag, attrs):
        if tag != "link":
            return
        a = dict(attrs)
        rel, href = (a.get("rel") or "").lower(), a.get("href")
        if not href:
            return
        if "manifest" in rel:
            self.manifest = href
        elif "icon" in rel:
            size = 0
            m = re.search(r"(\d+)x\d+", a.get("sizes") or "")
            if m:
                size = int(m.group(1))
            elif "apple-touch-icon" in rel:
                size = 180  # tamanho padrão do apple-touch-icon
            if href.lower().endswith(".svg") or (a.get("type") or "").endswith("svg+xml"):
                size = max(size, 512)  # vetorial: escala sem perder qualidade
            self.icons.append((size, href))


def candidates(url):
    """Lista de URLs de ícone, da melhor para a pior."""
    found = []
    try:
        html, final, _ = fetch(url, 1_500_000)
        p = IconFinder()
        p.feed(html.decode("utf-8", "replace"))
        found += [(s, urllib.parse.urljoin(final, h)) for s, h in p.icons]
        if p.manifest:
            murl = urllib.parse.urljoin(final, p.manifest)
            try:
                man = json.loads(fetch(murl, 500_000)[0])
                for ic in man.get("icons", []):
                    m = re.search(r"(\d+)x\d+", ic.get("sizes") or "")
                    found.append((int(m.group(1)) if m else 0, urllib.parse.urljoin(murl, ic["src"])))
            except Exception:
                pass
        url = final
    except Exception:
        pass
    found.sort(key=lambda x: -x[0])
    host = urllib.parse.urlparse(url).netloc
    return [u for _, u in found] + [
        f"https://www.google.com/s2/favicons?domain={host}&sz=256",
        urllib.parse.urljoin(url, "/favicon.ico"),
    ]


EXT = {"image/x-icon": ".ico", "image/vnd.microsoft.icon": ".ico", "image/svg+xml": ".svg",
       "image/png": ".png", "image/jpeg": ".jpg", "image/webp": ".webp", "image/gif": ".gif"}


def to_png(data, out, ctype="", url=""):
    """Converte qualquer formato (ico, svg, webp...) para PNG 256x256."""
    # O ImageMagick não reconhece ICO só pelo conteúdo: precisa da extensão
    ext = EXT.get(ctype) or os.path.splitext(urllib.parse.urlparse(url).path)[1] or ".png"
    with tempfile.NamedTemporaryFile(delete=False, suffix=ext) as f:
        f.write(data)
        src = f.name
    try:
        # ICO/GIF têm várias camadas: usa a maior
        layer = 0
        r = subprocess.run(["magick", "identify", "-format", "%w\n", src], capture_output=True, text=True)
        widths = [int(w) for w in r.stdout.split() if w.isdigit()]
        if widths:
            layer = widths.index(max(widths))
        # -trim tira borda transparente sobrando
        r = subprocess.run(["magick", "-background", "none", f"{src}[{layer}]", "-trim", "+repage",
                            "-resize", "256x256", "-gravity", "center", "-extent", "256x256", out],
                           capture_output=True, timeout=30)
        if r.returncode != 0 or os.path.getsize(out) == 0:
            return False
        backdrop_if_dark(out)
        return True
    finally:
        os.unlink(src)


def backdrop_if_dark(path):
    """Ícone quase todo escuro some no fundo preto da barra: coloca-o sobre um
    quadrado branco arredondado (como os ícones adaptáveis do Android)."""
    def num(*args):
        r = subprocess.run(["magick", path, *args], capture_output=True, text=True)
        try:
            return float(r.stdout.strip())
        except ValueError:
            return None
    alpha = num("-format", "%[fx:mean.a]", "info:")
    # média do brilho só dos pixels visíveis = média(brilho × alfa) / média(alfa)
    lit = num("-background", "black", "-alpha", "remove", "-colorspace", "gray", "-format", "%[fx:mean]", "info:")
    if not alpha or lit is None or lit / alpha > 0.28:
        return
    subprocess.run(["magick", "-size", "256x256", "xc:none", "-fill", "white",
                    "-draw", "roundrectangle 0,0,255,255,60,60",
                    "(", path, "-resize", "176x176", ")", "-gravity", "center", "-composite", path],
                   capture_output=True, timeout=30)


def icon(url, out):
    url = normalize(url)
    # URL direta de uma imagem (como no Omarchy: "Icon URL")
    try:
        data, _, ctype = fetch(url)
        if ctype.startswith("image/") and to_png(data, out, ctype, url):
            return True
    except Exception:
        pass
    for cand in candidates(url):
        try:
            data, _, ctype = fetch(cand)
            if len(data) < 100 or ctype.startswith("text/html"):
                continue
            if to_png(data, out, ctype, cand):
                return True
        except Exception:
            continue
    return False


GENERIC = {"www", "web", "app", "m", "com", "br", "org", "net", "io", "co", "gov", "edu", "info", "me", "tv"}


def site_exists(url):
    """O servidor respondeu alguma coisa (até um erro HTTP, como o 400 que o
    WhatsApp dá para acessos automáticos)? Só falha de DNS/conexão é "não existe"."""
    try:
        fetch(url, 2048, timeout=6)
        return True
    except urllib.error.HTTPError:
        return True
    except Exception:
        return False


APP_WORDS = ("software", "aplicativo", "app", "serviço", "plataforma", "site", "rede social",
             "streaming", "editor", "ferramenta", "mensagens", "navegador", "service", "website",
             "social network", "online", "e-mail", "email", "jogo", "videogame")


def search(query, limit=6):
    """Acha o site de um app pelo nome: o site oficial registrado no Wikidata
    (confiável para empresas/serviços) mais os domínios óbvios que existirem
    (nome.com, nome.app...). Ordena pelo que mais parece o app procurado."""
    results, seen = [], set()
    key = re.sub(r"[^a-z0-9]", "", query.lower())

    def add(name, desc, url):
        host = urllib.parse.urlparse(url).netloc.lower().removeprefix("www.")
        if host and host not in seen:
            seen.add(host)
            results.append({"name": name, "description": desc, "url": url, "host": host})

    # Parece um endereço? Se o site responde, ele é o primeiro resultado; senão
    # (ex.: "web.whatsapp", sem o .com) o texto vira busca por nome
    if re.fullmatch(r"(https?://)?[^\s/]+\.[^\s/]+(/\S*)?", query.strip(), re.I):
        url = normalize(query)
        host = urllib.parse.urlparse(url).netloc.lower().split(":")[0]
        # Partes que dizem o nome: sem www/web/app e sem .com/.com.br, na ordem
        # inversa ("music.youtube.com" → "youtube music")
        words = [w for w in host.split(".") if w not in GENERIC][::-1]
        name = " ".join(words) or host
        if site_exists(url):
            add(name.title(), "endereço digitado", url)
        query = name
        key = re.sub(r"[^a-z0-9]", "", words[0]) if words else ""

    def wikidata(params):
        """API do Wikidata com uma nova tentativa (às vezes ela demora ou limita)."""
        for attempt in (1, 2):
            try:
                return json.loads(fetch("https://www.wikidata.org/w/api.php?format=json&" + params,
                                        timeout=8)[0])
            except Exception:
                if attempt == 2:
                    raise

    q = urllib.parse.quote(query)
    try:
        s = wikidata(f"action=wbsearchentities&language=pt&uselang=pt&type=item&limit=12&search={q}")
        hits = s.get("search", [])
        if hits:
            ids = "|".join(h["id"] for h in hits)
            ents = wikidata(f"action=wbgetentities&props=claims&ids={ids}").get("entities", {})
            for h in hits:
                for claim in ents.get(h["id"], {}).get("claims", {}).get("P856", [])[:1]:  # site oficial
                    url = claim.get("mainsnak", {}).get("datavalue", {}).get("value")
                    if url:
                        add(h.get("label") or query, h.get("description", ""), url)
    except Exception:
        pass

    # Domínios óbvios a partir do nome, testados em paralelo. Threads "daemon"
    # com prazo total: um domínio que trava (ex.: DNS lento) é abandonado
    if key:
        import threading
        import time
        guesses = [f"{key}.{tld}" for tld in ("com", "app", "io", "com.br")]
        ok = {}

        def probe(host):
            try:
                ok[host] = fetch(f"https://{host}", 2048, timeout=4)[2].startswith("text/html")
            except Exception:
                ok[host] = False
        threads = [threading.Thread(target=probe, args=(h,), daemon=True) for h in guesses]
        for t in threads:
            t.start()
        deadline = time.monotonic() + 5
        for t in threads:
            t.join(max(0, deadline - time.monotonic()))
        for host in guesses:
            if ok.get(host):
                add(query.strip().title(), "", f"https://{host}")

    def score(r):
        u = urllib.parse.urlparse(r["url"])
        label = r["host"].split(".")[0]
        sc = 10 if r["description"] == "endereço digitado" else 0
        if key and key in r["host"].replace(".", "").replace("-", ""):
            sc += 3
        if label == key:
            sc += 2
        if any(w in r["description"].lower() for w in APP_WORDS):
            sc += 1
        if u.path.strip("/"):
            sc -= 2                                   # página interna, não o site
        if re.search(r"\.(pdf|docx?|zip)$", u.path, re.I):
            sc -= 5
        return sc
    results.sort(key=score, reverse=True)             # estável: empate mantém a ordem do Wikidata
    for r in results:                                 # traduz só na saída (a ordenação usa a chave)
        if r["description"] == "endereço digitado":
            r["description"] = _(r["description"])
    return results[:limit]


def slug(name):
    """Nome do ícone no tema (como o safe_icon_name do Omarchy)."""
    s = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    return s or "app"


def app_id(url):
    """WM class que o Chromium dá à janela de --app=URL (agrupa a janela no atalho)."""
    u = urllib.parse.urlparse(url)
    path = u.path or "/"
    return f"chrome-{u.netloc}_{path.replace('/', '_')}-Default"


def fail(msg):
    print(msg, file=sys.stderr)
    sys.exit(1)


def require_plain_name(name):
    """O nome vira nome de arquivo: "/" criaria pastas e "../" sairia da pasta de
    apps. Recusa em vez de renomear (quase sempre é um endereço no campo do nome)."""
    if not name:
        fail(_("O nome não pode ficar vazio"))
    if "/" in name:
        fail(_("O nome não pode ter '/': {}").format(name))
    if re.search(r"[\x00-\x1f\x7f]", name):
        fail(_("O nome não pode ter quebras de linha ou caracteres de controle"))
    if name.startswith("."):
        fail(_("O nome não pode começar com '.': {}").format(name))


def valid_url(url):
    """Só http/https com domínio válido e sem espaços (Chromium executaria
    javascript:, file: e data: passados em --app)."""
    url = url.strip()
    if re.search(r"\s", url):
        fail(_("O endereço não pode ter espaços"))
    m = re.match(r"^([a-z][a-z0-9+.-]*):(?!\d)", url, re.I)
    if m and m.group(1).lower() not in ("http", "https"):
        fail(_("O endereço precisa ser http ou https: {}").format(url))
    url = normalize(url)
    u = urllib.parse.urlparse(url)
    try:
        u.port  # porta não numérica levanta ValueError
        ok = bool(u.hostname) and re.fullmatch(r"[a-z0-9.-]+", u.hostname) is not None
    except ValueError:
        ok = False
    if u.scheme.lower() not in ("http", "https") or not ok:
        fail(_("Endereço inválido: {}").format(url))
    return url


def desktop_string(value):
    """Valor de texto no .desktop (especificação freedesktop): uma quebra de
    linha começaria uma chave nova e permitiria injetar outro Exec=."""
    value = (value.replace("\\", "\\\\").replace("\t", "\\t")
                  .replace("\r", "\\r").replace("\n", "\\n"))
    return "\\s" + value[1:] if value.startswith(" ") else value


def exec_arg(arg):
    r"""Um argumento do Exec=, entre aspas: " ` $ \ ganham barra e % vira %%."""
    return '"' + re.sub(r'(["`$\\])', r"\\\1", arg).replace("%", "%%") + '"'


def read_desktop(path):
    d = {}
    try:
        with open(path) as f:
            for line in f:
                k, _, v = line.rstrip("\n").partition("=")
                if k and k not in d:
                    d[k] = (v.replace("\\s", " ").replace("\\n", "\n").replace("\\t", "\t")
                             .replace("\\r", "\r").replace("\\\\", "\\"))
    except OSError:
        pass
    return d


def refresh_caches():
    """Avisa o sistema que atalhos/ícones mudaram (se as ferramentas existirem)."""
    for cmd in (["update-desktop-database", APPS], ["gtk-update-icon-cache", "-f", "-t", HICOLOR]):
        if shutil.which(cmd[0]):
            subprocess.run(cmd, capture_output=True)


def install_icon(ref, name, url):
    """Instala o ícone no tema e devolve o valor de Icon=. ref: arquivo, URL de
    imagem, nome de ícone do sistema, ou vazio (baixa do site)."""
    os.makedirs(ICONS, exist_ok=True)
    dest = os.path.join(ICONS, slug(name) + ".png")
    if ref and os.path.isfile(ref):
        if not to_png(open(ref, "rb").read(), dest, "", ref):
            shutil.copyfile(ref, dest)
    elif ref and re.match(r"^https?://", ref, re.I):
        if not icon(ref, dest):
            fail(_("Não consegui baixar o ícone"))
    elif ref:
        return re.sub(r"\.(png|svg)$", "", os.path.basename(ref))  # ícone do sistema
    elif not icon(url, dest):
        return "applications-internet"
    return slug(name)


def create(name, url, icon_ref=""):
    name = name.strip()
    require_plain_name(name)          # antes de baixar qualquer ícone
    url = valid_url(url)
    os.makedirs(APPS, exist_ok=True)
    icon_value = install_icon(icon_ref, name, url)
    desktop = os.path.join(APPS, name + ".desktop")
    n = desktop_string(name)
    with open(desktop, "w") as f:
        f.write("[Desktop Entry]\n"
                "Version=1.0\n"
                f"Name={n}\n"
                f"Comment={desktop_string(_('Web app — {}').format(urllib.parse.urlparse(url).netloc))}\n"
                f"Exec={desktop_string(LAUNCHER + ' ' + exec_arg(url))}\n"
                "Terminal=false\n"
                "Type=Application\n"
                f"Icon={desktop_string(icon_value)}\n"
                "StartupNotify=true\n"
                f"StartupWMClass={app_id(url)}\n"
                "Categories=Network;WebBrowser;\n"
                f"X-WebApp-URL={desktop_string(url)}\n")
    os.chmod(desktop, 0o755)
    refresh_caches()
    print(name)


def entries():
    """Web apps = atalhos cujo Exec usa o launch-webapp (como o Omarchy indexa)."""
    out = []
    if not os.path.isdir(APPS):
        return out
    for fn in sorted(os.listdir(APPS), key=str.lower):
        path = os.path.join(APPS, fn)
        if not fn.endswith(".desktop") or not os.path.isfile(path):
            continue
        d = read_desktop(path)
        if "launch-webapp" not in d.get("Exec", ""):
            continue
        ic = d.get("Icon", "")
        png = os.path.join(ICONS, ic + ".png")
        out.append({"id": fn[:-len(".desktop")], "file": path, "name": d.get("Name", ""),
                    "icon": png if os.path.isfile(png) else ic, "url": d.get("X-WebApp-URL", "")})
    return out


def delete(name):
    # Apaga o arquivo encontrado na lista (nunca um caminho montado do nome)
    for d in entries():
        if d["id"] == name:
            os.unlink(d["file"])
            if d["icon"].startswith(ICONS + "/") and os.path.isfile(d["icon"]):
                os.unlink(d["icon"])
            refresh_caches()
            return
    fail(_("Web app não encontrado: {}").format(name))


if __name__ == "__main__":
    cmd, args = (sys.argv[1] if len(sys.argv) > 1 else ""), sys.argv[2:]
    if cmd == "search" and len(args) == 1:
        print(json.dumps(search(args[0]), ensure_ascii=False))
    elif cmd == "icon" and len(args) == 2:
        sys.exit(0 if icon(*args) else 1)
    elif cmd == "create" and len(args) in (2, 3):
        create(*args)
    elif cmd == "list":
        print(json.dumps(entries(), ensure_ascii=False))
    elif cmd == "delete" and len(args) == 1:
        delete(args[0])
    else:
        sys.exit(__doc__)
