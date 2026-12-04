#!/usr/bin/env python3
"""Orbe Navegador: navegador do Orbe (motor Blink, pelo Qt WebEngine).

Abas na lateral de vidro, espaços (Fast Fluent / Pessoal / Estudos), atalhos
fixos e uma nova aba com o seu dia (agenda, quem está esperando, mais visitados).

    orbe-navegador [URL]     abre (ou manda a URL para a janela já aberta)

Sessão e dados: ~/.local/share/orbe-navegador (perfil, abas, histórico)
Configuração: ~/.config/orbe/navegador.json (atalhos fixos, nomes dos espaços)
"""
import base64
import shutil
import socket
import sqlite3
import tempfile
import html
import threading
import urllib.request
import json
import os
import re
import subprocess
import sys
import time
import urllib.parse
from datetime import datetime

from PyQt6.QtCore import QObject, QUrl, pyqtSignal, pyqtSlot, pyqtProperty, QTimer, Qt
from PyQt6.QtGui import QIcon, QImage, QGuiApplication
from PyQt6.QtNetwork import QLocalServer, QLocalSocket
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuick import QQuickWindow
from PyQt6.QtWebEngineQuick import QtWebEngineQuick
from PyQt6.QtWebEngineCore import QWebEngineUrlRequestInterceptor
from PyQt6.QtWidgets import QApplication

HERE = os.path.dirname(os.path.abspath(__file__))
HOME = os.path.expanduser("~")
DATA = os.path.join(HOME, ".local/share/orbe-navegador")
SESSION = os.path.join(DATA, "sessao.json")
HISTORY = os.path.join(DATA, "historico.json")
ARCHIVE = os.path.join(DATA, "arquivo.json")      # abas arquivadas (sozinhas ou com "Limpar")
ANTHROPIC_KEY = os.path.join(HOME, ".config/orbe/anthropic.key")
BOOSTS = os.path.join(DATA, "boosts.json")          # ajustes por site (cor, fonte, CSS, JS, partes apagadas)
DOWNLOADS = os.path.join(DATA, "downloads.json")    # histórico de downloads
CAPTURES = os.path.join(DATA, "capturas")           # capturas de área da página
NOTES = os.path.join(DATA, "notas.json")
EASELS = os.path.join(DATA, "quadros.json")
CHATS = os.path.join(DATA, "chats.json")
CORREIO_DIR = os.path.join(HOME, ".local/share/orbe/correio")   # reaproveita o login do Orbe Correio
ADLIST = os.path.join(DATA, "bloqueio.txt")         # domínios bloqueados (lista embutida + EasyList)
EXT_DL = os.path.join(DATA, "extensoes-baixadas")
SYNC_LOCAL = os.path.join(DATA, "sync.json")
CHROME_DIR = os.path.join(HOME, ".config/google-chrome/Default")
# domínios de anúncio e rastreamento mais comuns (a lista completa vem da EasyList, quando você atualiza)
ADS_BUILTIN = """doubleclick.net googlesyndication.com googleadservices.com google-analytics.com googletagservices.com
adservice.google.com pagead2.googlesyndication.com adnxs.com adsrvr.org amazon-adsystem.com criteo.com criteo.net
taboola.com outbrain.com scorecardresearch.com quantserve.com moatads.com rubiconproject.com pubmatic.com openx.net
casalemedia.com smartadserver.com teads.tv yieldmo.com sharethrough.com indexww.com 3lift.com triplelift.com
media.net adform.net bidswitch.net contextweb.com lijit.com sovrn.com spotxchange.com springserve.com zemanta.com
hotjar.com mouseflow.com fullstory.com crazyegg.com clarity.ms facebook.net connect.facebook.net ads-twitter.com
static.ads-twitter.com analytics.tiktok.com ads.linkedin.com bat.bing.com adsafeprotected.com doubleverify.com
serving-sys.com flashtalking.com advertising.com adcolony.com applovin.com unityads.unity3d.com mgid.com revcontent.com
propellerads.com popads.net popcash.net exoclick.com juicyads.com trafficjunky.net adsterra.com hilltopads.net""".split()
CONFIG = os.path.join(HOME, ".config/orbe/navegador.json")
THEMES = os.path.join(HOME, ".config/quickshell/services/themes.json")
CALENDAR = os.path.join(HOME, ".cache/orbe/calendar.json")
WEATHER = os.path.join(HOME, ".cache/orbe/weather.json")
CORREIO = os.path.join(HOME, ".local/state/orbe/correio.json")      # escrito pelo Orbe Correio
CONVERSAS = os.path.join(HOME, ".local/state/orbe/conversas.json")  # escrito pelo Orbe Conversas
ICONS = os.path.join(HOME, ".cache/orbe/navegador/icones")   # ícone de cada site (host.png, 64 px)
# apps do Google que dividem domínio: o ícone certo só vem com o caminho do app
ICON_PATHS = {"calendar.google.com": "/calendar/", "docs.google.com": "/document/", "meet.google.com": "/",
              "keep.google.com": "/", "photos.google.com": "/", "sheets.google.com": "/spreadsheets/"}
SOCKET = "orbe-navegador"
APP_ICON = "orbe-navegador"

DEFAULT_PINS = [
    {"name": "Gmail", "url": "https://mail.google.com/", "color": "#5b6cff"},
    {"name": "Caderno", "url": "https://caderno-tiago.netlify.app/", "color": "#ff5a4f"},
    {"name": "Gestão", "url": "https://gestao.fastfluent.com.br/", "color": "#3b5bff"},
    {"name": "Portal", "url": "https://tasks.fastfluent.com.br/", "color": "#30d158"},
    {"name": "YouTube", "url": "https://www.youtube.com/", "color": "#ff3b3b"},
    {"name": "Agenda", "url": "https://calendar.google.com/", "color": "#ffb020"},
    {"name": "Drive", "url": "https://drive.google.com/", "color": "#34c759"},
    {"name": "Site", "url": "https://fastfluent.com.br/", "color": "#e8a830"},
]
DEFAULT_SPACES = ["Fast Fluent", "Pessoal", "Estudos"]


def jload(p, d):
    try:
        return json.load(open(p))
    except Exception:
        return d


def jsave(p, data):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    tmp = p + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, ensure_ascii=False)
    os.replace(tmp, p)


def load_theme():
    try:
        data = json.load(open(THEMES))
        tid = "noir"
        sdir = os.path.join(HOME, ".local/state/quickshell/by-shell")
        for d in sorted(os.listdir(sdir), key=lambda d: os.path.getmtime(os.path.join(sdir, d)), reverse=True):
            p = os.path.join(sdir, d, "prefs.json")
            if os.path.exists(p):
                tid = json.load(open(p)).get("theme", tid)
                break
        return data["themes"].get(tid) or data["themes"]["noir"]
    except Exception:
        return {"bg": "#000000", "fg": "#ffffff", "accent": "#ffffff", "blue": "#0a84ff", "green": "#30d158", "red": "#ff453a"}


def chrome_version():
    try:
        out = subprocess.run(["google-chrome-stable", "--version"], capture_output=True, text=True, timeout=5).stdout
        m = re.search(r"(\d+\.\d+\.\d+\.\d+)", out)
        if m:
            return m[1]
    except Exception:
        pass
    return "157.0.8103.78"


CHROME = chrome_version()
USER_AGENT = (f"Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) "
              f"Chrome/{CHROME.split('.')[0]}.0.0.0 Safari/537.36")

FIREFOX_UA = "Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0"

DOMAIN = re.compile(r"^([a-z0-9-]+\.)+[a-z]{2,}(:\d+)?(/.*)?$", re.I)


class MouseNavFilter(QObject):
    """Botões laterais do mouse (voltar/avançar): a interface decide (página ou troca de espaço)."""
    def __init__(self, backend):
        super().__init__()
        self.backend = backend

    def eventFilter(self, obj, ev):
        from PyQt6.QtCore import QEvent
        if ev.type() == QEvent.Type.MouseButtonPress and isinstance(obj, QQuickWindow):
            b = ev.button()
            if b in (Qt.MouseButton.BackButton, Qt.MouseButton.ForwardButton):
                p = ev.position()
                self.backend.mouseNav.emit(-1 if b == Qt.MouseButton.BackButton else 1, p.x(), p.y())
                return True
        return False


def _site(host):
    """Domínio "registrável" aproximado (example.com.br, example.com) para saber o que é de terceiros."""
    parts = host.split(".")
    if len(parts) >= 3 and parts[-2] in ("com", "net", "org", "gov", "edu", "co") and len(parts[-1]) == 2:
        return ".".join(parts[-3:])
    return ".".join(parts[-2:])


# nova aba no estilo Dia (papel claro): letras escuras, cartões brancos
LIGHT = """<style>
:root { color-scheme: light; }
html, body { color: #1c1c1e; }
.date { color: #5e5e63; } .clock { color: #1c1c1e; font-weight: 300; }
form input { background: rgba(255,255,255,.85); border-color: rgba(0,0,0,.10); color: #1c1c1e; box-shadow: 0 1px 2px rgba(0,0,0,.05); }
form input:focus { border-color: rgba(0,0,0,.28); background: #fff; }
form input::placeholder { color: #8a8a8f; }
.pin { color: #3a3a3c; } .pin .ic { box-shadow: inset 0 0 0 1px rgba(0,0,0,.08); }
.pin .ic.img { background: rgba(255,255,255,.85); }
.card { background: rgba(255,255,255,.72); border-color: rgba(0,0,0,.07); box-shadow: 0 1px 3px rgba(0,0,0,.04); }
.card h2 { color: #8a8a8f; } .ev span { color: #6e6e73; }
.row { color: #1c1c1e; } .row em { color: #8a8a8f; } .empty { color: #8a8a8f; }
.fv { background: rgba(0,0,0,.06); }
</style>"""


class AdBlocker(QWebEngineUrlRequestInterceptor):
    """Bloqueia pedidos de terceiros para domínios de anúncio/rastreamento (lista de domínios)."""
    def __init__(self, parent=None):
        super().__init__(parent)
        self.domains = set()
        self.allow = set()
        self.enabled = True
        self.counts = {}

    def interceptRequest(self, info):
        if not self.enabled:
            return
        host = (info.requestUrl().host() or "").lower()
        first = (info.firstPartyUrl().host() or "").lower()
        if not host or (first and _site(first) == _site(host)):
            return
        fp = first[4:] if first.startswith("www.") else first
        if fp in self.allow:
            return
        h = host
        while h:
            if h in self.domains:
                info.block(True)
                self.counts[fp] = self.counts.get(fp, 0) + 1
                return
            if "." not in h:
                return
            h = h.split(".", 1)[1]


class Backend(QObject):
    toast = pyqtSignal(str)
    openRequested = pyqtSignal(str)
    themeChanged = pyqtSignal()
    pinsChanged = pyqtSignal()
    iconsChanged = pyqtSignal()
    archiveChanged = pyqtSignal()
    rulesChanged = pyqtSignal()
    boostsChanged = pyqtSignal()
    downloadsChanged = pyqtSignal()
    capturesChanged = pyqtSignal()
    notesChanged = pyqtSignal()
    easelsChanged = pyqtSignal()
    mailPreviewReady = pyqtSignal(str)
    linkSummaryReady = pyqtSignal(str, str)
    askReady = pyqtSignal(int, str)
    renameReady = pyqtSignal(str)
    blockChanged = pyqtSignal()
    extensionsChanged = pyqtSignal()
    syncChanged = pyqtSignal()
    syncApply = pyqtSignal(str)
    lookChanged = pyqtSignal()
    chatsChanged = pyqtSignal()
    chatUpdated = pyqtSignal(str, str)
    skillsChanged = pyqtSignal()
    briefReady = pyqtSignal(str)
    mouseNav = pyqtSignal(int, float, float)
    batteryChanged = pyqtSignal()
    _extDownloaded = pyqtSignal(str, str)
    tidyReady = pyqtSignal(str)
    _iconFetched = pyqtSignal(str)

    def __init__(self):
        super().__init__()
        self._theme = load_theme()
        self.cfg = jload(CONFIG, {})
        self.cfg.setdefault("pins", DEFAULT_PINS)
        self.cfg.setdefault("spaces", DEFAULT_SPACES)
        if not os.path.exists(CONFIG):
            jsave(CONFIG, self.cfg)
        self._history = jload(HISTORY, {})
        self._archive = jload(ARCHIVE, [])
        self._boosts = jload(BOOSTS, {})
        self._downloads = jload(DOWNLOADS, [])
        self._notes = jload(NOTES, [])
        self._easels = jload(EASELS, [])
        self._chats = jload(CHATS, [])
        os.makedirs(CAPTURES, exist_ok=True)
        self._mailCache = (0, "")
        self._linkCache = {}
        # bloqueio de anúncios
        self.blocker = AdBlocker(self)
        self._loadAdList()
        # extensões e sincronização
        self._extmgr = None
        self._extDownloaded.connect(self._installDownloaded)
        self._syncBusy = False
        self._lastLocalChange = self.cfg.get("syncLocalChange", 0)
        self._histDirty = False
        self._histTimer = QTimer(self, interval=5000, timeout=self._flushHistory)
        self._histTimer.start()
        self._themeTimer = QTimer(self, interval=5000, timeout=self._checkTheme)
        self._themeTimer.start()
        self._battTimer = QTimer(self, interval=60000, timeout=self._checkBattery)
        self._battTimer.start()
        QTimer.singleShot(3000, self._checkBattery)
        # ícones dos sites: guardados em disco, baixados em segundo plano
        os.makedirs(ICONS, exist_ok=True)
        self._icons = {f[:-4]: QUrl.fromLocalFile(os.path.join(ICONS, f)).toString()
                       for f in os.listdir(ICONS) if f.endswith(".png")}
        self._iconTried = set()
        self._iconFetched.connect(self._onIconFetched)
        QTimer.singleShot(1500, self._fetchKnownIcons)

    # ------------------------------------------------------------ básico
    @pyqtProperty("QVariantMap", notify=themeChanged)
    def theme(self):
        return self._theme

    def _checkTheme(self):
        t = load_theme()
        if t != self._theme:
            self._theme = t
            self.themeChanged.emit()

    @pyqtProperty(str, constant=True)
    def userAgent(self):
        return USER_AGENT

    @pyqtProperty(str, constant=True)
    def firefoxUA(self):
        return FIREFOX_UA

    @pyqtProperty(str, constant=True)
    def chromeVersion(self):
        return CHROME

    @pyqtProperty(str, constant=True)
    def dataPath(self):
        return DATA

    @pyqtProperty(str, constant=True)
    def downloadDir(self):
        d = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True).stdout.strip()
        return d or os.path.join(HOME, "Downloads")

    # ------------------------------------------------------------ sessão
    @pyqtSlot(result=str)
    def loadSession(self):
        s = jload(SESSION, None)
        if not s or not s.get("spaces"):
            s = {"current": 0, "spaces": [{"name": n, "tabs": [], "active": 0} for n in self.cfg["spaces"]]}
        return json.dumps(s)

    @pyqtSlot(str)
    def saveSession(self, text):
        try:
            jsave(SESSION, json.loads(text))
        except Exception:
            pass

    # ------------------------------------------------------------ aparência: estilo Orbe (vidro) ou Dia (papel); abas na lateral ou no topo
    @pyqtProperty(str, notify=lookChanged)
    def look(self):
        return self.cfg.get("look", "orbe")

    @pyqtSlot(str)
    def setLook(self, v):
        self.cfg["look"] = v
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    @pyqtProperty(bool, notify=lookChanged)
    def tabsTop(self):
        return bool(self.cfg.get("tabsTop", False))

    @pyqtSlot(bool)
    def setTabsTop(self, v):
        self.cfg["tabsTop"] = v
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    @pyqtSlot(str, result=str)
    def pdfPath(self, title):
        d = os.path.join(self.downloadDir, "")
        name = re.sub(r"[^\w\- ]+", "", title or "pagina").strip()[:60] or "pagina"
        p = os.path.join(d, name + ".pdf")
        k = 2
        while os.path.exists(p):
            p = os.path.join(d, f"{name} ({k}).pdf"); k += 1
        return p

    @pyqtSlot(str, str, result=str)
    def saveText(self, name, text):
        d = self.downloadDir
        name = re.sub(r"[^\w\- ]+", "", name).strip()[:60] or "abas"
        p = os.path.join(d, name + "-" + datetime.now().strftime("%Y-%m-%d") + ".md")
        with open(p, "w") as f:
            f.write(text)
        return p

    # ------------------------------------------------------------ Chat (com abas, Gmail, Agenda, arquivos e skills)
    BUILTIN_SKILLS = [
        {"name": "resumir", "prompt": "Resuma o conteúdo em tópicos curtos e diretos, com o essencial primeiro."},
        {"name": "traduzir", "prompt": "Traduza o conteúdo para português do Brasil (ou para inglês, se já estiver em português), mantendo o tom."},
        {"name": "responder", "prompt": "Escreva uma resposta curta, simpática e direta em nome do Professor Tiago (Fast Fluent)."},
        {"name": "plano-de-aula", "prompt": "Monte um plano de aula de inglês de 60 minutos a partir do conteúdo: objetivo, aquecimento, apresentação, prática guiada, prática livre e tarefa de casa."},
        {"name": "exercicios", "prompt": "Crie 10 exercícios de inglês variados a partir do conteúdo, com gabarito no final."},
        {"name": "explicar", "prompt": "Explique de forma simples, como para um aluno, com exemplos concretos."},
        {"name": "comparar", "prompt": "Compare as fontes (abas/arquivos) numa tabela e diga qual é melhor para quê."},
    ]

    @pyqtProperty("QVariantList", notify=skillsChanged)
    def skills(self):
        return self.BUILTIN_SKILLS + self.cfg.get("skills", [])

    @pyqtSlot(str, str)
    def addSkill(self, name, prompt):
        name = re.sub(r"[^\w-]+", "-", name.strip().lower()).strip("-")[:30]
        if not name or not prompt.strip():
            return
        sk = [x for x in self.cfg.get("skills", []) if x["name"] != name] + [{"name": name, "prompt": prompt.strip()}]
        self.cfg["skills"] = sk
        jsave(CONFIG, self.cfg)
        self.skillsChanged.emit()
        self.toast.emit("Skill /" + name + " criada")

    @pyqtSlot(str)
    def removeSkill(self, name):
        self.cfg["skills"] = [x for x in self.cfg.get("skills", []) if x["name"] != name]
        jsave(CONFIG, self.cfg)
        self.skillsChanged.emit()

    @pyqtProperty("QVariantList", notify=chatsChanged)
    def chats(self):
        return [{"id": c["id"], "title": c["title"], "updated": c["updated"], "n": len(c["msgs"]),
                 "preview": (c["msgs"][-1]["text"] if c["msgs"] else "")[:140]} for c in self._chats]

    @pyqtSlot(str, result=str)
    def chatGet(self, cid):
        for c in self._chats:
            if c["id"] == cid:
                return json.dumps(c)
        return json.dumps({"id": "", "title": "", "msgs": []})

    @pyqtSlot(str)
    def chatDelete(self, cid):
        self._chats = [c for c in self._chats if c["id"] != cid]
        jsave(CHATS, self._chats)
        self.chatsChanged.emit()

    @pyqtSlot(str, result=str)
    def chatSearch(self, q):
        q = q.lower().strip()
        return json.dumps([{"id": c["id"], "title": c["title"], "updated": c["updated"]} for c in self._chats
                           if not q or q in c["title"].lower() or any(q in m["text"].lower() for m in c["msgs"])][:50])

    def _fileBlocks(self, path):
        """Arquivo anexado → blocos para o Claude (PDF nativo, imagem, Office/texto como texto)."""
        name = os.path.basename(path)
        ext = name.lower().rsplit(".", 1)[-1] if "." in name else ""
        data = open(path, "rb").read()
        if len(data) > 30_000_000:
            raise RuntimeError(name + " é grande demais")
        if ext == "pdf":
            return [{"type": "document", "source": {"type": "base64", "media_type": "application/pdf", "data": base64.b64encode(data).decode()}, "title": name}]
        if ext in ("png", "jpg", "jpeg", "gif", "webp"):
            mt = "image/jpeg" if ext in ("jpg", "jpeg") else "image/" + ext
            return [{"type": "image", "source": {"type": "base64", "media_type": mt, "data": base64.b64encode(data).decode()}}]
        if ext in ("docx", "xlsx", "pptx"):
            import zipfile, io
            z = zipfile.ZipFile(io.BytesIO(data))
            parts = []
            if ext == "docx":
                names = ["word/document.xml"]
            elif ext == "pptx":
                names = sorted([n for n in z.namelist() if re.match(r"ppt/slides/slide\d+\.xml$", n)], key=lambda n: int(re.findall(r"\d+", n)[-1]))
            else:
                names = ["xl/sharedStrings.xml"] + sorted([n for n in z.namelist() if re.match(r"xl/worksheets/sheet\d+\.xml$", n)])
            for n in names:
                if n in z.namelist():
                    xml = z.read(n).decode("utf-8", "ignore")
                    xml = re.sub(r"</(w:p|a:p|row)>", "\n", xml)
                    xml = re.sub(r"<(w:tab|c )[^>]*>", "\t", xml)
                    parts.append(html.unescape(re.sub(r"<[^>]+>", "", xml)))
            text = "\n".join(parts)
        else:
            text = data.decode("utf-8", "ignore")
        return [{"type": "text", "text": f"<arquivo nome=\"{name}\">\n{text[:120000]}\n</arquivo>"}]

    def _gmailContext(self):
        if CORREIO_DIR not in sys.path:
            sys.path.insert(0, CORREIO_DIR)
        import gmail
        if not gmail.has_token():
            return "(Gmail: o Orbe Correio não está conectado)"
        g = gmail.Gmail()
        r = g.list_threads("in:inbox newer_than:3d", max_results=15)
        out = []
        for th in r.get("threads", [])[:15]:
            sm = gmail.summarize_thread(g.thread_meta(th["id"]))
            if sm:
                out.append(f"- {'[não lido] ' if sm['unread'] else ''}{sm['senderName'] or sm['from']}: {sm['subject']} — {sm['snippet'][:200]}")
        return "E-mails recentes da caixa de entrada:\n" + ("\n".join(out) or "(nada)")

    def _agendaContext(self):
        now = time.time() * 1000
        evs = [e for e in jload(CALENDAR, {}).get("events", []) if e.get("end", 0) > now - 3600_000 and e["start"] < now + 7 * 86400_000]
        evs.sort(key=lambda e: e["start"])
        lines = [f"- {datetime.fromtimestamp(e['start'] / 1000).strftime('%a %d/%m %H:%M')}: {e.get('title', '')}"
                 + (f" ({e['location']})" if e.get("location") else "") + (" [Meet]" if e.get("link") else "") for e in evs[:40]]
        return "Agenda dos próximos 7 dias:\n" + ("\n".join(lines) or "(vazia)")

    @pyqtSlot(str, str, str, str, str)
    def chatSend(self, cid, question, contexts, files, skill):
        """contexts: [{kind: tab|gmail|agenda, title, url, text}], files: [paths], skill: instrução extra."""
        now = int(time.time() * 1000)
        chat = next((c for c in self._chats if c["id"] == cid), None)
        if not chat:
            cid = "c" + format(now, "x")
            chat = {"id": cid, "title": question.strip()[:60] or "Conversa", "msgs": [], "updated": now}
            self._chats.insert(0, chat)
        ctxs = json.loads(contexts or "[]")
        fls = json.loads(files or "[]")
        sources = [{"kind": c.get("kind", "tab"), "title": c.get("title", ""), "url": c.get("url", "")} for c in ctxs] + \
                  [{"kind": "file", "title": os.path.basename(f), "url": ""} for f in fls]
        chat["msgs"].append({"role": "user", "text": question, "sources": sources, "skill": skill[:60] if skill else ""})
        chat["updated"] = now
        jsave(CHATS, self._chats)
        self.chatsChanged.emit()
        self.chatUpdated.emit(cid, json.dumps(chat))
        def run():
            try:
                blocks = []
                for c in ctxs:
                    k = c.get("kind", "tab")
                    if k == "gmail":
                        blocks.append({"type": "text", "text": self._gmailContext()})
                    elif k == "agenda":
                        blocks.append({"type": "text", "text": self._agendaContext()})
                    else:
                        blocks.append({"type": "text", "text": f"<aba titulo=\"{c.get('title', '')}\" endereco=\"{c.get('url', '')}\">\n{(c.get('text') or '(conteúdo não carregado)')[:60000]}\n</aba>"})
                for f in fls:
                    blocks += self._fileBlocks(f)
                blocks.append({"type": "text", "text": question})
                msgs = []
                for m in chat["msgs"][:-1][-12:]:
                    msgs.append({"role": m["role"], "content": m["text"]})
                msgs.append({"role": "user", "content": blocks})
                system = ("Você é o Chat do Orbe Navegador, assistente do Professor Tiago (professor de inglês, Fast Fluent). "
                          "Responda em português do Brasil, direto e útil. Use as abas, e-mails, agenda e arquivos fornecidos como fonte; "
                          "cite de qual fonte veio cada informação quando ajudar. Pode usar Markdown (títulos curtos, listas, tabelas). "
                          "Hoje é " + datetime.now().strftime("%A, %d/%m/%Y %H:%M") + ".")
                if skill:
                    system += "\n\nTarefa pedida (skill): " + skill
                ans = self._claude(system, None, effort="medium", max_tokens=8000, messages=msgs)
            except Exception as e:
                ans = "⚠ " + (str(e)[:240] or "não deu para responder agora")
            chat["msgs"].append({"role": "assistant", "text": ans})
            chat["updated"] = int(time.time() * 1000)
            jsave(CHATS, self._chats)
            self.chatsChanged.emit()
            self.chatUpdated.emit(cid, json.dumps(chat))
        threading.Thread(target=run, daemon=True).start()

    # ------------------------------------------------------------ Brief da manhã (agenda + Gmail + Conversas → página de revista)
    @pyqtProperty(str, constant=True)
    def wallpaper(self):
        p = os.path.join(HOME, "Pictures/wallpapers/current")
        return QUrl.fromLocalFile(os.path.realpath(p)).toString() if os.path.exists(p) else ""

    @pyqtProperty(bool, notify=lookChanged)
    def briefAuto(self):
        return bool(self.cfg.get("briefAuto", False))

    @pyqtSlot(bool)
    def setBriefAuto(self, v):
        self.cfg["briefAuto"] = v
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    @pyqtSlot(result=bool)
    def briefDueToday(self):
        """Abrir sozinho: só uma vez por dia, depois das 5h."""
        today = datetime.now().strftime("%Y-%m-%d")
        if not self.briefAuto or datetime.now().hour < 5 or self.cfg.get("briefOpened") == today:
            return False
        self.cfg["briefOpened"] = today
        jsave(CONFIG, self.cfg)
        return True

    def _briefPath(self):
        return os.path.join(DATA, "brief-" + datetime.now().strftime("%Y-%m-%d") + ".json")

    @pyqtSlot(bool)
    def morningBrief(self, force):
        p = self._briefPath()
        if not force and os.path.exists(p):
            self.briefReady.emit(open(p).read())
            return
        def run():
            out = {"date": datetime.now().strftime("%Y-%m-%d"), "made": int(time.time() * 1000)}
            try:
                agenda = self._agendaContext()
                try:
                    mail = self._gmailContext()
                except Exception as e:
                    mail = "(Gmail indisponível: " + str(e)[:80] + ")"
                con = jload(CONVERSAS, {})
                cor = jload(CORREIO, {})
                extra = f"Conversas (WhatsApp/Telegram): {con.get('unread', '?')} mensagens não lidas. Correio: {cor.get('pessoas', '?')} pessoas esperando resposta."
                dias = ["segunda", "terça", "quarta", "quinta", "sexta", "sábado", "domingo"]
                dia = dias[datetime.now().weekday()]
                r = self._claude(
                    "Você escreve o 'Brief da manhã' do Professor Tiago (professor particular de inglês, dono da Fast Fluent), "
                    "no estilo de uma revista elegante e calorosa, em português do Brasil. Seja específico (nomes, horários) e breve. "
                    "Responda APENAS com JSON válido neste formato: {\"titulo\": \"O Brief de " + dia.capitalize() + "\", "
                    "\"abertura\": \"2 frases sobre como é o dia\", \"afazeres\": [{\"titulo\": \"...\", \"detalhe\": \"...\", \"fonte\": \"agenda|gmail|conversas\"}] (3 a 5, o mais importante primeiro), "
                    "\"novidades\": [{\"titulo\": \"...\", \"detalhe\": \"...\", \"fonte\": \"...\"}] (2 a 5), "
                    "\"empurrao\": {\"titulo\": \"uma ação concreta para avançar o negócio hoje\", \"texto\": \"1-2 frases\"}}.",
                    f"Hoje: {datetime.now().strftime('%d/%m/%Y %H:%M')}.\n\n{agenda}\n\n{mail}\n\n{extra}", max_tokens=3000)
                m = re.search(r"\{.*\}", r, re.S)
                out.update(json.loads(m.group(0)))
                out["fontes"] = {"eventos": agenda.count("\n- "), "emails": mail.count("\n- ")}
                with open(p, "w") as f:
                    json.dump(out, f, ensure_ascii=False)
            except Exception as e:
                out["erro"] = str(e)[:200] or "não deu para montar o Brief"
            self.briefReady.emit(json.dumps(out, ensure_ascii=False))
        threading.Thread(target=run, daemon=True).start()

    @pyqtSlot(int, bool)
    def briefCheck(self, i, done):
        p = self._briefPath()
        d = jload(p, None)
        if d and 0 <= i < len(d.get("afazeres", [])):
            d["afazeres"][i]["feito"] = done
            with open(p, "w") as f:
                json.dump(d, f, ensure_ascii=False)

    # ------------------------------------------------------------ atalhos personalizados e novas abas no topo
    @pyqtProperty("QVariantMap", notify=lookChanged)
    def keys(self):
        return self.cfg.get("keys", {})

    @pyqtSlot(str, str)
    def setKey(self, kid, seq):
        k = dict(self.cfg.get("keys", {}))
        if seq:
            k[kid] = seq
        else:
            k.pop(kid, None)
        self.cfg["keys"] = k
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    @pyqtSlot()
    def resetKeys(self):
        self.cfg["keys"] = {}
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    @pyqtProperty(bool, notify=lookChanged)
    def newTop(self):
        return bool(self.cfg.get("newTop", False))

    @pyqtSlot(bool)
    def setNewTop(self, v):
        self.cfg["newTop"] = v
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    @pyqtSlot(QObject)
    def clearProfileData(self, prof):
        """Limpa cache e cookies de um perfil (os logins daquele espaço saem)."""
        try:
            prof.clearHttpCache()
        except Exception:
            pass
        try:
            prof.cookieStore().deleteAllCookies()
            self.toast.emit("Dados do espaço limpos (cache e logins)")
        except Exception:
            self.toast.emit("Cache limpo (os cookies não puderam ser apagados por aqui)")

    # ------------------------------------------------------------ bateria (economia abaixo de 20% fora da tomada)
    @pyqtProperty(bool, notify=batteryChanged)
    def batterySaver(self):
        return getattr(self, "_saver", False)

    @pyqtProperty(int, notify=batteryChanged)
    def batteryLevel(self):
        return getattr(self, "_batt", 100)

    def _checkBattery(self):
        try:
            cap = int(open("/sys/class/power_supply/BAT0/capacity").read().strip())
            st = open("/sys/class/power_supply/BAT0/status").read().strip()
        except Exception:
            return
        saver = st == "Discharging" and cap < 20
        if saver != getattr(self, "_saver", False) or cap != getattr(self, "_batt", -1):
            was = getattr(self, "_saver", False)
            self._saver, self._batt = saver, cap
            self.batteryChanged.emit()
            if saver and not was:
                self.toast.emit(f"Bateria em {cap}%: modo economia ligado (abas dormem mais cedo)")

    # ------------------------------------------------------------ busca por site ("yt" + Tab)
    SITE_SEARCH = {
        "yt": ["YouTube", "https://www.youtube.com/results?search_query=%s"],
        "g": ["Google", "https://www.google.com/search?q=%s"],
        "w": ["Wikipédia", "https://pt.wikipedia.org/w/index.php?search=%s"],
        "ml": ["Mercado Livre", "https://lista.mercadolivre.com.br/%s"],
        "tr": ["Tradutor", "https://translate.google.com/?sl=auto&tl=pt&text=%s&op=translate"],
        "cam": ["Cambridge Dictionary", "https://dictionary.cambridge.org/dictionary/english/%s"],
        "d": ["Dicio", "https://www.dicio.com.br/pesquisa.php?q=%s"],
        "gh": ["GitHub", "https://github.com/search?q=%s"],
        "maps": ["Google Maps", "https://www.google.com/maps/search/%s"],
        "img": ["Imagens do Google", "https://www.google.com/search?tbm=isch&q=%s"],
        "drive": ["Google Drive", "https://drive.google.com/drive/search?q=%s"],
        "mail": ["Gmail", "https://mail.google.com/mail/u/0/#search/%s"],
    }

    @pyqtProperty("QVariantMap", notify=lookChanged)
    def siteSearch(self):
        d = dict(self.SITE_SEARCH)
        d.update(self.cfg.get("siteSearch", {}))
        return {k: v for k, v in d.items() if v}

    @pyqtSlot(str, str, str)
    def addSiteSearch(self, key, name, url):
        key = re.sub(r"[^a-z0-9]", "", key.lower())[:8]
        if not key or "%s" not in url:
            self.toast.emit("Use %s no endereço onde entra a busca")
            return
        ss = dict(self.cfg.get("siteSearch", {})); ss[key] = [name or key, url]
        self.cfg["siteSearch"] = ss
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    @pyqtSlot(str)
    def removeSiteSearch(self, key):
        ss = dict(self.cfg.get("siteSearch", {})); ss[key] = None
        self.cfg["siteSearch"] = ss
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    @pyqtSlot(str)
    def forgetHistory(self, url):
        if self._history.pop(url.split("#")[0], None) is not None:
            self._histDirty = True
            self._flushHistory()

    @pyqtProperty(bool, notify=lookChanged)
    def miniOn(self):
        return bool(self.cfg.get("miniOn", True))

    @pyqtSlot(bool)
    def setMiniOn(self, v):
        self.cfg["miniOn"] = v
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    # ------------------------------------------------------------ abas dormindo e interruptor dos Boosts
    @pyqtProperty(int, notify=lookChanged)
    def sleepMinutes(self):
        return int(self.cfg.get("sleepMinutes", 30))

    @pyqtSlot(int)
    def setSleepMinutes(self, m):
        self.cfg["sleepMinutes"] = m
        jsave(CONFIG, self.cfg)
        self.lookChanged.emit()

    @pyqtProperty(bool, notify=boostsChanged)
    def boostsOn(self):
        return bool(self.cfg.get("boostsOn", True))

    @pyqtSlot(bool)
    def setBoostsOn(self, v):
        self.cfg["boostsOn"] = v
        jsave(CONFIG, self.cfg)
        self.boostsChanged.emit()

    # ------------------------------------------------------------ IA: nomes curtos, resumo de link, perguntar à página
    def _claude(self, system, user, effort="low", max_tokens=2000, messages=None):
        import anthropic
        client = anthropic.Anthropic(api_key=open(ANTHROPIC_KEY).read().strip(), timeout=90.0)
        kwargs = dict(model="claude-opus-5-5", max_tokens=max_tokens, system=system,
                      output_config={"effort": effort},
                      messages=messages or [{"role": "user", "content": user}])
        try:
            resp = client.beta.messages.create(betas=["server-side-fallback-2026-07-01"], fallbacks="default", **kwargs)
        except TypeError:
            resp = client.messages.create(**kwargs)
        if resp.stop_reason == "refusal":
            raise RuntimeError("a IA recusou este pedido")
        return "".join(b.text for b in resp.content if b.type == "text").strip()

    @pyqtProperty(bool, constant=True)
    def hasAI(self):
        return os.path.exists(ANTHROPIC_KEY)

    @pyqtSlot(str)
    def renameTabs(self, text):
        """[{id, title, url}] → (renameReady) {id: nome curto}. Só quando você pede."""
        def run():
            out = {}
            try:
                tabs = json.loads(text)
                lista = "\n".join(f'{t["id"]}\t{t["title"][:140]}\t{t["url"][:120]}' for t in tabs)
                r = self._claude("Você dá nomes curtos para abas de navegador, como o Arc faz: 1 a 4 palavras, em português "
                                 "quando fizer sentido, sem nome do site se ele já for óbvio pelo ícone, sem emoji. "
                                 "Responda APENAS com JSON: {\"id\": \"nome\"}.", "Abas (id, título, endereço):\n" + lista)
                m = re.search(r"\{.*\}", r, re.S)
                out = json.loads(m.group(0)) if m else {}
            except Exception as e:
                out = {"__erro": str(e)[:200]}
            self.renameReady.emit(json.dumps(out))
        threading.Thread(target=run, daemon=True).start()

    @pyqtSlot(str)
    def summarizeLink(self, url):
        if url in self._linkCache:
            self.linkSummaryReady.emit(url, self._linkCache[url])
            return
        def run():
            out = {"url": url}
            try:
                req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept-Language": "pt-BR,pt;q=0.9,en;q=0.8"})
                with urllib.request.urlopen(req, timeout=12) as r:
                    ctype = r.headers.get("Content-Type", "")
                    raw = r.read(2_000_000)
                if "html" not in ctype and "text" not in ctype:
                    raise RuntimeError("não é uma página de texto")
                page = raw.decode("utf-8", "ignore")
                tm = re.search(r"<title[^>]*>(.*?)</title>", page, re.S | re.I)
                out["title"] = html.unescape(re.sub(r"\s+", " ", tm.group(1))).strip()[:160] if tm else ""
                body = re.sub(r"(?is)<(script|style|noscript|svg|nav|footer|header)[^>]*>.*?</\1>", " ", page)
                body = html.unescape(re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", body))).strip()
                if len(body) < 80:
                    raise RuntimeError("a página não tem texto para resumir (pode pedir login)")
                out["text"] = self._claude("Você resume páginas da web para o Professor Tiago antes dele clicar. Em português do Brasil: "
                                           "uma frase dizendo do que se trata e até 3 tópicos curtos com o essencial. Sem markdown além de '• '.",
                                           f"Título: {out['title']}\nEndereço: {url}\n\n{body[:16000]}", max_tokens=700)
            except Exception as e:
                out["error"] = str(e)[:200] or "não deu para ler a página"
            text = json.dumps(out)
            if "text" in out:
                self._linkCache[url] = text
            self.linkSummaryReady.emit(url, text)
        threading.Thread(target=run, daemon=True).start()

    @pyqtSlot(int, str, str, str)
    def askPage(self, rid, page, history, question):
        def run():
            try:
                msgs = []
                for h in json.loads(history or "[]"):
                    msgs.append({"role": h["role"], "content": h["text"]})
                msgs.append({"role": "user", "content": question})
                ans = self._claude("Você responde perguntas sobre a página que o Professor Tiago está vendo no navegador. "
                                   "Use o conteúdo abaixo; se a resposta não estiver na página, diga isso e responda com cuidado. "
                                   "Português do Brasil, direto, curto. Texto simples (pode usar '• ' para listas).\n\n<pagina>\n"
                                   + page[:90000] + "\n</pagina>", None, effort="medium", max_tokens=3000, messages=msgs)
            except Exception as e:
                ans = "⚠ " + (str(e)[:200] or "não deu para perguntar agora")
            self.askReady.emit(rid, ans)
        threading.Thread(target=run, daemon=True).start()

    @pyqtSlot(result=bool)
    def shiftDown(self):
        return bool(QGuiApplication.queryKeyboardModifiers() & Qt.KeyboardModifier.ShiftModifier)

    # ------------------------------------------------------------ bloqueio de anúncios
    def _loadAdList(self):
        doms = set(ADS_BUILTIN)
        try:
            for line in open(ADLIST):
                d = line.strip()
                if d and not d.startswith("#"):
                    doms.add(d)
        except OSError:
            pass
        self.blocker.domains = doms
        self.blocker.enabled = bool(self.cfg.get("adblock", True))
        self.blocker.allow = set(self.cfg.get("adblockAllow", []))

    @pyqtSlot(QObject)
    def attachProfile(self, prof):
        """Liga o bloqueio de anúncios (e, no perfil principal, as extensões) num perfil do navegador."""
        try:
            prof.setUrlRequestInterceptor(self.blocker)
        except Exception as e:
            print("bloqueio: não deu para ligar no perfil:", e, file=sys.stderr)
        if self._extmgr is None:
            try:
                self._extmgr = prof.extensionManager()
                for sig in ("installFinished", "loadFinished", "uninstallFinished", "unloadFinished"):
                    getattr(self._extmgr, sig).connect(self._extEvent)
                self.extensionsChanged.emit()
            except Exception as e:
                print("extensões: indisponível:", e, file=sys.stderr)

    @pyqtProperty(bool, notify=blockChanged)
    def adblock(self):
        return self.blocker.enabled

    @pyqtSlot(bool)
    def setAdblock(self, on):
        self.blocker.enabled = on
        self.cfg["adblock"] = on
        jsave(CONFIG, self.cfg)
        self.blockChanged.emit()

    @pyqtSlot(str, result=bool)
    def adblockAllowed(self, host):
        return host in self.blocker.allow

    @pyqtSlot(str)
    def toggleAdblockSite(self, host):
        if host in self.blocker.allow:
            self.blocker.allow.discard(host)
        else:
            self.blocker.allow.add(host)
        self.cfg["adblockAllow"] = sorted(self.blocker.allow)
        jsave(CONFIG, self.cfg)
        self.blockChanged.emit()

    @pyqtSlot(str, result=int)
    def blockedOn(self, host):
        return self.blocker.counts.get(host, 0)

    @pyqtProperty(int, notify=blockChanged)
    def adlistSize(self):
        return len(self.blocker.domains)

    @pyqtSlot()
    def updateAdList(self):
        """Baixa a EasyList + EasyPrivacy (listas públicas de bloqueio) e guarda só os domínios."""
        def run():
            doms = set()
            try:
                for u in ("https://easylist.to/easylist/easylist.txt", "https://easylist.to/easylist/easyprivacy.txt"):
                    req = urllib.request.Request(u, headers={"User-Agent": "Orbe Navegador"})
                    with urllib.request.urlopen(req, timeout=30) as r:
                        for line in r.read().decode("utf-8", "ignore").splitlines():
                            m = re.match(r"^\|\|([a-z0-9][a-z0-9.-]*\.[a-z]{2,})\^(\$third-party)?$", line.strip())
                            if m:
                                doms.add(m.group(1))
                with open(ADLIST, "w") as f:
                    f.write("# EasyList + EasyPrivacy (domínios), " + datetime.now().strftime("%Y-%m-%d") + "\n" + "\n".join(sorted(doms)))
                self._loadAdList()
                self.toast.emit(f"Lista de bloqueio atualizada: {len(self.blocker.domains)} domínios")
            except Exception as e:
                self.toast.emit("Não deu para atualizar a lista: " + str(e)[:80])
            self.blockChanged.emit()
        threading.Thread(target=run, daemon=True).start()

    # ------------------------------------------------------------ extensões (Chrome Web Store)
    @pyqtProperty("QVariantList", notify=extensionsChanged)
    def extensions(self):
        if not self._extmgr:
            return []
        out = []
        for e in self._extmgr.extensions():
            if not e.isInstalled():      # extensões internas do motor (PDF etc.) ficam de fora
                continue
            out.append({"id": e.id(), "name": e.name() or e.id(), "description": e.description(), "enabled": e.isEnabled(),
                        "loaded": e.isLoaded(), "installed": e.isInstalled(), "popup": e.actionPopupUrl().toString(),
                        "error": e.error(), "path": e.path()})
        return out

    @pyqtProperty(bool, notify=extensionsChanged)
    def extensionsAvailable(self):
        return self._extmgr is not None

    def _extEvent(self, info):
        if info.error():
            self.toast.emit("Extensão: " + info.error()[:120])
        elif info.isInstalled() and not info.isEnabled() and info.id() not in self.cfg.get("extDisabled", []):
            self._extmgr.setExtensionEnabled(info, True)     # instalou: já liga
            self.toast.emit("Extensão instalada: " + (info.name() or info.id()))
        self.extensionsChanged.emit()

    @pyqtSlot(str)
    def installExtension(self, text):
        """Aceita o link da Chrome Web Store, o ID (32 letras) ou uma pasta/zip local."""
        t = text.strip()
        if not self._extmgr:
            self.toast.emit("Extensões não estão disponíveis neste motor")
            return
        if os.path.exists(os.path.expanduser(t)):
            p = os.path.expanduser(t)
            self._extmgr.installExtension(p)
            return
        m = re.search(r"\b([a-p]{32})\b", t)
        if not m:
            self.toast.emit("Cole o link da extensão na Chrome Web Store")
            return
        eid = m.group(1)
        if any(e.id() == eid for e in self._extmgr.extensions()):
            self.toast.emit("Essa extensão já está instalada")
            return
        self.toast.emit("Baixando a extensão…")
        def run():
            try:
                u = ("https://clients2.google.com/service/update2/crx?response=redirect&prodversion=" + CHROME +
                     "&acceptformat=crx2,crx3&x=id%3D" + eid + "%26uc")
                req = urllib.request.Request(u, headers={"User-Agent": USER_AGENT})
                with urllib.request.urlopen(req, timeout=60) as r:
                    data = r.read(60_000_000)
                if data[:4] != b"Cr24":
                    raise RuntimeError("a loja não devolveu uma extensão")
                ver = int.from_bytes(data[4:8], "little")
                if ver == 3:
                    start = 12 + int.from_bytes(data[8:12], "little")
                else:
                    start = 16 + int.from_bytes(data[8:12], "little") + int.from_bytes(data[12:16], "little")
                os.makedirs(EXT_DL, exist_ok=True)
                zp = os.path.join(EXT_DL, eid + ".zip")
                with open(zp, "wb") as f:
                    f.write(data[start:])
                self._extDownloaded.emit(eid, zp)
            except Exception as e:
                self.toast.emit("Não deu para baixar a extensão: " + str(e)[:80])
        threading.Thread(target=run, daemon=True).start()

    def _installDownloaded(self, eid, zp):
        self._extmgr.installExtension(zp)

    @pyqtSlot(str, bool)
    def setExtensionEnabled(self, eid, on):
        dis = set(self.cfg.get("extDisabled", []))
        (dis.discard if on else dis.add)(eid)
        self.cfg["extDisabled"] = sorted(dis)
        jsave(CONFIG, self.cfg)
        for e in (self._extmgr.extensions() if self._extmgr else []):
            if e.id() == eid:
                self._extmgr.setExtensionEnabled(e, on)
        self.extensionsChanged.emit()

    @pyqtSlot(str)
    def removeExtension(self, eid):
        for e in (self._extmgr.extensions() if self._extmgr else []):
            if e.id() == eid:
                (self._extmgr.uninstallExtension if e.isInstalled() else self._extmgr.unloadExtension)(e)

    # ------------------------------------------------------------ celular (KDE Connect) e sincronização (Google Drive)
    @pyqtSlot(str)
    def sendToPhone(self, url):
        def run():
            try:
                ids = subprocess.run(["kdeconnect-cli", "-a", "--id-name-only"], capture_output=True, text=True, timeout=10).stdout.strip().splitlines()
                if not ids:
                    self.toast.emit("Nenhum celular conectado no KDE Connect agora")
                    return
                did, name = ids[0].split(" ", 1) if " " in ids[0] else (ids[0], "celular")
                subprocess.run(["kdeconnect-cli", "-d", did, "--share", url], capture_output=True, timeout=15)
                self.toast.emit("Enviado para " + name)
            except Exception as e:
                self.toast.emit("Não deu para enviar: " + str(e)[:80])
        threading.Thread(target=run, daemon=True).start()

    @pyqtProperty(bool, notify=syncChanged)
    def syncOn(self):
        return bool(self.cfg.get("syncOn", False))

    @pyqtProperty(str, notify=syncChanged)
    def syncTarget(self):
        return self.cfg.get("syncTarget", "gdrive:Orbe/Navegador")

    @pyqtProperty(str, notify=syncChanged)
    def syncStatus(self):
        return self.cfg.get("syncStatus", "")

    @pyqtSlot(bool)
    def setSyncOn(self, on):
        self.cfg["syncOn"] = on
        jsave(CONFIG, self.cfg)
        self.syncChanged.emit()

    @pyqtSlot()
    def syncTouch(self):
        self._lastLocalChange = int(time.time() * 1000)
        self.cfg["syncLocalChange"] = self._lastLocalChange
        jsave(CONFIG, self.cfg)

    @pyqtSlot(str)
    def syncNow(self, spaces_json):
        """Junta atalhos, abas fixas dos espaços, regras, boosts, notas e quadros; o mais novo vence."""
        if self._syncBusy:
            return
        self._syncBusy = True
        def run():
            me = socket.gethostname()
            target = self.syncTarget.rstrip("/") + "/sync.json"
            status = ""
            try:
                tmp = os.path.join(tempfile.gettempdir(), f"orbe-sync-{os.getpid()}.json")
                remote = None
                r = subprocess.run(["rclone", "copyto", target, tmp], capture_output=True, text=True, timeout=90)
                if r.returncode == 0 and os.path.exists(tmp):
                    remote = jload(tmp, None)
                    os.remove(tmp)
                if remote and remote.get("updated", 0) > self._lastLocalChange and remote.get("machine") != me:
                    # o outro computador mudou depois: traz para cá
                    self.cfg["pins"] = remote.get("pins", self.cfg["pins"])
                    self.cfg["rules"] = remote.get("rules", self.cfg.get("rules", []))
                    jsave(CONFIG, self.cfg)
                    self._boosts = remote.get("boosts", self._boosts); jsave(BOOSTS, self._boosts)
                    def merge(local, other):
                        byid = {x["id"]: x for x in local}
                        for x in other:
                            if x["id"] not in byid or x.get("updated", 0) > byid[x["id"]].get("updated", 0):
                                byid[x["id"]] = x
                        return sorted(byid.values(), key=lambda x: -x.get("updated", 0))
                    self._notes = merge(self._notes, remote.get("notes", [])); jsave(NOTES, self._notes)
                    self._easels = merge(self._easels, remote.get("easels", [])); jsave(EASELS, self._easels)
                    self._lastLocalChange = remote["updated"]
                    self.cfg["syncLocalChange"] = self._lastLocalChange
                    self.pinsChanged.emit(); self.rulesChanged.emit(); self.boostsChanged.emit()
                    self.notesChanged.emit(); self.easelsChanged.emit()
                    self.syncApply.emit(json.dumps(remote.get("spaces", [])))
                    status = "trouxe as mudanças de " + str(remote.get("machine", "outro computador"))
                elif not remote or self._lastLocalChange > remote.get("updated", 0) or remote.get("machine") == me:
                    bundle = {"machine": me, "updated": self._lastLocalChange or int(time.time() * 1000),
                              "pins": self.cfg["pins"], "rules": self.cfg.get("rules", []), "boosts": self._boosts,
                              "notes": self._notes, "easels": [e for e in self._easels],
                              "spaces": json.loads(spaces_json or "[]")}
                    jsave(SYNC_LOCAL, bundle)
                    r = subprocess.run(["rclone", "copyto", SYNC_LOCAL, target], capture_output=True, text=True, timeout=120)
                    status = "enviado" if r.returncode == 0 else "erro ao enviar: " + (r.stderr.strip().splitlines() or [""])[-1][:80]
                else:
                    status = "em dia"
            except Exception as e:
                status = "erro: " + str(e)[:80]
            self.cfg["syncStatus"] = datetime.now().strftime("%H:%M") + " · " + status
            jsave(CONFIG, self.cfg)
            self._syncBusy = False
            self.syncChanged.emit()
        threading.Thread(target=run, daemon=True).start()

    # ------------------------------------------------------------ importar do Chrome
    @pyqtSlot(result=str)
    def importChrome(self):
        """Histórico (mais visitados e recentes) entra no histórico do Orbe; favoritos voltam para a interface."""
        out = {"history": 0, "bookmarks": []}
        try:
            src = os.path.join(CHROME_DIR, "History")
            if os.path.exists(src):
                tmp = os.path.join(tempfile.gettempdir(), f"orbe-chrome-history-{os.getpid()}.sqlite")
                shutil.copy2(src, tmp)
                con = sqlite3.connect(tmp)
                rows = con.execute("SELECT url, title, visit_count, last_visit_time FROM urls WHERE hidden = 0 "
                                   "ORDER BY last_visit_time DESC LIMIT 2500").fetchall()
                con.close()
                os.remove(tmp)
                for url, title, n, last in rows:
                    if not url.startswith("http"):
                        continue
                    t = (last / 1_000_000 - 11644473600) if last else 0     # tempo do Chrome → unix
                    key = url.split("#")[0]
                    h = self._history.get(key) or {"title": "", "n": 0, "t": 0}
                    h["n"] = max(h["n"], int(n or 0))
                    h["t"] = max(h["t"], t)
                    h["title"] = h["title"] or (title or "")[:200]
                    self._history[key] = h
                    out["history"] += 1
                self._histDirty = True
                self._flushHistory()
            bm = jload(os.path.join(CHROME_DIR, "Bookmarks"), None)
            if bm:
                def walk(node):
                    if node.get("type") == "url":
                        return {"kind": "url", "name": node.get("name", ""), "url": node.get("url", "")}
                    return {"kind": "folder", "name": node.get("name", ""), "children": [walk(c) for c in node.get("children", [])]}
                roots = bm.get("roots", {})
                out["bookmarks"] = [walk(roots[k]) for k in ("bookmark_bar", "other") if k in roots and roots[k].get("children")]
        except Exception as e:
            out["error"] = str(e)[:160]
        return json.dumps(out)

    # ------------------------------------------------------------ Boosts
    @pyqtProperty("QVariantMap", notify=boostsChanged)
    def boosts(self):
        return self._boosts

    @pyqtSlot(str, str)
    def setBoost(self, host, text):
        try:
            self._boosts[host] = json.loads(text)
        except Exception:
            return
        jsave(BOOSTS, self._boosts)
        self.boostsChanged.emit()
        self.syncTouch()

    @pyqtSlot(str)
    def removeBoost(self, host):
        if self._boosts.pop(host, None) is not None:
            jsave(BOOSTS, self._boosts)
            self.boostsChanged.emit()
            self.syncTouch()

    # ------------------------------------------------------------ downloads
    @pyqtProperty("QVariantList", notify=downloadsChanged)
    def downloadsList(self):
        return self._downloads

    @pyqtSlot(str, str, str)
    def addDownload(self, name, folder, url):
        path = os.path.join(folder, name)
        try:
            size = os.path.getsize(path)
        except OSError:
            size = 0
        self._downloads = [d for d in self._downloads if d["path"] != path]
        self._downloads.insert(0, {"name": name, "path": path, "url": url, "size": size, "time": int(time.time() * 1000)})
        del self._downloads[300:]
        jsave(DOWNLOADS, self._downloads)
        self.downloadsChanged.emit()

    @pyqtSlot(int)
    def forgetDownload(self, i):
        if 0 <= i < len(self._downloads):
            self._downloads.pop(i)
            jsave(DOWNLOADS, self._downloads)
            self.downloadsChanged.emit()

    @pyqtSlot()
    def clearDownloads(self):
        self._downloads = []
        jsave(DOWNLOADS, self._downloads)
        self.downloadsChanged.emit()

    @pyqtSlot(str, result=bool)
    def fileExists(self, path):
        return os.path.exists(path)

    @pyqtSlot(str)
    def showInFolder(self, path):
        subprocess.Popen(["dbus-send", "--session", "--dest=org.freedesktop.FileManager1", "--type=method_call",
                          "/org/freedesktop/FileManager1", "org.freedesktop.FileManager1.ShowItems",
                          "array:string:file://" + path, "string:"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # ------------------------------------------------------------ capturas
    @pyqtProperty("QVariantList", notify=capturesChanged)
    def captures(self):
        fs = [os.path.join(CAPTURES, f) for f in os.listdir(CAPTURES) if f.endswith(".png")]
        fs.sort(key=os.path.getmtime, reverse=True)
        return [{"path": f, "url": QUrl.fromLocalFile(f).toString(), "time": int(os.path.getmtime(f) * 1000)} for f in fs[:200]]

    @pyqtSlot(result=str)
    def newCapturePath(self):
        return os.path.join(CAPTURES, datetime.now().strftime("captura-%Y-%m-%d-%H%M%S.png"))

    @pyqtSlot(str)
    def captureSaved(self, path):
        img = QImage(path)
        if not img.isNull():
            QGuiApplication.clipboard().setImage(img)
        self.capturesChanged.emit()

    @pyqtSlot(str)
    def copyImage(self, path):
        img = QImage(path)
        if not img.isNull():
            QGuiApplication.clipboard().setImage(img)
            self.toast.emit("Imagem copiada")

    @pyqtSlot(str)
    def saveCaptureToPictures(self, path):
        pics = subprocess.run(["xdg-user-dir", "PICTURES"], capture_output=True, text=True).stdout.strip() or os.path.join(HOME, "Imagens")
        dest = os.path.join(pics, "Capturas")
        os.makedirs(dest, exist_ok=True)
        import shutil
        out = os.path.join(dest, os.path.basename(path))
        shutil.copy2(path, out)
        self.toast.emit("Salva em " + out.replace(HOME, "~"))

    @pyqtSlot(str)
    def deleteCapture(self, path):
        if os.path.dirname(os.path.abspath(path)) == CAPTURES and os.path.exists(path):
            os.remove(path)
            self.capturesChanged.emit()

    # ------------------------------------------------------------ notas
    @pyqtProperty("QVariantList", notify=notesChanged)
    def notes(self):
        return self._notes

    @pyqtSlot(result=str)
    def newNote(self):
        nid = "n" + format(int(time.time() * 1000), "x")
        self._notes.insert(0, {"id": nid, "title": "", "text": "", "updated": int(time.time() * 1000)})
        jsave(NOTES, self._notes)
        self.notesChanged.emit()
        self.syncTouch()
        return nid

    @pyqtSlot(str, str, str)
    def saveNote(self, nid, title, text):
        for n in self._notes:
            if n["id"] == nid:
                if n["title"] == title and n["text"] == text:
                    return
                n.update(title=title, text=text, updated=int(time.time() * 1000))
                self._notes.sort(key=lambda x: -x["updated"])
                jsave(NOTES, self._notes)
                self.notesChanged.emit()
                self.syncTouch()
                return

    @pyqtSlot(str)
    def deleteNote(self, nid):
        self._notes = [n for n in self._notes if n["id"] != nid]
        jsave(NOTES, self._notes)
        self.notesChanged.emit()
        self.syncTouch()

    # ------------------------------------------------------------ quadros (easels)
    @pyqtProperty("QVariantList", notify=easelsChanged)
    def easels(self):
        return self._easels

    @pyqtSlot(str, result=str)
    def newEasel(self, name):
        eid = "q" + format(int(time.time() * 1000), "x")
        self._easels.insert(0, {"id": eid, "name": name or "Novo quadro", "items": [], "updated": int(time.time() * 1000)})
        jsave(EASELS, self._easels)
        self.easelsChanged.emit()
        self.syncTouch()
        return eid

    @pyqtSlot(str, str)
    def saveEasel(self, eid, text):
        try:
            data = json.loads(text)
        except Exception:
            return
        for e in self._easels:
            if e["id"] == eid:
                e.update(name=data.get("name", e["name"]), items=data.get("items", []), updated=int(time.time() * 1000))
                jsave(EASELS, self._easels)
                self.easelsChanged.emit()
                self.syncTouch()
                return

    @pyqtSlot(str, str, result=str)
    def addEaselItem(self, eid, item):
        if not eid:
            eid = self.newEasel("Recortes")
        for e in self._easels:
            if e["id"] == eid:
                it = json.loads(item)
                n = len(e["items"])
                it.setdefault("x", 60 + (n % 6) * 40)
                it.setdefault("y", 60 + (n % 6) * 40)
                e["items"].append(it)
                e["updated"] = int(time.time() * 1000)
                jsave(EASELS, self._easels)
                self.easelsChanged.emit()
                self.syncTouch()
        return eid

    @pyqtSlot(str)
    def deleteEasel(self, eid):
        self._easels = [e for e in self._easels if e["id"] != eid]
        jsave(EASELS, self._easels)
        self.easelsChanged.emit()
        self.syncTouch()

    # ------------------------------------------------------------ prévia do Gmail e da Agenda
    @pyqtSlot()
    def requestMailPreview(self):
        t, cached = self._mailCache
        if cached and time.time() - t < 90:
            self.mailPreviewReady.emit(cached)
            return
        threading.Thread(target=self._mailPreview, daemon=True).start()

    def _mailPreview(self):
        out = {"ok": False, "threads": [], "unread": 0}
        try:
            if CORREIO_DIR not in sys.path:
                sys.path.insert(0, CORREIO_DIR)
            import gmail
            if not gmail.has_token():
                out["error"] = "Entre no Orbe Correio para ver os e-mails aqui"
            else:
                g = gmail.Gmail()
                r = g.list_threads("in:inbox is:unread category:primary", max_results=6)
                out["unread"] = r.get("resultSizeEstimate", 0)
                for th in r.get("threads", [])[:5]:
                    sm = gmail.summarize_thread(g.thread_meta(th["id"]))
                    if sm:
                        out["threads"].append({"id": sm["id"], "from": sm["senderName"] or sm["from"], "subject": sm["subject"],
                                               "snippet": sm["snippet"][:140], "time": sm["time"]})
                out["ok"] = True
        except Exception as e:
            out["error"] = "Não deu para ler o Gmail agora"
            print("prévia do Gmail:", e, file=sys.stderr)
        text = json.dumps(out)
        if out["ok"]:
            self._mailCache = (time.time(), text)
        self.mailPreviewReady.emit(text)

    @pyqtSlot(result=str)
    def calendarPreview(self):
        now = time.time() * 1000
        evs = [e for e in jload(CALENDAR, {}).get("events", []) if not e.get("allDay") and e.get("end", 0) > now]
        evs.sort(key=lambda e: e["start"])
        return json.dumps([{"title": e.get("title", ""), "start": e["start"], "end": e["end"], "link": e.get("link", ""),
                            "location": e.get("location", "")} for e in evs[:5]])

    # ------------------------------------------------------------ regras de destino e janela rápida
    @pyqtProperty("QVariantList", notify=rulesChanged)
    def rules(self):
        return self.cfg.get("rules", [])

    @pyqtSlot(str, str)
    def addRule(self, host, space):
        host = self._host(host if "://" in host else "https://" + host.strip().strip("/"))
        if not host or not space:
            return
        rules = [r for r in self.cfg.get("rules", []) if r["host"] != host]
        rules.append({"host": host, "space": space})
        self.cfg["rules"] = rules
        jsave(CONFIG, self.cfg)
        self.rulesChanged.emit()
        self.syncTouch()
        self.toast.emit(f"{host} vai abrir sempre em {space}")

    @pyqtSlot(int)
    def removeRule(self, i):
        rules = self.cfg.get("rules", [])
        if 0 <= i < len(rules):
            rules.pop(i)
            jsave(CONFIG, self.cfg)
            self.rulesChanged.emit()
            self.syncTouch()

    @pyqtSlot(str, result=str)
    def ruleFor(self, url):
        h = self._host(url)
        for r in self.cfg.get("rules", []):
            if h == r["host"] or h.endswith("." + r["host"]):
                return r["space"]
        return ""

    @pyqtProperty(bool, notify=rulesChanged)
    def littleWindow(self):
        return bool(self.cfg.get("littleWindow", True))

    @pyqtSlot(bool)
    def setLittleWindow(self, on):
        self.cfg["littleWindow"] = on
        jsave(CONFIG, self.cfg)
        self.rulesChanged.emit()
        self.syncTouch()

    # ------------------------------------------------------------ arquivo de abas
    @pyqtProperty(float, notify=archiveChanged)
    def archiveHours(self):
        return float(self.cfg.get("archiveHours", 12))

    @pyqtSlot(float)
    def setArchiveHours(self, h):
        self.cfg["archiveHours"] = h
        jsave(CONFIG, self.cfg)
        self.archiveChanged.emit()

    @pyqtProperty("QVariantList", notify=archiveChanged)
    def archived(self):
        return self._archive

    @pyqtSlot(str)
    def archiveTabs(self, text):
        try:
            items = json.loads(text)
        except Exception:
            return
        now = int(time.time() * 1000)
        for it in items:
            if it.get("url", "").startswith("http"):
                self._archive.insert(0, {"url": it["url"], "title": it.get("title") or it["url"],
                                         "space": it.get("space", ""), "time": now})
        del self._archive[600:]
        jsave(ARCHIVE, self._archive)
        self.archiveChanged.emit()

    @pyqtSlot(int)
    def forgetArchived(self, i):
        if 0 <= i < len(self._archive):
            self._archive.pop(i)
            jsave(ARCHIVE, self._archive)
            self.archiveChanged.emit()

    @pyqtSlot()
    def clearArchive(self):
        self._archive = []
        jsave(ARCHIVE, self._archive)
        self.archiveChanged.emit()

    # ------------------------------------------------------------ arrumar abas (agrupar por assunto)
    @pyqtSlot(str)
    def tidyTabs(self, text):
        """Recebe [{id, title, url}] e devolve (sinal tidyReady) [{name, ids:[...]}].
        Usa o Claude quando há chave (só quando você clica em Arrumar); senão agrupa por site."""
        try:
            tabs = json.loads(text)
        except Exception:
            tabs = []
        threading.Thread(target=self._tidy, args=(tabs,), daemon=True).start()

    def _tidyByHost(self, tabs):
        groups = {}
        for t in tabs:
            h = self._host(t["url"])
            parts = h.split(".")
            base = parts[-3] if len(parts) >= 3 and parts[-2] in ("com", "net", "org", "gov", "edu") else (parts[-2] if len(parts) >= 2 else h)
            groups.setdefault(base.capitalize() or "Outros", []).append(t["id"])
        return [{"name": k, "ids": v} for k, v in groups.items()]

    def _tidy(self, tabs):
        result = None
        if len(tabs) >= 3 and os.path.exists(ANTHROPIC_KEY):
            try:
                import anthropic
                client = anthropic.Anthropic(api_key=open(ANTHROPIC_KEY).read().strip(), timeout=60.0)
                lista = "\n".join(f'{t["id"]}\t{t["title"][:120]}\t{t["url"][:160]}' for t in tabs)
                kwargs = dict(
                    model="claude-opus-5-5", max_tokens=4000,
                    output_config={"effort": "low"},
                    system=("Você organiza abas de navegador em grupos por assunto/tarefa, como o 'Tidy Tabs' do Arc. "
                            "Nomes de grupo em português, curtos (1 a 3 palavras), sem emoji. "
                            "Cada aba vai em exatamente um grupo; grupos de uma aba só são permitidos mas evite-os. "
                            "Responda APENAS com JSON: [{\"name\": \"...\", \"ids\": [..]}]."),
                    messages=[{"role": "user", "content": "Abas (id, título, endereço):\n" + lista}])
                try:
                    resp = client.beta.messages.create(betas=["server-side-fallback-2026-07-01"], fallbacks="default", **kwargs)
                except TypeError:
                    resp = client.messages.create(**kwargs)
                out = "".join(b.text for b in resp.content if b.type == "text")
                m = re.search(r"\[.*\]", out, re.S)
                data = json.loads(m.group(0)) if m else None
                ids = {t["id"] for t in tabs}
                if isinstance(data, list):
                    result = [{"name": str(g.get("name", "Grupo"))[:30], "ids": [i for i in g.get("ids", []) if i in ids]}
                              for g in data if isinstance(g, dict)]
            except Exception as e:
                print("arrumar abas: IA falhou, agrupando por site:", e, file=sys.stderr)
        if not result:
            result = self._tidyByHost(tabs)
        self.tidyReady.emit(json.dumps(result))

    # ------------------------------------------------------------ vidro igual ao terminal
    @pyqtProperty(float, constant=True)
    def glassOpacity(self):
        """A mesma transparência do kitty (background_opacity do tema), sem desfoque."""
        try:
            for line in open(os.path.join(HOME, ".config/kitty/colors.conf")):
                if line.split()[:1] == ["background_opacity"]:
                    return float(line.split()[1])
        except (OSError, ValueError, IndexError):
            pass
        return 0.7

    # ------------------------------------------------------------ lateral
    @pyqtProperty(float, constant=True)
    def sidebarWidth(self):
        return float(self.cfg.get("sidebarWidth", 270))

    @pyqtSlot(float)
    def setSidebarWidth(self, w):
        self.cfg["sidebarWidth"] = round(w)
        jsave(CONFIG, self.cfg)

    # ------------------------------------------------------------ ícones dos sites
    @staticmethod
    def _host(url):
        h = (urllib.parse.urlparse(url).hostname or "").lower()
        return h[4:] if h.startswith("www.") else h

    @pyqtProperty("QVariantMap", notify=iconsChanged)
    def icons(self):
        return self._icons

    @pyqtSlot(str, result=str)
    def iconFor(self, url):
        return self._icons.get(self._host(url), "")

    def _fetchKnownIcons(self):
        hosts = [self._host(p["url"]) for p in self.cfg["pins"]]
        hosts += [h for _, _, h in self._topSites()]
        for h in hosts:
            self.ensureIcon(h)

    @pyqtSlot(str)
    def ensureIcon(self, host):
        if "/" in host:
            host = self._host(host)
        if not host or host in self._icons or host in self._iconTried:
            return
        self._iconTried.add(host)
        threading.Thread(target=self._downloadIcon, args=(host,), daemon=True).start()

    def _get(self, url, limit=512_000):
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req, timeout=8) as r:
            return r.status, r.headers.get("Content-Type", ""), r.read(limit)

    def _pageIcons(self, host):
        """Ícones que a própria página declara (<link rel="icon" / "apple-touch-icon">), maiores primeiro."""
        try:
            _, ctype, body = self._get(f"https://{host}/", 1_000_000)
        except Exception:
            return []
        if "html" not in ctype:
            return []
        page = body.decode("utf-8", "ignore")
        found = []
        for tag in re.findall(r"<link\b[^>]*>", page, re.I):
            rel = re.search(r"rel=[\"']?([^\"'>]+)", tag, re.I)
            href = re.search(r"href=[\"']?([^\"' >]+)", tag, re.I)
            if not rel or not href or "icon" not in rel.group(1).lower() or "mask" in rel.group(1).lower():
                continue
            size = re.search(r"sizes=[\"']?(\d+)", tag, re.I)
            n = int(size.group(1)) if size else (180 if "apple" in rel.group(1).lower() else 32)
            if href.group(1).lower().endswith(".svg"):
                n = 1   # SVG o QImage nem sempre lê; fica por último
            found.append((n, urllib.parse.urljoin(f"https://{host}/", html.unescape(href.group(1)))))
        found.sort(key=lambda x: -x[0])
        return [u for _, u in found]

    def _downloadIcon(self, host):
        # 1º o que a página declara; 2º o ícone grande na raiz; 3º o serviço de ícones do Google; 4º /favicon.ico
        tries = self._pageIcons(host) + [
            f"https://{host}/apple-touch-icon.png",
            "https://www.google.com/s2/favicons?sz=128&domain_url="
            + urllib.parse.quote(f"https://{host}{ICON_PATHS.get(host, '/')}", safe=""),
            f"https://{host}/favicon.ico"]
        best = None
        for u in tries:
            try:
                status, ctype, data = self._get(u)
                if status != 200 or "html" in ctype:
                    continue
                img = QImage()
                if not img.loadFromData(data) or img.width() < 16:
                    continue
                if best is None or img.width() > best.width():
                    best = img
                if best.width() >= 64:
                    break
            except Exception:
                continue
        if best is None:
            self._iconTried.discard(host)   # tenta de novo numa próxima visita
            return
        img = best.scaled(64, 64, Qt.AspectRatioMode.KeepAspectRatio, Qt.TransformationMode.SmoothTransformation)
        if img.save(os.path.join(ICONS, host + ".png"), "PNG"):
            self._iconFetched.emit(host)

    def _onIconFetched(self, host):
        self._icons = dict(self._icons)
        self._icons[host] = QUrl.fromLocalFile(os.path.join(ICONS, host + ".png")).toString()
        self.iconsChanged.emit()

    def _iconData(self, host):
        f = os.path.join(ICONS, host + ".png")
        try:
            return "data:image/png;base64," + base64.b64encode(open(f, "rb").read()).decode()
        except Exception:
            return ""

    # ------------------------------------------------------------ atalhos fixos
    @pyqtProperty("QVariantList", notify=pinsChanged)
    def pins(self):
        return self.cfg["pins"]

    @pyqtSlot(str, str)
    def addPin(self, url, title):
        if any(p["url"] == url for p in self.cfg["pins"]):
            self.toast.emit("Já está nos atalhos")
            return
        palette = ["#5b6cff", "#ff5a4f", "#3b5bff", "#30d158", "#ff3b3b", "#ffb020", "#bf5af2", "#64d2ff"]
        name = re.split(r"\s+[-|–—·:]\s+", (title or "").strip())[0].strip() or self._host(url).split(".")[0].capitalize()
        if len(name) > 16:
            name = self._host(url).split(".")[0].capitalize()
        self.cfg["pins"].append({"name": name, "url": url, "color": palette[len(self.cfg["pins"]) % len(palette)]})
        jsave(CONFIG, self.cfg)
        self.pinsChanged.emit()
        self.syncTouch()
        self.ensureIcon(url)
        self.toast.emit("Fixado nos atalhos: " + name)

    @pyqtSlot(int, int)
    def movePin(self, i, j):
        ps = self.cfg["pins"]
        if 0 <= i < len(ps) and 0 <= j < len(ps) and i != j:
            ps.insert(j, ps.pop(i))
            jsave(CONFIG, self.cfg)
            self.pinsChanged.emit()
            self.syncTouch()

    @pyqtSlot(int, str)
    def renamePin(self, i, name):
        name = name.strip()[:24]
        if 0 <= i < len(self.cfg["pins"]) and name:
            self.cfg["pins"][i]["name"] = name
            jsave(CONFIG, self.cfg)
            self.pinsChanged.emit()
            self.syncTouch()

    @pyqtSlot(str, result=bool)
    def isPinned(self, url):
        return any(p["url"] == url for p in self.cfg["pins"])

    @pyqtSlot(int)
    def removePin(self, i):
        if 0 <= i < len(self.cfg["pins"]):
            p = self.cfg["pins"].pop(i)
            jsave(CONFIG, self.cfg)
            self.pinsChanged.emit()
            self.syncTouch()
            self.toast.emit("Tirado dos atalhos: " + p["name"])

    # ------------------------------------------------------------ endereço
    @pyqtSlot(str, result=str)
    def resolve(self, text):
        t = text.strip()
        if not t:
            return ""
        if re.match(r"^[a-z][a-z0-9+.-]*://", t, re.I) or t.startswith(("about:", "file:", "data:")):
            return t
        if t.startswith("localhost") or re.match(r"^\d+\.\d+\.\d+\.\d+(:\d+)?", t):
            return "http://" + t
        if " " not in t and DOMAIN.match(t):
            return "https://" + t
        return "https://www.google.com/search?q=" + urllib.parse.quote_plus(t)

    @pyqtSlot(str, str)
    def visit(self, url, title):
        if not url.startswith("http") or url.startswith("https://orbe.nova"):
            return
        self.ensureIcon(url)
        key = url.split("#")[0]
        h = self._history.get(key) or {"title": "", "n": 0, "t": 0}
        h["n"] += 1
        h["t"] = int(time.time())
        if title:
            h["title"] = title[:200]
        self._history[key] = h
        self._histDirty = True

    @pyqtSlot(str, str)
    def setTitle(self, url, title):
        key = url.split("#")[0]
        if key in self._history and title:
            self._history[key]["title"] = title[:200]
            self._histDirty = True

    def _flushHistory(self):
        if not self._histDirty:
            return
        if len(self._history) > 4000:
            keep = sorted(self._history.items(), key=lambda kv: kv[1]["t"], reverse=True)[:3000]
            self._history = dict(keep)
        jsave(HISTORY, self._history)
        self._histDirty = False

    @pyqtSlot(str, result="QVariantList")
    def suggest(self, text):
        t = text.strip().lower()
        if not t:
            return []
        out = []
        now = time.time()
        for url, h in self._history.items():
            hay = (url + " " + h.get("title", "")).lower()
            if t in hay:
                score = h["n"] * 2 + (10 if url.lower().split("//")[-1].startswith(t) else 0) - (now - h["t"]) / 86400 / 7
                out.append((score, url, h.get("title", "")))
        out.sort(reverse=True)
        return [{"kind": "historico", "url": u, "title": ti or u} for _, u, ti in out[:6]]

    @pyqtSlot()
    def clearHistory(self):
        self._history = {}
        self._histDirty = True
        self._flushHistory()
        self.toast.emit("Histórico apagado")

    # ------------------------------------------------------------ downloads
    @pyqtSlot(str, str)
    def downloaded(self, name, folder):
        path = os.path.join(folder, name)
        subprocess.Popen(["notify-send", "-a", "Orbe Navegador", "-i", APP_ICON, "Download concluído", name],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.toast.emit("Baixado: " + name)

    @pyqtSlot(str)
    def openPath(self, path):
        subprocess.Popen(["xdg-open", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # ------------------------------------------------------------ nova aba
    def _topSites(self):
        top = sorted(self._history.items(), key=lambda kv: kv[1]["n"], reverse=True)
        seen, tops = set(), []
        for url, hh in top:
            host = self._host(url)
            if host and host not in seen and "google.com/search" not in url:
                seen.add(host)
                tops.append((url, hh.get("title") or host, host))
            if len(tops) >= 5:
                break
        return tops

    @pyqtSlot(bool, result=str)
    def newTabHtml(self, light=False):
        t = self._theme
        now = datetime.now()
        h = now.hour
        greet = "Bom dia" if 5 <= h < 12 else "Boa tarde" if h < 18 else "Boa noite"
        dias = ["segunda", "terça", "quarta", "quinta", "sexta", "sábado", "domingo"]
        meses = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
        date = f"{dias[now.weekday()]}, {now.day} de {meses[now.month - 1]}"
        w = jload(WEATHER, {})
        if w.get("temp") is not None and time.time() - w.get("time", 0) < 6 * 3600:
            date += f" · {w['temp']}° {html.escape(str(w.get('desc', '')).lower())}"
        # agenda de hoje
        start = datetime.combine(now.date(), datetime.min.time()).timestamp() * 1000
        evs = [e for e in jload(CALENDAR, {}).get("events", []) if not e.get("allDay") and start <= e["start"] < start + 86400_000]
        evs.sort(key=lambda e: e["start"])
        nowms = time.time() * 1000
        ag = "".join(
            f'<div class="ev{" past" if e["end"] < nowms else ""}"><i></i><div><b>{html.escape(e.get("title", ""))}</b>'
            f'<span>{datetime.fromtimestamp(e["start"] / 1000).strftime("%H:%M")}'
            f'{" · " + html.escape(e["location"][:40]) if e.get("location") else ""}</span></div></div>'
            for e in evs[:5]) or '<div class="empty">Nada na agenda hoje</div>'
        # esperando você
        cor = jload(CORREIO, {})
        con = jload(CONVERSAS, {})
        wait = []
        if "pessoas" in cor:
            n = cor["pessoas"]
            wait.append(("Correio", f"{n} pessoa{'s' if n != 1 else ''}" if n else "em dia"))
        if "unread" in con:
            n = con["unread"]
            wait.append(("Conversas", f"{n} não lida{'s' if n != 1 else ''}" if n else "em dia"))
        wt = "".join(f'<div class="row"><span>{a}</span><b>{b}</b></div>' for a, b in wait) or '<div class="empty">Abra o Correio e o Conversas para ver aqui</div>'
        # mais visitados
        tops = self._topSites()
        def fav(ho):
            d = self._iconData(ho)
            return f'<img class="fv" src="{d}" alt="">' if d else '<i class="fv"></i>'
        mv = "".join(f'<a class="row" href="{html.escape(u)}"><span>{fav(ho)}{html.escape(ti[:38])}</span><em>{html.escape(ho)}</em></a>' for u, ti, ho in tops) \
            or '<div class="empty">Os sites que você mais usa aparecem aqui</div>'
        def pinIc(p):
            d = self._iconData(self._host(p["url"]))
            if d:
                return f'<span class="ic img"><img src="{d}" alt=""></span>'
            return f'<span class="ic" style="background:{p["color"]}">{html.escape(p["name"][:1])}</span>'
        pins = "".join(
            f'<a class="pin" href="{html.escape(p["url"])}">{pinIc(p)}<span class="nm">{html.escape(p["name"])}</span></a>'
            for p in self.cfg["pins"][:8])
        clock = now.strftime("%H:%M")
        return f"""<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Nova aba</title>
<style>
:root {{ color-scheme: dark; }}
* {{ box-sizing: border-box; }}
html, body {{ margin: 0; height: 100%; background: transparent; color: #f2f2f2; font: 14px/1.45 Inter, Geist, sans-serif; }}
.wrap {{ min-height: 100%; display: flex; flex-direction: column; align-items: center; padding: 9vh 6vw 4vh; }}
.date {{ color: #e0e0e0; font-size: 15px; }}
.clock {{ font-size: 104px; font-weight: 250; letter-spacing: -0.04em; line-height: 1; margin-top: 10px; }}
.hi {{ font-size: 22px; font-weight: 600; margin-top: 10px; }}
form {{ margin-top: 32px; width: min(640px, 90%); }}
form input {{ width: 100%; height: 54px; border-radius: 27px; border: 1px solid rgba(255,255,255,.14); background: rgba(0,0,0,.38); color: #fff; font: 16px Inter, sans-serif; padding: 0 24px; outline: none; }}
form input:focus {{ border-color: rgba(255,255,255,.35); background: rgba(0,0,0,.5); }}
.brieflink {{ margin-top: 10px; font-size: 13px; color: inherit; opacity: .7; text-decoration: none; border: 1px solid currentColor; border-radius: 14px; padding: 4px 12px; }}
.brieflink:hover {{ opacity: 1; }}
.pins {{ display: flex; gap: 18px; margin-top: 30px; flex-wrap: wrap; justify-content: center; }}
.pin {{ display: flex; flex-direction: column; align-items: center; gap: 8px; width: 78px; text-decoration: none; color: #e0e0e0; font-size: 12px; }}
.pin .ic {{ width: 56px; height: 56px; border-radius: 18px; display: flex; align-items: center; justify-content: center; color: #fff; font-weight: 700; font-size: 20px; box-shadow: inset 0 0 0 1px rgba(255,255,255,.15); }}
.pin .ic.img {{ background: rgba(255,255,255,.10); backdrop-filter: blur(6px); }}
.pin .ic.img img {{ width: 30px; height: 30px; border-radius: 7px; }}
.pin:hover .ic {{ transform: translateY(-2px); transition: transform .15s; }}
.cards {{ margin-top: auto; padding-top: 40px; width: 100%; max-width: 1180px; display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 16px; }}
@media (max-width: 900px) {{ .cards {{ grid-template-columns: 1fr; }} }}
.card {{ border-radius: 20px; background: rgba(0,0,0,.38); border: 1px solid rgba(255,255,255,.08); padding: 18px; }}
.card h2 {{ margin: 0 0 12px; font-size: 11px; font-weight: 600; letter-spacing: .14em; color: #c2c2c2; text-transform: uppercase; }}
.ev {{ display: flex; gap: 10px; align-items: center; margin-top: 10px; }}
.ev i {{ width: 4px; height: 30px; border-radius: 2px; background: {t.get('blue', '#0a84ff')}; flex: none; }}
.ev b {{ display: block; font-weight: 600; }} .ev span {{ font-size: 12px; color: #c2c2c2; }}
.ev.past {{ opacity: .45; }}
.row {{ display: flex; justify-content: space-between; gap: 10px; padding: 7px 0; color: #f2f2f2; text-decoration: none; }}
.row span {{ display: flex; align-items: center; gap: 10px; min-width: 0; }}
.fv {{ width: 16px; height: 16px; border-radius: 4px; flex: none; background: rgba(255,255,255,.12); }}
.row b {{ font-weight: 600; }} .row em {{ font-style: normal; color: #a3a3a3; font-size: 12px; }}
a.row:hover span {{ text-decoration: underline; }}
.empty {{ color: #a3a3a3; font-size: 13px; }}
</style>{LIGHT if light else ""}</head><body><div class="wrap">
<div class="date">{date}</div>
<div class="clock" id="clock">{clock}</div>
<div class="hi">{greet}, Tiago</div>
<a class="brieflink" href="https://orbe.nova/brief">☀ Brief de hoje</a>
<form action="https://www.google.com/search" method="get"><input name="q" placeholder="Buscar no Google ou digitar endereço" autocomplete="off"></form>
<div class="pins">{pins}</div>
<div class="cards">
<div class="card"><h2>Agenda de hoje</h2>{ag}</div>
<div class="card"><h2>Esperando você</h2>{wt}</div>
<div class="card"><h2>Mais visitados</h2>{mv}</div>
</div></div>
<script>
setInterval(() => {{ const d = new Date(); document.getElementById('clock').textContent = String(d.getHours()).padStart(2,'0') + ':' + String(d.getMinutes()).padStart(2,'0'); }}, 5000);
document.querySelector('form').addEventListener('submit', e => {{
  const v = e.target.q.value.trim();
  if (/^[^\\s]+\\.[a-z]{{2,}}(\\/.*)?$/i.test(v)) {{ e.preventDefault(); location.href = (/^https?:/.test(v) ? '' : 'https://') + v; }}
}});
</script></body></html>"""


def main():
    url_arg = next((a for a in sys.argv[1:] if not a.startswith("--")), "")
    sock = QLocalSocket()
    sock.connectToServer(SOCKET)
    if sock.waitForConnected(300):
        sock.write(("open " + url_arg).encode())
        sock.waitForBytesWritten(300)
        return 0

    flags = os.environ.get("QTWEBENGINE_CHROMIUM_FLAGS", "")
    os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = (flags + " --blink-settings=preferredColorScheme=0").strip()
    QtWebEngineQuick.initialize()
    app = QApplication(sys.argv)
    app.setApplicationName("orbe-navegador")
    app.setDesktopFileName("orbe-navegador")
    app.setWindowIcon(QIcon.fromTheme(APP_ICON))
    try:
        app.styleHints().setColorScheme(Qt.ColorScheme.Dark)
    except AttributeError:
        pass
    QQuickWindow.setDefaultAlphaBuffer(True)   # vidro fosco

    backend = Backend()
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    engine.rootContext().setContextProperty("startUrl", url_arg)
    engine.load(QUrl.fromLocalFile(os.path.join(HERE, "Main.qml")))
    if not engine.rootObjects():
        return 1
    win = engine.rootObjects()[0]

    mouseFilter = MouseNavFilter(backend)
    app.installEventFilter(mouseFilter)
    server = QLocalServer()
    QLocalServer.removeServer(SOCKET)
    server.listen(SOCKET)

    def incoming():
        c = server.nextPendingConnection()
        c.waitForReadyRead(300)
        msg = bytes(c.readAll()).decode(errors="ignore")
        c.disconnectFromServer()
        url = msg[5:].strip() if msg.startswith("open ") else ""
        if url:
            backend.openRequested.emit(url)   # a interface decide: janela rápida, espaço da regra ou aba
        else:
            win.setProperty("visible", True)
            win.raise_()
            win.requestActivate()
    server.newConnection.connect(incoming)
    app.aboutToQuit.connect(backend._flushHistory)
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
