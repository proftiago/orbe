#!/usr/bin/env python3
# Orbe Vidro — abre um web app numa janela própria com o fundo igual ao do
# terminal: papel de parede nítido, só escurecido (o Hyprland não desfoca
# estas janelas), e as letras sólidas. O Chrome não deixa a janela dele ser
# transparente, por isso o Qt WebEngine (o mesmo do Orbe Conversas).
#
#   main.py caderno   → Caderno (caderno-tiago.netlify.app)
#   main.py gestao    → Fast Fluent Gestão (gestao.fastfluent.com.br)
#   main.py caderno capturar → traz o Caderno e abre a captura rápida (⌘J)
#
# Cada app tem o próprio login guardado em ~/.local/share/orbe/<app>/perfil.
# Links de fora do app abrem no navegador padrão.
import os
import sys

from PyQt6.QtCore import Qt, QTimer, QUrl
from PyQt6.QtGui import QDesktopServices, QIcon
from PyQt6.QtNetwork import QLocalServer, QLocalSocket
from PyQt6.QtWidgets import QApplication, QFileDialog, QMainWindow
from PyQt6.QtWebEngineCore import QWebEnginePage, QWebEngineProfile, QWebEngineScript
from PyQt6.QtWebEngineWidgets import QWebEngineView

# Tom do fundo: preto a 70%, o mesmo do kitty (background_opacity 0.7).
TOM = 0.70

APPS = {
    "caderno": {
        "url": "https://caderno-tiago.netlify.app/today",
        "hosts": ("caderno-tiago.netlify.app",),
        "titulo": "Caderno",
        "icone": "orbe-caderno-app",
        "antes": "",
        # Tira os fundos sólidos do site; barras fixas e caixas por cima ganham
        # um vidro leve próprio para o texto de baixo não embaralhar.
        "css": f"""
html {{ background: rgba(0,0,0,{TOM}) !important; }}
body {{ background: transparent !important; }}
.bg-bg {{ background-color: transparent !important; }}
.bg-surface {{ background-color: rgba(255,255,255,0.05) !important; }}
.bg-surface-2 {{ background-color: rgba(255,255,255,0.08) !important; }}
.bg-surface-3 {{ background-color: rgba(255,255,255,0.11) !important; }}
.sticky.bg-bg, .fixed.bg-bg {{
  background-color: rgba(0,0,0,0.20) !important;
  backdrop-filter: blur(18px); -webkit-backdrop-filter: blur(18px);
}}
/* Menus, gavetas e caixas que abrem por cima: quase sólidos, senão o
   texto de trás aparece através deles. */
.absolute.bg-bg, .absolute.bg-surface, .absolute.bg-surface-2,
[role=dialog], [role=menu], [role=listbox] {{
  background-color: rgba(18,18,18,0.97) !important;
  backdrop-filter: blur(24px); -webkit-backdrop-filter: blur(24px);
}}
""",
    },
    "gestao": {
        "url": "https://gestao.fastfluent.com.br/",
        "hosts": ("gestao.fastfluent.com.br",),
        "titulo": "Fast Fluent Gestão",
        "icone": "fastfluent-gestao",
        # O vidro só funciona no tema escuro (letra clara): esta janela abre
        # sempre nele. Fica só neste perfil — o Gestão no Chrome não muda.
        "antes": "try { localStorage.setItem('ff_tema', 'escuro'); } catch (e) {}"
                 " document.documentElement.classList.add('dark');",
        # Papel e superfícies do tema escuro viram transparentes; a barra de
        # cima e as janelas (modais) ganham vidro mais forte para ler bem.
        "css": f"""
html {{ background: rgba(0,0,0,{TOM}) !important; }}
:root.dark {{ --color-paper: transparent; --color-surface: rgba(255,255,255,0.06); }}
body {{ background: transparent !important; }}
.sticky.bg-paper {{
  background-color: rgba(0,0,0,0.35) !important;
  backdrop-filter: blur(18px); -webkit-backdrop-filter: blur(18px);
}}
/* Menus suspensos ("Mais", usuário, listas de sugestão) e janelas por
   cima: quase sólidos, senão o texto de trás aparece através deles. */
.absolute.cartao, .absolute.bg-surface, .absolute.bg-paper,
.fixed:not(.inset-0).cartao, .fixed:not(.inset-0).bg-surface, .fixed:not(.inset-0).bg-paper,
.fixed.inset-0 .bg-surface, .fixed.inset-0 .cartao,
[role=dialog], [role=menu], [role=listbox] {{
  background-color: rgba(23,32,54,0.97) !important;
  backdrop-filter: blur(24px); -webkit-backdrop-filter: blur(24px);
}}
""",
    },
}

# Mãozinha em tudo que é clicável (o Tailwind 4 do Gestão deixa os botões
# com a seta comum). Vale para os dois apps.
CURSOR = """
a[href], button:not(:disabled), [role=button], [role=menuitem], [role=option],
[role=tab], summary, label[for], select, input[type=checkbox], input[type=radio] {
  cursor: pointer;
}
button:disabled { cursor: not-allowed; }
"""

# Abre a captura rápida do Caderno: o mesmo Ctrl+J que a página escuta.
ABRIR_CAPTURA = """
window.dispatchEvent(new KeyboardEvent('keydown', {
  key: 'j', code: 'KeyJ', ctrlKey: true, bubbles: true,
}));
"""

INSERIR_CSS = """
(() => {
  if (document.getElementById('orbe-vidro')) return;
  if (window.opener) return;   // janelas abertas pelo app (recibo): sem vidro
  const s = document.createElement('style');
  s.id = 'orbe-vidro';
  s.textContent = %s;
  (document.head || document.documentElement).appendChild(s);
})();
"""


class Pagina(QWebEnginePage):
    def __init__(self, perfil, pai, hosts):
        super().__init__(perfil, pai)
        self.hosts = hosts

    def proprio(self, url):
        h = url.host()
        return h in self.hosts or h.endswith(".supabase.co")

    def acceptNavigationRequest(self, url, tipo, principal):
        # Fora do app (e do login da Supabase) → navegador padrão.
        if principal and url.scheme() in ("http", "https") and not self.proprio(url):
            QDesktopServices.openUrl(url)
            return False
        return super().acceptNavigationRequest(url, tipo, principal)

    def createWindow(self, _tipo):
        # target=_blank com endereço de fora → navegador padrão.
        # window.open('') escrito pelo próprio app (ex.: recibo) → janela própria.
        return Popup(self.profile(), self.hosts).view.page()


POPUPS = []


class Popup:
    """Janela comum (sem vidro) para páginas abertas pelo app, como o recibo.
    window.print() salva em PDF (Downloads) e abre o arquivo."""

    def __init__(self, perfil, hosts):
        self.hosts = hosts
        self.feito = False
        self.view = QWebEngineView()
        self.view.setPage(QWebEnginePage(perfil, self.view))
        self.view.page().setBackgroundColor(Qt.GlobalColor.white)
        self.view.page().runJavaScript("document.documentElement.classList.remove('dark')")
        self.view.page().loadFinished.connect(lambda _ok: self.view.page().runJavaScript(
            "document.getElementById('orbe-vidro')?.remove();"
            "document.documentElement.classList.remove('dark');"
            "document.documentElement.style.colorScheme='light'"))
        self.view.resize(860, 1000)
        pg = self.view.page()
        pg.urlChanged.connect(self.mudou)
        pg.titleChanged.connect(lambda t: (self.view.setWindowTitle(t), self.mostrar()))
        pg.loadFinished.connect(lambda _ok: self.mostrar())
        pg.windowCloseRequested.connect(self.fechar)
        self.view.printRequested.connect(self.imprimir)
        pg.pdfPrintingFinished.connect(self.pdf_pronto)
        POPUPS.append(self)
        QTimer.singleShot(1500, self.mostrar)

    def mudou(self, u):
        if self.feito or u.scheme() not in ("http", "https"):
            return
        h = u.host()
        if not (h in self.hosts or h.endswith(".supabase.co")):
            self.feito = True
            QDesktopServices.openUrl(u)
            QTimer.singleShot(0, self.fechar)

    def mostrar(self):
        if self.feito or self.view.isVisible() or self not in POPUPS:
            return
        self.view.show()
        self.view.raise_()
        self.view.activateWindow()

    def imprimir(self):
        nome = "".join(c for c in (self.view.title() or "documento") if c not in '/\\:*?"<>|').strip()
        pasta = os.path.expanduser("~/Downloads")
        caminho, _ = QFileDialog.getSaveFileName(self.view, "Salvar em PDF", os.path.join(pasta, nome + ".pdf"), "PDF (*.pdf)")
        if caminho:
            self.view.page().printToPdf(caminho)

    def pdf_pronto(self, caminho, ok):
        if ok:
            QDesktopServices.openUrl(QUrl.fromLocalFile(caminho))

    def fechar(self):
        self.feito = True
        self.view.close()
        self.view.deleteLater()
        if self in POPUPS:
            POPUPS.remove(self)


def script(nome, codigo, ponto):
    s = QWebEngineScript()
    s.setName(nome)
    s.setSourceCode(codigo)
    s.setInjectionPoint(ponto)
    s.setWorldId(QWebEngineScript.ScriptWorldId.MainWorld)
    s.setRunsOnSubFrames(False)
    return s


def main():
    nome = sys.argv[1] if len(sys.argv) > 1 else "caderno"
    capturar = len(sys.argv) > 2 and sys.argv[2] == "capturar" and nome == "caderno"
    cfg = APPS[nome]
    app_id = f"orbe-{nome}"
    dados = os.path.expanduser(f"~/.local/share/orbe/{nome}")

    flags = os.environ.get("QTWEBENGINE_CHROMIUM_FLAGS", "")
    os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = (flags + " --blink-settings=preferredColorScheme=0").strip()

    app = QApplication(sys.argv[:1])
    app.setApplicationName(app_id)
    app.setDesktopFileName(app_id)
    app.setWindowIcon(QIcon.fromTheme(cfg["icone"]))

    # Uma janela só por app: se já estiver aberta, só traz para a frente.
    s = QLocalSocket()
    s.connectToServer(app_id)
    if s.waitForConnected(300):
        s.write(b"capturar" if capturar else b"mostrar")
        s.flush()
        s.waitForBytesWritten(300)
        return 0
    QLocalServer.removeServer(app_id)
    servidor = QLocalServer()
    servidor.listen(app_id)

    perfil = QWebEngineProfile(app_id)
    perfil.setPersistentStoragePath(os.path.join(dados, "perfil"))
    perfil.setCachePath(os.path.join(dados, "cache"))
    perfil.setPersistentCookiesPolicy(QWebEngineProfile.PersistentCookiesPolicy.ForcePersistentCookies)
    if cfg["antes"]:
        perfil.scripts().insert(script("orbe-antes", cfg["antes"], QWebEngineScript.InjectionPoint.DocumentCreation))
    perfil.scripts().insert(script("orbe-vidro", INSERIR_CSS % repr(cfg["css"] + CURSOR), QWebEngineScript.InjectionPoint.DocumentReady))

    janela = QMainWindow()
    janela.setWindowTitle(cfg["titulo"])
    janela.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground)
    janela.resize(1200, 800)

    view = QWebEngineView()
    pagina = Pagina(perfil, view, cfg["hosts"])
    pagina.setBackgroundColor(Qt.GlobalColor.transparent)
    # Microfone, câmera etc.: só para o próprio app.
    pagina.permissionRequested.connect(
        lambda p: p.grant() if p.origin().host() in cfg["hosts"] else p.deny()
    )
    view.setPage(pagina)
    view.setStyleSheet("background: transparent;")
    view.load(QUrl(cfg["url"]))
    janela.setCentralWidget(view)

    def abrir_captura():
        janela.showNormal()
        janela.raise_()
        janela.activateWindow()
        view.setFocus()
        pagina.runJavaScript(ABRIR_CAPTURA)

    def outra_instancia():
        c = servidor.nextPendingConnection()
        pedido = b""
        if c:
            c.waitForReadyRead(300)
            pedido = bytes(c.readAll())
            c.close()
        if pedido == b"capturar":
            abrir_captura()
            return
        janela.showNormal()
        janela.raise_()
        janela.activateWindow()

    servidor.newConnection.connect(outra_instancia)
    if capturar:
        # Primeira abertura pelo atalho: espera a página carregar.
        def ao_carregar(ok):
            if ok:
                pagina.loadFinished.disconnect(ao_carregar)
                QTimer.singleShot(400, abrir_captura)
        pagina.loadFinished.connect(ao_carregar)
    janela.show()
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
