#!/usr/bin/env python3
"""Orbe Conversas: WhatsApp, Telegram, Gmail… numa janela só (estilo Ferdium).

Cada serviço tem a sua própria sessão (dá para ter duas contas de WhatsApp),
fica aberto em segundo plano para as notificações chegarem e mostra quantas
mensagens não lidas tem. Interface em Main.qml; aqui ficam a lista de serviços,
as notificações, o ícone na bandeja e a janela única.

    orbe-conversas            abre (ou traz para a frente se já estiver aberto)
    orbe-conversas --hidden   começa escondido (no login), só na bandeja

Serviços: ~/.config/orbe/conversas.json · sessões: ~/.local/share/orbe-conversas
"""
import json
import os
import subprocess
import sys
import threading
import time

from PyQt6.QtCore import QObject, QUrl, pyqtSignal, pyqtSlot, pyqtProperty, QTimer, Qt
from PyQt6.QtGui import QIcon, QAction, QCursor
from PyQt6.QtCore import QPointF
from PyQt6.QtNetwork import QLocalServer, QLocalSocket
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuick import QQuickWindow
from PyQt6.QtWebEngineQuick import QtWebEngineQuick
from PyQt6.QtCore import QMimeDatabase, QProcess
from PyQt6.QtWidgets import QApplication, QMenu, QSystemTrayIcon, QFileDialog

HERE = os.path.dirname(os.path.abspath(__file__))
HOME = os.path.expanduser("~")
CONFIG = os.path.join(HOME, ".config/orbe/conversas.json")
PREFS = os.path.join(HOME, ".config/orbe/conversas-prefs.json")   # som ligado/desligado
THEMES = os.path.join(HOME, ".config/quickshell/services/themes.json")
STATE = os.path.join(HOME, ".local/state/orbe")
SOCKET = "orbe-conversas"
APP_ICON = "orbe-conversas"
MEM_LIMIT_MB = 1200    # acima disso (e escondido há HIDDEN_FOR s), reinicia em silêncio
HIDDEN_FOR = 10 * 60

# Começo: o que você tinha no Ferdium (2 WhatsApp + Telegram)
DEFAULT = [
    {"id": "whatsapp-1", "name": "WhatsApp", "url": "https://web.whatsapp.com/"},
    {"id": "whatsapp-2", "name": "WhatsApp 2", "url": "https://web.whatsapp.com/"},
    {"id": "telegram", "name": "Telegram", "url": "https://web.telegram.org/k/"},
]

# Catálogo do "+" (o ícone vem do próprio site)
CATALOG = [
    {"name": "WhatsApp", "url": "https://web.whatsapp.com/"},
    {"name": "Telegram", "url": "https://web.telegram.org/k/"},
    {"name": "Gmail", "url": "https://mail.google.com/"},
    {"name": "Google Agenda", "url": "https://calendar.google.com/"},
    {"name": "Google Sala de Aula", "url": "https://classroom.google.com/"},
    {"name": "Google Meet", "url": "https://meet.google.com/"},
    {"name": "Google Drive", "url": "https://drive.google.com/"},
    {"name": "Instagram", "url": "https://www.instagram.com/direct/inbox/"},
    {"name": "Messenger", "url": "https://www.messenger.com/"},
    {"name": "Discord", "url": "https://discord.com/app"},
    {"name": "Slack", "url": "https://app.slack.com/client"},
    {"name": "Microsoft Teams", "url": "https://teams.microsoft.com/"},
    {"name": "Outlook", "url": "https://outlook.live.com/mail/"},
    {"name": "LinkedIn", "url": "https://www.linkedin.com/messaging/"},
    {"name": "ChatGPT", "url": "https://chatgpt.com/"},
    {"name": "Claude", "url": "https://claude.ai/"},
    {"name": "Notion", "url": "https://www.notion.so/"},
    {"name": "Trello", "url": "https://trello.com/"},
    {"name": "YouTube Music", "url": "https://music.youtube.com/"},
    {"name": "Spotify", "url": "https://open.spotify.com/"},
]

# O WhatsApp Web recusa navegadores que ele não conhece: se apresenta como Chrome
def _versao_chrome():
    """Versão do Google Chrome instalado (o WhatsApp só libera chamadas para
    Chrome recente; o motor do Qt é mais antigo e se apresentaria como velho)."""
    import re, subprocess
    try:
        out = subprocess.run(["google-chrome-stable", "--version"], capture_output=True, text=True, timeout=5).stdout
        m = re.search(r"(\d+\.\d+\.\d+\.\d+)", out)
        if m:
            return m[1]
    except Exception:
        pass
    return "157.0.8103.78"


CHROME_VERSAO = _versao_chrome()
USER_AGENT = ("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) "
              f"Chrome/{CHROME_VERSAO.split('.')[0]}.0.0.0 Safari/537.36")


def lang_pt():
    return os.environ.get("LANG", "").startswith("pt")


LOOK = os.path.join(HOME, ".cache/orbe/look.json")


def apply_look(t):
    """Destaque escolhido na casca (Ajustes › Aparência) por cima do tema."""
    try:
        lk = json.load(open(LOOK))
        t = dict(t)
        if lk.get("accent") and not lk.get("mono"):
            t["accent"] = lk["accent"]
        t["uiFont"] = lk.get("uiFont") or ""
    except Exception:
        pass
    return t


def load_theme():
    """Cores do tema do Orbe em uso (as mesmas da ilha)."""
    try:
        data = json.load(open(THEMES))
        tid = "noir"
        sdir = os.path.join(HOME, ".local/state/quickshell/by-shell")
        for d in os.listdir(sdir):
            p = os.path.join(sdir, d, "prefs.json")
            if os.path.exists(p):
                tid = json.load(open(p)).get("theme", tid)
                break
        return apply_look(data["themes"].get(tid) or data["themes"]["noir"])
    except Exception:
        return {"bg": "#000000", "s0": "#0d0d0d", "s1": "#121212", "s2": "#1c1c1e", "s3": "#262626", "s4": "#2c2c2e",
                "s5": "#3a3a3c", "fg": "#ffffff", "fgSoft": "#c7c7c7", "fgDim": "#8a8a8a", "fgFaint": "#6b6b6b",
                "accent": "#ffffff", "red": "#ff453a", "green": "#30d158"}


class Backend(QObject):
    servicesChanged = pyqtSignal()
    soundChanged = pyqtSignal()
    quietChanged = pyqtSignal()             # modo de foco da casca (Aula, Trabalho…) ligado/desligado
    showRequested = pyqtSignal(str)        # id do serviço ("" = só mostrar)
    themeChanged = pyqtSignal()

    def __init__(self):
        super().__init__()
        self._services = self._load()
        self._theme = load_theme()
        self._unread = {}
        self._prefs = self._loadPrefs()
        self.tray = None
        # Tema muda (Super + T): relê as cores
        # Em aula (ou qualquer modo de foco da casca), o som das próprias páginas
        # (o "plim" do WhatsApp Web) fica mudo; as notificações seguem para a central
        self._quiet = False
        self._quietTimer = QTimer(self, interval=5000, timeout=self._checkQuiet)
        self._quietTimer.start()
        self._checkQuiet()
        self._themeTimer = QTimer(self, interval=4000, timeout=self._checkTheme)
        self._themeTimer.start()

    # ---------- Serviços ----------
    def _load(self):
        try:
            s = json.load(open(CONFIG))
            if isinstance(s, list) and s:
                return s
        except Exception:
            pass
        return list(DEFAULT)

    def _save(self):
        os.makedirs(os.path.dirname(CONFIG), exist_ok=True)
        tmp = CONFIG + ".tmp"
        json.dump(self._services, open(tmp, "w"), ensure_ascii=False, indent=1)
        os.replace(tmp, CONFIG)
        self.servicesChanged.emit()

    # ---------- Escolher arquivos (anexos) ----------
    # Abre o Orbe Arquivos no modo "escolher" (orbe-escolher), com vários de
    # uma vez. Se o shell não responder, cai no seletor do Qt.
    filesPicked = pyqtSignal(int, "QStringList")
    PICKER = os.path.join(HOME, ".config/hypr/scripts/orbe-escolher")

    def _globs(self, accept):
        globs, db = [], QMimeDatabase()
        for a in accept or []:
            a = a.strip().lower()
            if a.startswith("."):
                globs.append("*" + a)
            elif a.endswith("/*"):
                pre = a[:-1]
                for m in db.allMimeTypes():
                    if m.name().startswith(pre):
                        globs += m.globPatterns()
            elif a:
                m = db.mimeTypeForName(a)
                if m.isValid():
                    globs += m.globPatterns()
        return list(dict.fromkeys(g.lower() for g in globs))

    def _startDir(self):
        d = self._prefs.get("lastDir") or os.path.join(HOME, "Pictures")
        return d if os.path.isdir(d) else HOME

    def _remember(self, files, mode):
        if not files:
            return
        self._prefs["lastDir"] = files[0] if mode == 2 else os.path.dirname(files[0])
        os.makedirs(os.path.dirname(PREFS), exist_ok=True)
        tmp = PREFS + ".tmp"
        json.dump(self._prefs, open(tmp, "w"), indent=1)
        os.replace(tmp, PREFS)

    @pyqtSlot(int, int, "QStringList", str)
    def pickFilesAsync(self, rid, mode, accept, defaultName):
        globs = self._globs(accept)
        if mode in (0, 1) and os.access(self.PICKER, os.X_OK):
            args = ["--start", self._startDir(), "--title", "Orbe Messages", "--globs", ",".join(globs)]
            if mode == 1:
                args.insert(0, "--multiple")
            proc = QProcess(self)

            def done(code, _status):
                out = bytes(proc.readAllStandardOutput()).decode("utf-8", "replace")
                proc.deleteLater()
                if code == 0:
                    files = [l for l in out.splitlines() if l]
                    self._remember(files, mode)
                    self.filesPicked.emit(rid, files)
                elif code == 1:
                    self.filesPicked.emit(rid, [])
                else:
                    self.filesPicked.emit(rid, self._qtPick(mode, globs, defaultName))
            proc.finished.connect(done)
            proc.start(self.PICKER, args)
            return
        self.filesPicked.emit(rid, self._qtPick(mode, globs, defaultName))

    def _qtPick(self, mode, globs, defaultName):
        pt = lang_pt()
        start = self._startDir()
        everything = "Todos os arquivos (*)" if pt else "All files (*)"
        filt = everything
        if globs:
            filt = ("Arquivos aceitos (%s);;" if pt else "Accepted files (%s);;") % " ".join(globs) + everything
        if mode == 1:
            files, _ = QFileDialog.getOpenFileNames(None, "Escolher arquivos" if pt else "Choose files", start, filt)
        elif mode == 2:
            d = QFileDialog.getExistingDirectory(None, "Escolher pasta" if pt else "Choose folder", start)
            files = [d] if d else []
        elif mode == 3:
            f, _ = QFileDialog.getSaveFileName(None, "Salvar" if pt else "Save", os.path.join(start, defaultName or ""), everything)
            files = [f] if f else []
        else:
            f, _ = QFileDialog.getOpenFileName(None, "Escolher arquivo" if pt else "Choose file", start, filt)
            files = [f] if f else []
        self._remember(files, mode)
        return files

    # ---------- Som das notificações (todos os serviços) ----------
    def _loadPrefs(self):
        try:
            p = json.load(open(PREFS))
            if isinstance(p, dict):
                return p
        except Exception:
            pass
        return {}

    def _checkQuiet(self):
        q = False
        try:
            sdir = os.path.join(HOME, ".local/state/quickshell/by-shell")
            fs = [os.path.join(sdir, d, "focus.json") for d in os.listdir(sdir)]
            fs = [p for p in fs if os.path.exists(p)]
            if fs:
                p = max(fs, key=os.path.getmtime)
                q = json.load(open(p)).get("mode", "off") not in ("off", "", None)
        except Exception:
            q = False
        if q != self._quiet:
            self._quiet = q
            self.quietChanged.emit()

    @pyqtProperty(bool, notify=quietChanged)
    def quiet(self):
        return self._quiet

    @pyqtProperty(bool, notify=soundChanged)
    def soundOn(self):
        return self._prefs.get("sound", True)

    # Posição do mouse na tela (a dica das páginas aparece junto do cursor)
    @pyqtSlot(result=QPointF)
    def cursorPos(self):
        return QPointF(QCursor.pos())

    @pyqtSlot(bool)
    def setSoundOn(self, on):
        self._prefs["sound"] = on
        os.makedirs(os.path.dirname(PREFS), exist_ok=True)
        tmp = PREFS + ".tmp"
        json.dump(self._prefs, open(tmp, "w"), indent=1)
        os.replace(tmp, PREFS)
        self.soundChanged.emit()

    # ---------- Zoom das páginas (todos os serviços) ----------
    zoomChanged = pyqtSignal()

    @pyqtProperty(float, notify=zoomChanged)
    def zoom(self):
        return float(self._prefs.get("zoom", 0.8))

    @pyqtSlot(float)
    def setZoom(self, z):
        z = round(max(0.5, min(1.5, z)), 2)
        if z == self.zoom:
            return
        self._prefs["zoom"] = z
        os.makedirs(os.path.dirname(PREFS), exist_ok=True)
        tmp = PREFS + ".tmp"
        json.dump(self._prefs, open(tmp, "w"), indent=1)
        os.replace(tmp, PREFS)
        self.zoomChanged.emit()

    @pyqtProperty("QVariantList", notify=servicesChanged)
    def services(self):
        return self._services

    @pyqtProperty("QVariantList", constant=True)
    def catalog(self):
        return CATALOG

    @pyqtSlot(str, str)
    def addService(self, name, url):
        url = url.strip()
        if not url:
            return
        if "://" not in url:
            url = "https://" + url
        base = "".join(c for c in name.lower() if c.isalnum()) or "site"
        sid, n = base, 2
        ids = {s["id"] for s in self._services}
        while sid in ids:
            sid, n = f"{base}-{n}", n + 1
        # Segunda conta do mesmo serviço ganha número no nome
        same = [s for s in self._services if s["url"] == url]
        if same and name == same[0]["name"].split(" ")[0]:
            name = f"{name} {len(same) + 1}"
        self._services.append({"id": sid, "name": name, "url": url})
        self._save()

    @pyqtSlot(str)
    def removeService(self, sid):
        self._services = [s for s in self._services if s["id"] != sid]
        self._unread.pop(sid, None)
        self._save()
        self._updateTray()

    @pyqtSlot(str, str)
    def renameService(self, sid, name):
        for s in self._services:
            if s["id"] == sid and name.strip():
                s["name"] = name.strip()
        self._save()

    @pyqtSlot(str, bool)
    def setMuted(self, sid, muted):
        for s in self._services:
            if s["id"] == sid:
                s["muted"] = muted
        self._save()

    @pyqtSlot(str, bool)
    def setSilent(self, sid, silent):
        """Só o som: as notificações continuam aparecendo, sem tocar nada."""
        for s in self._services:
            if s["id"] == sid:
                s["silent"] = silent
        self._save()

    @pyqtSlot(str, str)
    def setColor(self, sid, color):
        """Cor da aba ("" = a cor da marca do site)."""
        for s in self._services:
            if s["id"] == sid:
                if color:
                    s["color"] = color
                else:
                    s.pop("color", None)
        self._save()

    @pyqtSlot(int, int)
    def move(self, frm, to):
        if 0 <= frm < len(self._services) and 0 <= to < len(self._services):
            self._services.insert(to, self._services.pop(frm))
            self._save()

    # ---------- Não lidas (bandeja e ilha) ----------
    @pyqtSlot(str, int)
    def setUnread(self, sid, n):
        if self._unread.get(sid, 0) == n:
            return
        self._unread[sid] = n
        self._updateTray()

    def _updateTray(self):
        total = sum(self._unread.values())
        os.makedirs(STATE, exist_ok=True)
        try:
            json.dump({"unread": total}, open(os.path.join(STATE, "conversas.json"), "w"))
        except OSError:
            pass
        if self.tray:
            pt = lang_pt()
            self.tray.setToolTip(("Orbe Conversas" if pt else "Orbe Messages")
                                 + (f" · {total} " + ("não lidas" if pt else "unread") if total else ""))

    # ---------- Notificações (aparecem na ilha) ----------
    @pyqtSlot(str, str, str, str, bool)
    def notify(self, sid, service, title, body, sound):
        def run():
            cmd = ["notify-send", "-a", service, "-i", APP_ICON, "-A", "default=" + ("Abrir" if lang_pt() else "Open"),
                   title or service, body or ""]
            if not sound:   # sem o "plim" do Orbe (Notifs.qml respeita suppress-sound)
                cmd[1:1] = ["-h", "boolean:suppress-sound:true"]
            try:
                r = subprocess.run(cmd, capture_output=True, text=True, timeout=600)
                if r.stdout.strip() == "default":
                    self.showRequested.emit(sid)
            except Exception:
                pass
        threading.Thread(target=run, daemon=True).start()

    @pyqtSlot(str)
    def openExternal(self, url):
        subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    @pyqtSlot(str)
    def chromeApp(self, url):
        """Abre o serviço como app do Chrome (janela própria, com a conta Google do Chrome)."""
        for b in ("google-chrome-stable", "google-chrome", "chromium"):
            if subprocess.run(["which", b], capture_output=True).returncode == 0:
                subprocess.Popen([b, "--app=" + url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                return
        self.openExternal(url)

    @pyqtSlot(str, str)
    def downloaded(self, name, path):
        # Abre o arquivo baixado no app padrão (foto, PDF, documento…), como o WhatsApp Desktop faz
        self.openExternal(os.path.join(path, name))
        subprocess.Popen(["notify-send", "-a", "Orbe Conversas", "-i", "folder-download",
                          "Download concluído" if lang_pt() else "Download finished", name],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    @pyqtProperty(str, constant=True)
    def downloadDir(self):
        try:
            return subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True).stdout.strip() \
                or os.path.join(HOME, "Downloads")
        except Exception:
            return os.path.join(HOME, "Downloads")

    @pyqtProperty(str, constant=True)
    def userAgent(self):
        return USER_AGENT

    @pyqtProperty(str, constant=True)
    def chromeVersion(self):
        return CHROME_VERSAO

    @pyqtProperty(bool, constant=True)
    def pt(self):
        return lang_pt()

    # ---------- Tema ----------
    @pyqtProperty("QVariantMap", notify=themeChanged)
    def theme(self):
        return self._theme

    def _checkTheme(self):
        t = load_theme()
        if t != self._theme:
            self._theme = t
            self.themeChanged.emit()


def main():
    hidden = "--hidden" in sys.argv

    # Já aberto? Pede para aparecer e sai
    sock = QLocalSocket()
    sock.connectToServer(SOCKET)
    if sock.waitForConnected(300):
        sock.write(b"hidden" if hidden else b"show")
        sock.waitForBytesWritten(300)
        return 0

    # Sites no modo escuro (prefers-color-scheme: dark), como o resto do Orbe
    flags = os.environ.get("QTWEBENGINE_CHROMIUM_FLAGS", "")
    os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = (flags + " --blink-settings=preferredColorScheme=0").strip()
    QtWebEngineQuick.initialize()
    app = QApplication(sys.argv)
    # Mesma fonte da casca (Ajustes › Fontes), se estiver instalada
    try:
        from PyQt6.QtGui import QFont, QFontDatabase
        _f = json.load(open(LOOK)).get("uiFont")
        if _f and _f in QFontDatabase.families():
            app.setFont(QFont(_f, app.font().pointSize()))
    except Exception:
        pass
    # Sem "organização": as sessões ficam em ~/.local/share/orbe-conversas (fora do
    # backup do GitHub — têm os logins)
    app.setApplicationName("orbe-conversas")
    app.setDesktopFileName("orbe-conversas")
    app.setWindowIcon(QIcon.fromTheme(APP_ICON))
    app.setQuitOnLastWindowClosed(False)   # fechar a janela só esconde (as notificações continuam)
    try:
        app.styleHints().setColorScheme(Qt.ColorScheme.Dark)
    except AttributeError:
        pass

    QQuickWindow.setDefaultAlphaBuffer(True)   # fundo translúcido (vidro fosco)
    backend = Backend()
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    engine.rootContext().setContextProperty("startHidden", hidden)
    engine.load(QUrl.fromLocalFile(os.path.join(HERE, "Main.qml")))
    if not engine.rootObjects():
        return 1
    win = engine.rootObjects()[0]

    def show(sid=""):
        win.setProperty("visible", True)
        win.raise_()
        win.requestActivate()
        if sid:
            win.selectService(sid)
    backend.showRequested.connect(show)

    # Janela única
    server = QLocalServer()
    QLocalServer.removeServer(SOCKET)
    server.listen(SOCKET)

    def incoming():
        c = server.nextPendingConnection()
        c.waitForReadyRead(300)
        if bytes(c.readAll()) != b"hidden":
            show()
        c.disconnectFromServer()
    server.newConnection.connect(incoming)

    # Bandeja (aparece na barra do Orbe)
    if QSystemTrayIcon.isSystemTrayAvailable():
        tray = QSystemTrayIcon(QIcon.fromTheme(APP_ICON), app)
        menu = QMenu()
        pt = lang_pt()
        a_open = QAction("Abrir" if pt else "Open", menu)
        a_open.triggered.connect(lambda: show())
        a_sound = QAction("Som das notificações" if pt else "Notification sounds", menu)
        a_sound.setCheckable(True)
        a_sound.setChecked(backend.soundOn)
        a_sound.toggled.connect(backend.setSoundOn)
        backend.soundChanged.connect(lambda: a_sound.setChecked(backend.soundOn))
        a_quit = QAction("Sair" if pt else "Quit", menu)
        a_quit.triggered.connect(app.quit)
        menu.addAction(a_open)
        menu.addAction(a_sound)
        menu.addAction(a_quit)
        tray.setContextMenu(menu)
        tray.activated.connect(lambda reason: show() if reason == QSystemTrayIcon.ActivationReason.Trigger else None)
        tray.show()
        backend.tray = tray
        backend._updateTray()

    # Reciclagem: o processo principal do motor (Chromium) vai acumulando memória
    # com as horas (de ~300 MB para mais de 2 GB). Se passou do limite e a janela
    # está escondida há um tempo, reinicia escondido; as sessões ficam salvas e
    # as notificações voltam em segundos.
    hiddenSince = [None if win.property("visible") else time.monotonic()]
    win.visibleChanged.connect(lambda v: hiddenSince.__setitem__(0, None if v else time.monotonic()))
    restart = [False]

    def rss_mb():
        try:
            for line in open("/proc/self/status"):
                if line.startswith("VmRSS:"):
                    return int(line.split()[1]) // 1024
        except OSError:
            pass
        return 0

    def check_memory():
        h = hiddenSince[0]
        if h is not None and time.monotonic() - h >= HIDDEN_FOR and rss_mb() >= MEM_LIMIT_MB:
            restart[0] = True
            app.quit()
    memTimer = QTimer(app, interval=5 * 60 * 1000, timeout=check_memory)
    memTimer.start()

    code = app.exec()
    if restart[0]:
        server.close()
        # Instância nova e independente (um exec aqui deixaria zumbis do motor)
        subprocess.Popen(["sh", "-c", 'sleep 2; exec "$0" "$1" --hidden', sys.executable, os.path.abspath(__file__)],
                         start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return code


if __name__ == "__main__":
    sys.exit(main())
