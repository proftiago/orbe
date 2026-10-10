"""Base dos apps de escritório do Orbe (Texto, Slides, Planilhas).

Cada app é uma janela PyQt6 com a interface em HTML (QWebEngineView) e um
objeto "backend" exposto ao JavaScript pelo QWebChannel. Esta base cuida do
que é igual nos três:

- uma instância só por app: abrir outro arquivo cria outra janela no mesmo
  processo (rápido, como o Word);
- o tema do Orbe (cores de ~/.cache/orbe-theme.last + themes.json), avisando a
  página quando muda;
- diálogos de abrir/salvar, PDF, impressão, imagens e arquivos recentes;
- recuperação: o que não foi salvo fica em ~/.local/state/orbe/<app>/recuperar.
"""
import base64
import json
import mimetypes
import os
import subprocess
import sys
import time

from PyQt6.QtCore import QMarginsF, QObject, QTimer, QUrl, Qt, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QFontDatabase, QIcon, QPageLayout, QPageSize
from PyQt6.QtNetwork import QLocalServer, QLocalSocket
from PyQt6.QtPrintSupport import QPrintDialog, QPrinter
from PyQt6.QtWebChannel import QWebChannel
from PyQt6.QtWebEngineCore import QWebEnginePage, QWebEngineProfile, QWebEngineSettings
from PyQt6.QtWebEngineWidgets import QWebEngineView
from PyQt6.QtWidgets import QApplication, QFileDialog, QMainWindow

HOME = os.path.expanduser("~")
COMMON = os.path.dirname(os.path.abspath(__file__))
THEMES = os.path.join(os.environ.get("QS_CONFIG_PATH") or os.path.join(HOME, ".config/quickshell"),
                      "services/themes.json")
THEME_LAST = os.path.join(HOME, ".cache/orbe-theme.last")

FALLBACK = {"bg": "#000000", "s0": "#0d0d0d", "s1": "#121212", "s2": "#1c1c1e", "s3": "#262626", "s4": "#2c2c2e",
            "s5": "#3a3a3c", "fg": "#ffffff", "fgSoft": "#c7c7c7", "fgDim": "#8a8a8a", "fgFaint": "#6b6b6b",
            "accent": "#ffffff", "accent2": "#8a8a8a", "red": "#ff453a", "orange": "#ff9f0a", "yellow": "#ffd60a",
            "green": "#30d158", "blue": "#0a84ff", "magenta": "#bf5af2", "cyan": "#64d2ff"}


def lang_pt():
    try:
        pref = open(os.path.join(HOME, ".config/orbe/lang")).read().strip()
        if pref:
            return pref == "pt"
    except OSError:
        pass
    return os.environ.get("LANG", "pt").startswith("pt")


def _lum(h):
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))
    f = lambda c: c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)


def load_theme():
    """Cores do tema atual do Orbe, com o destaque escolhido (acc/onAcc)."""
    tid, acc = "noir", None
    try:
        parts = open(THEME_LAST).read().split()
        tid = parts[0]
        acc = parts[1] if len(parts) > 1 else None
    except (OSError, IndexError):
        pass
    try:
        t = dict(json.load(open(THEMES))["themes"].get(tid) or FALLBACK)
    except Exception:
        t = dict(FALLBACK)
    for k, v in FALLBACK.items():
        t.setdefault(k, v)
    acc = (acc or t.get("accent") or "#ffffff").lower()
    if len(acc) == 9:
        acc = "#" + acc[-6:]
    t["acc"] = acc
    t["onAcc"] = "#000000" if _lum(acc) > 0.45 else "#ffffff"
    t["light"] = bool(t.get("light"))
    for k in ("wallColors", "wallMatch", "pair", "name"):
        t.pop(k, None)
    return t


def ui_fonts():
    skip = ("nerd", "symbols", "emoji", "powerline", "math", "standard symbols", "dingbats", "cursor", "material")
    out = []
    for f in QFontDatabase.families():
        low = f.lower()
        if any(s in low for s in skip) or f.startswith("."):
            continue
        out.append(f)
    return sorted(set(out), key=str.lower)


class Recent:
    def __init__(self, app_id):
        self.path = os.path.join(HOME, ".local/state/orbe", app_id, "recent.json")

    def list(self):
        try:
            items = json.load(open(self.path))
        except Exception:
            items = []
        return [i for i in items if os.path.exists(i.get("path", ""))][:30]

    def add(self, path):
        items = [i for i in self.list() if i["path"] != path]
        items.insert(0, {"path": path, "name": os.path.basename(path), "dir": os.path.dirname(path).replace(HOME, "~"),
                         "time": int(time.time())})
        self._write(items[:30])

    def remove(self, path):
        self._write([i for i in self.list() if i["path"] != path])

    def _write(self, items):
        os.makedirs(os.path.dirname(self.path), exist_ok=True)
        json.dump(items, open(self.path, "w"), ensure_ascii=False, indent=1)


class BaseBackend(QObject):
    """Ponte com o JavaScript. Cada janela tem a sua."""
    themeChanged = pyqtSignal(str)
    pdfDone = pyqtSignal(str, bool)
    closeRequested = pyqtSignal()
    openRequested = pyqtSignal(str)

    def __init__(self, app, window):
        super().__init__()
        self.app, self.win = app, window

    # ---------- informações ----------
    @pyqtSlot(result=str)
    def theme(self):
        return json.dumps(load_theme())

    @pyqtSlot(result=str)
    def fonts(self):
        return json.dumps(ui_fonts())

    @pyqtSlot(result=str)
    def recent(self):
        return json.dumps(self.app.recent.list(), ensure_ascii=False)

    @pyqtSlot(str)
    def recentRemove(self, path):
        self.app.recent.remove(path)

    @pyqtSlot(result=bool)
    def portuguese(self):
        return lang_pt()

    @pyqtSlot(result=str)
    def userName(self):
        try:
            import pwd
            g = pwd.getpwuid(os.getuid()).pw_gecos.split(",")[0].strip()
            return g or os.environ.get("USER", "")
        except Exception:
            return os.environ.get("USER", "")

    # ---------- janela ----------
    @pyqtSlot(str, bool)
    def setTitle(self, name, modified):
        self.win.setWindowTitle(("● " if modified else "") + name + " — " + self.app.title)
        self.win.modified = modified

    @pyqtSlot()
    def closeWindow(self):
        self.win.force_close = True
        self.win.close()

    @pyqtSlot(str)
    def newWindow(self, path):
        self.app.open_window(path or None)

    @pyqtSlot(str)
    def openExternal(self, url):
        subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    @pyqtSlot(str)
    def showInFolder(self, path):
        subprocess.Popen(["xdg-open", os.path.dirname(path) or HOME], stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL)

    # ---------- arquivos ----------
    def _dir(self):
        rec = self.app.recent.list()
        if rec:
            return os.path.dirname(rec[0]["path"])
        docs = os.path.join(HOME, "Documents")
        return docs if os.path.isdir(docs) else HOME

    @pyqtSlot(str, result=str)
    def openDialog(self, filters):
        path, _ = QFileDialog.getOpenFileName(self.win, "Abrir" if lang_pt() else "Open", self._dir(), filters)
        return path or ""

    @pyqtSlot(str, str, result=str)
    def saveDialog(self, suggested, filters):
        start = suggested if os.path.isabs(suggested) else os.path.join(self._dir(), suggested)
        path, chosen = QFileDialog.getSaveFileName(self.win, "Salvar como" if lang_pt() else "Save as", start, filters)
        if not path:
            return ""
        # Sem extensão: usa a do filtro escolhido
        if "." not in os.path.basename(path):
            import re
            m = re.search(r"\*(\.\w+)", chosen or "")
            if m:
                path += m.group(1)
        return path

    @pyqtSlot(result=str)
    def pickImage(self):
        path, _ = QFileDialog.getOpenFileName(self.win, "Imagem" if lang_pt() else "Image", os.path.join(HOME, "Pictures"),
                                              "Imagens (*.png *.jpg *.jpeg *.gif *.webp *.bmp *.svg)")
        return self.imageData(path) if path else ""

    @pyqtSlot(str, result=str)
    def imageData(self, path):
        try:
            mime = mimetypes.guess_type(path)[0] or "image/png"
            if mime == "image/webp" or mime == "image/bmp":
                # o Word não aceita webp/bmp: converte para PNG
                from PyQt6.QtCore import QBuffer, QByteArray, QIODevice
                from PyQt6.QtGui import QImage
                img = QImage(path)
                ba = QByteArray()
                buf = QBuffer(ba)
                buf.open(QIODevice.OpenModeFlag.WriteOnly)
                img.save(buf, "PNG")
                return "data:image/png;base64," + base64.b64encode(bytes(ba)).decode()
            return f"data:{mime};base64," + base64.b64encode(open(path, "rb").read()).decode()
        except OSError:
            return ""

    # ---------- PDF e impressão ----------
    @pyqtSlot(str, str, str)
    def printPdf(self, path, size, orientation):
        """Gera o PDF da página como ela sai na impressão (CSS @page manda nas margens)."""
        ps = {"A4": QPageSize.PageSizeId.A4, "Letter": QPageSize.PageSizeId.Letter,
              "Legal": QPageSize.PageSizeId.Legal}.get(size, QPageSize.PageSizeId.A4)
        orient = QPageLayout.Orientation.Landscape if orientation == "landscape" else QPageLayout.Orientation.Portrait
        layout = QPageLayout(QPageSize(ps), orient, QMarginsF(0, 0, 0, 0))
        page = self.win.view.page()

        def done(p, ok):
            try:
                page.pdfPrintingFinished.disconnect(done)
            except TypeError:
                pass
            self.pdfDone.emit(p, ok)
        page.pdfPrintingFinished.connect(done)
        page.printToPdf(path, layout)

    @pyqtSlot(str, str, result=bool)
    def printDocument(self, size, orientation):
        printer = QPrinter(QPrinter.PrinterMode.HighResolution)
        ps = {"A4": QPageSize.PageSizeId.A4, "Letter": QPageSize.PageSizeId.Letter,
              "Legal": QPageSize.PageSizeId.Legal}.get(size, QPageSize.PageSizeId.A4)
        printer.setPageSize(QPageSize(ps))
        printer.setPageOrientation(QPageLayout.Orientation.Landscape if orientation == "landscape"
                                   else QPageLayout.Orientation.Portrait)
        printer.setPageMargins(QMarginsF(0, 0, 0, 0), QPageLayout.Unit.Millimeter)
        dlg = QPrintDialog(printer, self.win)
        if dlg.exec() != QPrintDialog.DialogCode.Accepted:
            return False
        self.win._printer = printer          # precisa viver até terminar
        self.win.view.print(printer)
        return True

    @pyqtSlot(str)
    def openFile(self, path):
        subprocess.Popen(["xdg-open", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # ---------- recuperação ----------
    def _recover_dir(self):
        d = os.path.join(HOME, ".local/state/orbe", self.app.app_id, "recuperar")
        os.makedirs(d, exist_ok=True)
        return d

    @pyqtSlot(str, str)
    def autosave(self, key, payload):
        p = os.path.join(self._recover_dir(), key + ".json")
        tmp = p + ".tmp"
        with open(tmp, "w") as f:
            f.write(payload)
        os.replace(tmp, p)

    @pyqtSlot(str)
    def autosaveDrop(self, key):
        try:
            os.remove(os.path.join(self._recover_dir(), key + ".json"))
        except OSError:
            pass

    @pyqtSlot(result=str)
    def recovered(self):
        out = []
        d = self._recover_dir()
        live = {w.key for w in self.app.windows if getattr(w, "key", None)}
        for f in sorted(os.listdir(d)):
            key = f[:-5]
            if not f.endswith(".json") or key in live:
                continue
            try:
                data = json.load(open(os.path.join(d, f)))
                out.append({"key": key, "name": data.get("name", "?"), "time": int(os.path.getmtime(os.path.join(d, f)))})
            except Exception:
                pass
        return json.dumps(out, ensure_ascii=False)

    @pyqtSlot(str, result=str)
    def recoveredLoad(self, key):
        try:
            return open(os.path.join(self._recover_dir(), key + ".json")).read()
        except OSError:
            return ""

    @pyqtSlot(str)
    def setKey(self, key):
        self.win.key = key


class Page(QWebEnginePage):
    """Links clicados no documento abrem no navegador, não dentro do app."""
    def acceptNavigationRequest(self, url, nav_type, is_main):
        if nav_type == QWebEnginePage.NavigationType.NavigationTypeLinkClicked:
            subprocess.Popen(["xdg-open", url.toString()], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return False
        return super().acceptNavigationRequest(url, nav_type, is_main)

    def javaScriptConsoleMessage(self, level, msg, line, source):
        if os.environ.get("ORBE_OFFICE_DEBUG"):
            print(f"[js] {source}:{line} {msg}", file=sys.stderr)


class Window(QMainWindow):
    def __init__(self, app, path=None):
        super().__init__()
        self.app = app
        self.modified = False
        self.force_close = False
        self.key = None
        self.setWindowTitle(app.title)
        self.setWindowIcon(QIcon.fromTheme(app.icon))
        self.resize(1280, 860)
        self.view = QWebEngineView(self)
        self.view.setPage(Page(app.profile, self.view))
        s = self.view.settings()
        for attr in (QWebEngineSettings.WebAttribute.JavascriptCanAccessClipboard,
                     QWebEngineSettings.WebAttribute.JavascriptCanPaste,
                     QWebEngineSettings.WebAttribute.LocalContentCanAccessFileUrls,
                     QWebEngineSettings.WebAttribute.LocalContentCanAccessRemoteUrls):
            s.setAttribute(attr, True)
        self.view.page().setBackgroundColor(Qt.GlobalColor.transparent)
        self.backend = app.backend_cls(app, self)
        self.backend.start_path = path or ""
        self.channel = QWebChannel(self)
        self.channel.registerObject("backend", self.backend)
        self.view.page().setWebChannel(self.channel)
        self.view.load(QUrl.fromLocalFile(app.html))
        self.setCentralWidget(self.view)
        # Ctrl+roda / atalhos de zoom do navegador ficam com o app
        self.view.page().setZoomFactor(1.0)

    def closeEvent(self, ev):
        if self.modified and not self.force_close:
            ev.ignore()
            self.backend.closeRequested.emit()
            return
        if self.key:
            self.backend.autosaveDrop(self.key)
        if self in self.app.windows:
            self.app.windows.remove(self)
        ev.accept()


class OfficeApp:
    def __init__(self, app_id, title, icon, html, backend_cls):
        self.app_id, self.title, self.icon, self.html, self.backend_cls = app_id, title, icon, html, backend_cls
        self.windows = []
        self.recent = Recent(app_id)

    def _send_to_running(self, args):
        sock = QLocalSocket()
        sock.connectToServer("orbe-" + self.app_id)
        if not sock.waitForConnected(400):
            return False
        sock.write(json.dumps(args).encode())
        sock.flush()
        sock.waitForBytesWritten(1000)
        sock.disconnectFromServer()
        return True

    def run(self):
        args = [a if a.startswith("template:") else os.path.abspath(a) for a in sys.argv[1:] if not a.startswith("-")]
        os.environ.setdefault("QTWEBENGINE_CHROMIUM_FLAGS", "--enable-features=OverlayScrollbar")
        QApplication.setDesktopFileName("orbe-" + self.app_id)
        self.qapp = QApplication(sys.argv[:1])
        self.qapp.setApplicationName("orbe-" + self.app_id)
        self.qapp.setApplicationDisplayName(self.title)
        if self._send_to_running(args or [""]):
            return 0
        QLocalServer.removeServer("orbe-" + self.app_id)
        self.server = QLocalServer()
        self.server.newConnection.connect(self._incoming)
        self.server.listen("orbe-" + self.app_id)

        self.profile = QWebEngineProfile("orbe-" + self.app_id)
        self.profile.setSpellCheckEnabled(True)
        dicts = [d for d in ("pt_BR", "en_US") if os.path.exists(
            os.path.join(os.environ.get("QTWEBENGINE_DICTIONARIES_PATH", "/usr/share/qt6/qtwebengine_dictionaries"),
                         d + ".bdic"))]
        if dicts:
            self.profile.setSpellCheckLanguages(dicts)

        for a in (args or [None]):
            self.open_window(a)

        # Tema: avisa as janelas quando o Orbe troca de cores
        self._theme_sig = self._theme_stamp()
        self.timer = QTimer(interval=2000, timeout=self._check_theme)
        self.timer.start()
        self.qapp.setQuitOnLastWindowClosed(True)
        return self.qapp.exec()

    def _theme_stamp(self):
        try:
            return (os.path.getmtime(THEME_LAST), open(THEME_LAST).read())
        except OSError:
            return None

    def _check_theme(self):
        sig = self._theme_stamp()
        if sig != self._theme_sig:
            self._theme_sig = sig
            t = json.dumps(load_theme())
            for w in self.windows:
                w.backend.themeChanged.emit(t)

    def _incoming(self):
        sock = self.server.nextPendingConnection()

        def read():
            try:
                args = json.loads(bytes(sock.readAll()).decode() or "[]")
            except ValueError:
                args = []
            for a in args or [""]:
                # já aberto numa janela: só traz para a frente
                for w in self.windows:
                    if a and getattr(w.backend, "current_path", "") == a:
                        w.raise_()
                        w.activateWindow()
                        break
                else:
                    self.open_window(a or None)
        sock.readyRead.connect(read)

    def open_window(self, path=None):
        w = Window(self, path)
        self.windows.append(w)
        w.show()
        return w
