#!/usr/bin/env python3
"""Orbe Correio: e-mail rápido, feito para o teclado (Gmail pela API oficial).

Ideias de apps de e-mail "rápidos": caixa dividida em abas, tudo com atalhos
(j/k, e, r, h…), paleta de comandos (Ctrl+K), adiar, enviar depois, desfazer
envio, lembrete de "sem resposta", respostas prontas e IA opcional.

    orbe-correio            abre (ou traz para a frente se já estiver aberto)
    orbe-correio --hidden   começa escondido (só avisos de e-mail novo)

Configuração: ~/.config/orbe/correio (cliente.json, token.json, config.json,
respostas.json) · cache e agendamentos: ~/.local/share/orbe-correio
"""
import json
import os
import re
import sqlite3
import subprocess
import sys
import threading
import time
import html as htmllib
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta

from PyQt6.QtCore import QObject, QUrl, pyqtSignal, pyqtSlot, pyqtProperty, QTimer, Qt
from PyQt6.QtCore import QPointF
from PyQt6.QtGui import QCursor, QGuiApplication
from PyQt6.QtGui import QIcon, QAction, QDesktopServices
from PyQt6.QtNetwork import QLocalServer, QLocalSocket
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuick import QQuickWindow
from PyQt6.QtWebEngineQuick import QtWebEngineQuick
from PyQt6.QtWidgets import QApplication, QMenu, QSystemTrayIcon, QFileDialog

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gmail  # noqa: E402

HOME = os.path.expanduser("~")
CONF = os.path.join(HOME, ".config/orbe/correio")
CONFIG = os.path.join(CONF, "config.json")
SNIPPETS = os.path.join(CONF, "respostas.json")
DATA = os.path.join(HOME, ".local/share/orbe-correio")
DB = os.path.join(DATA, "cache.db")
JOBS = os.path.join(DATA, "agenda.json")          # adiados, envios agendados, lembretes
THEMES = os.path.join(HOME, ".config/quickshell/services/themes.json")
GESTAO = os.path.join(CONF, "contatos-gestao.json")   # scripts/exportar-contatos-correio.sh (fastfluent-db)
FICHAS = os.path.join(CONF, "fichas.json")            # papéis marcados à mão
CALENDAR = os.path.join(HOME, ".cache/orbe/calendar.json")
STATS = os.path.join(DATA, "stats.json")
SOUNDS = "/usr/share/sounds/freedesktop/stereo"
LEAD = re.compile(r"(\bvalor(es)?\b|pre[cç]os?|quanto custa|mensalidade|matr[ií]cula|aula experimental|\bexperimental\b|"
                  r"interess(e|ado|ada) (em|nas?|nos?)|gostaria de (saber|fazer|come[cç]ar|estudar|aprender)|"
                  r"hor[aá]rios? (dispon[ií]veis|livres)|aulas de ingl[eê]s)", re.I)
DIAS = ["seg", "ter", "qua", "qui", "sex", "sáb", "dom"]
SOCKET = "orbe-correio"
APP_ICON = "orbe-correio"
LBL_SNOOZE = "Orbe/Adiados"
LBL_NOREPLY = "Orbe/Sem resposta"
LBL_LATER = "Orbe/Responder depois"
LBL_KEEP = "Orbe/Guardados"

# Classificação "estilo Hey": pessoas na lista principal; o resto em pilhas
PERSONAL_DOMAINS = {"gmail.com", "googlemail.com", "hotmail.com", "hotmail.com.br", "outlook.com", "outlook.com.br",
                    "live.com", "msn.com", "yahoo.com", "yahoo.com.br", "icloud.com", "me.com", "bol.com.br",
                    "uol.com.br", "terra.com.br", "ig.com.br", "proton.me", "protonmail.com", "gmx.com"}
ROBOT = re.compile(r"(^|[._+-])(no-?reply|nao-?responda|naoresponda|do-?not-?reply|notifica(c|ç)(o|õ)es|notifications?|"
                   r"alerts?|news(letter)?|marketing|mailer|bounce|updates?|info|"
                   r"billing|faturamento|cobranca|team|equipe|digest|automated)([._+-]|@)", re.I)
RECEIPT = re.compile(r"\b(recibo|fatura|nota fiscal|nf-?e|pedido|compra|pagamento|boleto|comprovante|receipt|"
                     r"invoice|order|payment|your purchase|sua compra|entregue|enviado)\b", re.I)
PILES = [   # (chave, título, dica)
    ("avisos", "Avisos", ""),
    ("noticias", "Notícias", "para ler com calma"),
    ("recibos", "Recibos", "pedidos e faturas"),
    ("depois", "Responder depois", "tecla L separa aqui"),
    ("guardados", "Guardados", "tecla B guarda para consulta"),
]

DEFAULT_TABS = [
    {"name": "Principal", "q": "in:inbox category:primary", "notify": True},
    {"name": "Fast Fluent", "q": "in:inbox (\"fast fluent\" OR fastfluent OR aula OR aulas OR inglês OR matrícula)", "notify": True},
    {"name": "Avisos", "q": "in:inbox (category:updates OR category:forums)", "notify": False},
    {"name": "Social", "q": "in:inbox category:social", "notify": False},
    {"name": "Promoções", "q": "in:inbox category:promotions", "notify": False},
]
VIEWS = {   # telas especiais (g + letra, ou pela paleta)
    "inbox": ("Caixa de entrada", "in:inbox"),
    "starred": ("Com estrela", "is:starred"),
    "sent": ("Enviados", "in:sent"),
    "snoozed": ("Adiados", "@label:" + LBL_SNOOZE),
    "noreply": ("Sem resposta", "@label:" + LBL_NOREPLY),
    "depois": ("Responder depois", "@label:" + LBL_LATER),
    "guardados": ("Guardados", "@label:" + LBL_KEEP),
    "drafts": ("Rascunhos", "in:drafts"),
    "all": ("Todos", "in:anywhere -in:spam -in:trash"),
    "trash": ("Lixeira", "in:trash"),
    "spam": ("Spam", "in:spam"),
}
DEFAULT_SNIPPETS = [
    {"atalho": "obrigado", "texto": "Muito obrigado pela mensagem! Vou ver e já te respondo."},
    {"atalho": "horarios", "texto": "Tenho estes horários livres nesta semana:\n\n- [dia] às [hora]\n- [dia] às [hora]\n\nQual fica melhor para você?"},
    {"atalho": "experimental", "texto": "Que bom que você se interessou pela Fast Fluent! A aula experimental é online, dura [tempo] e serve para eu conhecer seu nível e seu objetivo.\n\nQual o melhor dia e horário para você?"},
    {"atalho": "valores", "texto": "Os valores das aulas estão aqui:\n\n[plano] — [valor]\n\nQualquer dúvida, é só me chamar."},
    {"atalho": "remarcar", "texto": "Sem problemas! Podemos remarcar. Tenho [dia] às [hora] ou [dia] às [hora]. Qual prefere?"},
]


def lang_pt():
    return True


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
    try:
        data = json.load(open(THEMES))
        tid = "noir"
        sdir = os.path.join(HOME, ".local/state/quickshell/by-shell")
        for d in sorted(os.listdir(sdir), key=lambda d: os.path.getmtime(os.path.join(sdir, d)), reverse=True):
            p = os.path.join(sdir, d, "prefs.json")
            if os.path.exists(p):
                tid = json.load(open(p)).get("theme", tid)
                break
        return apply_look(data["themes"].get(tid) or data["themes"]["noir"])
    except Exception:
        return {"bg": "#000000", "s0": "#0d0d0d", "s1": "#121212", "s2": "#1c1c1e", "s3": "#262626", "s4": "#2c2c2e",
                "s5": "#3a3a3c", "fg": "#ffffff", "fgSoft": "#c7c7c7", "fgDim": "#8a8a8a", "fgFaint": "#6b6b6b",
                "accent": "#ffffff", "red": "#ff453a", "green": "#30d158", "blue": "#0a84ff", "orange": "#ff9f0a",
                "yellow": "#ffd60a"}


def jload(path, default):
    try:
        return json.load(open(path))
    except Exception:
        return default


def jsave(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    os.replace(tmp, path)


def fmt_when(ts):
    """Data curta para a lista: 14:32 · ontem · 12 nov · 12/03/25."""
    if not ts:
        return ""
    d = datetime.fromtimestamp(ts)
    now = datetime.now()
    if d.date() == now.date():
        return d.strftime("%H:%M")
    if d.date() == (now - timedelta(days=1)).date():
        return "ontem"
    meses = ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"]
    if d.year == now.year:
        return f"{d.day} {meses[d.month - 1]}"
    return d.strftime("%d/%m/%y")


def fmt_long(ts):
    if not ts:
        return ""
    d = datetime.fromtimestamp(ts)
    dias = ["segunda", "terça", "quarta", "quinta", "sexta", "sábado", "domingo"]
    meses = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
    return f"{dias[d.weekday()]}, {d.day} de {meses[d.month - 1]}, {d.strftime('%H:%M')}"


def snooze_options():
    now = datetime.now()
    def at(day, h, m=0):
        return day.replace(hour=h, minute=m, second=0, microsecond=0)
    opts = []
    later = now + timedelta(hours=3)
    opts.append(("Mais tarde", "daqui a 3 horas", later))
    tonight = at(now, 18)
    if tonight > now + timedelta(minutes=30):
        opts.append(("Hoje à noite", "18:00", tonight))
    tomorrow = at(now + timedelta(days=1), 8)
    opts.append(("Amanhã", "amanhã, 08:00", tomorrow))
    sat = at(now + timedelta(days=(5 - now.weekday()) % 7 or 7), 9)
    opts.append(("Fim de semana", "sábado, 09:00", sat))
    mon = at(now + timedelta(days=(7 - now.weekday()) % 7 or 7), 8)
    opts.append(("Próxima semana", "segunda, 08:00", mon))
    opts.append(("Daqui a um mês", fmt_long((now + timedelta(days=30)).replace(hour=8, minute=0).timestamp()).split(",")[0] + ", 08:00",
                 at(now + timedelta(days=30), 8)))
    return [{"label": a, "hint": b, "time": int(c.timestamp())} for a, b, c in opts]


def parse_when(text):
    """'amanhã 14h', 'sexta 9:30', '25/11 10h', '3h', '2 dias' → epoch (ou 0)."""
    t = text.strip().lower()
    now = datetime.now()
    # duração só com a palavra ("3 horas", "30 min", "2 dias") ou com + ("+3h");
    # "14h" sozinho é horário
    m = re.fullmatch(r"(?:daqui a\s*)?\+?(\d+)\s*(min|minutos?|horas?|dias?|semanas?)", t) or re.fullmatch(r"\+(\d+)\s*(h|d|m)", t)
    if m:
        n, u = int(m[1]), m[2]
        delta = (timedelta(minutes=n) if u.startswith("m") else timedelta(hours=n) if u.startswith("h")
                 else timedelta(weeks=n) if u.startswith("s") else timedelta(days=n))
        return int((now + delta).timestamp())
    day = None
    rest = t
    dias = {"segunda": 0, "terça": 1, "terca": 1, "quarta": 2, "quinta": 3, "sexta": 4, "sábado": 5, "sabado": 5, "domingo": 6}
    if rest.startswith("hoje"):
        day, rest = now, rest[4:]
    elif rest.startswith("amanhã") or rest.startswith("amanha"):
        day, rest = now + timedelta(days=1), rest[6:]
    else:
        for k, wd in dias.items():
            if rest.startswith(k):
                ahead = (wd - now.weekday()) % 7 or 7
                day, rest = now + timedelta(days=ahead), rest[len(k):]
                break
        else:
            m = re.match(r"(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?", rest)
            if m:
                y = int(m[3]) if m[3] else now.year
                if y < 100:
                    y += 2000
                try:
                    day = now.replace(year=y, month=int(m[2]), day=int(m[1]))
                except ValueError:
                    return 0
                rest = rest[m.end():]
    rest = rest.replace("às", "").replace("as ", " ").strip()
    hh, mm = 8, 0
    m = re.search(r"(\d{1,2})(?:[:h](\d{2}))?\s*h?", rest)
    if m:
        hh, mm = int(m[1]), int(m[2] or 0)
    if day is None:
        if not m:
            return 0
        day = now
        if now.replace(hour=hh, minute=mm) <= now:
            day = now + timedelta(days=1)
    try:
        return int(day.replace(hour=hh, minute=mm, second=0, microsecond=0).timestamp())
    except ValueError:
        return 0


def text_to_html(t):
    t = htmllib.escape(t)
    t = re.sub(r"(https?://[^\s<]+)", r'<a href="\1">\1</a>', t)
    return t.replace("\n", "<br>")


class Cache:
    def __init__(self):
        os.makedirs(DATA, exist_ok=True)
        self.db = sqlite3.connect(DB, check_same_thread=False)
        self.lock = threading.Lock()
        with self.lock:
            self.db.execute("create table if not exists meta (id text primary key, json text)")
            self.db.execute("create table if not exists lists (key text primary key, json text)")
            self.db.commit()

    def get_meta(self, ids):
        if not ids:
            return {}
        with self.lock:
            out = {}
            for i in range(0, len(ids), 500):
                chunk = ids[i:i + 500]
                q = "select id, json from meta where id in (%s)" % ",".join("?" * len(chunk))
                for tid, js in self.db.execute(q, chunk):
                    out[tid] = json.loads(js)
            return out

    def put_meta(self, metas):
        with self.lock:
            self.db.executemany("insert or replace into meta values (?, ?)", [(m["id"], json.dumps(m)) for m in metas])
            self.db.commit()

    def get_list(self, key):
        with self.lock:
            r = self.db.execute("select json from lists where key = ?", (key,)).fetchone()
            return json.loads(r[0]) if r else []

    def put_list(self, key, ids):
        with self.lock:
            self.db.execute("insert or replace into lists values (?, ?)", (key, json.dumps(ids)))
            self.db.commit()


DRAFTS = os.path.join(HOME, ".local/state/orbe/correio-rascunhos.json")   # rascunho por conversa ("new" = e-mail novo)


def amigavel(m):
    """Erro técnico → frase que diz o que houve e o que fazer."""
    t = str(m or "")
    low = t.lower()
    if any(k in low for k in ("name or service", "temporary failure", "timed out", "timeout", "connection", "network", "max retries", "unreachable")):
        return "sem conexão com a internet"
    if any(k in low for k in ("invalid_grant", "unauthorized", "401", "token")):
        return "o login do Google expirou (entre de novo pelo Correio)"
    if any(k in low for k in ("quota", "ratelimit", "rate limit", "429", "too many")):
        return "o Gmail pediu uma pausa; tente de novo em alguns minutos"
    if any(k in low for k in ("invalid to", "invalid recipient", "invalid address", "recipient")):
        return "algum endereço de destinatário está errado"
    return "o Gmail recusou (" + t[:60] + ")"


class Backend(QObject):
    authChanged = pyqtSignal()
    tabsChanged = pyqtSignal()
    threadsChanged = pyqtSignal()
    loadingChanged = pyqtSignal()
    threadLoaded = pyqtSignal("QVariantMap")
    toast = pyqtSignal(str, bool)              # texto, tem "desfazer"
    aiResult = pyqtSignal(str, str, str)       # tipo, texto, erro
    replyReady = pyqtSignal("QVariantMap")
    sendState = pyqtSignal(str, str)           # id, estado (pendente/enviado/erro/cancelado/agendado)
    snippetsChanged = pyqtSignal()
    themeChanged = pyqtSignal()
    showRequested = pyqtSignal()
    filesPicked = pyqtSignal("QVariantList")
    dayChanged = pyqtSignal()
    _main = pyqtSignal(object)                 # roda uma função na thread da interface

    def __init__(self):
        super().__init__()
        self._main.connect(lambda fn: fn(), Qt.ConnectionType.QueuedConnection)
        self.g = gmail.Gmail()
        self.cache = Cache()
        self.pool = ThreadPoolExecutor(max_workers=8)
        self.cfg = jload(CONFIG, {})
        self.cfg.setdefault("tabs", DEFAULT_TABS)
        self.cfg.setdefault("undoSeconds", 10)
        self.cfg.setdefault("screener", {"accepted": [], "blocked": []})
        if not os.path.exists(CONFIG):
            jsave(CONFIG, self.cfg)
        self._snippets = jload(SNIPPETS, None)
        if self._snippets is None:
            self._snippets = DEFAULT_SNIPPETS
            jsave(SNIPPETS, self._snippets)
        self.jobs = jload(JOBS, {"snoozed": {}, "scheduled": [], "reminders": {}})
        self._theme = load_theme()
        self._logged = gmail.has_token()
        self._busy = False
        self._account = self.cfg.get("account", "")
        self._name = self.cfg.get("name", "")
        self._signature = self.cfg.get("signature", "")
        self._view = {"kind": "home", "index": -1, "q": "in:inbox", "title": "Para você"}
        self._inbox = []         # caixa de entrada inteira (metas), base da tela principal e das pilhas
        self._labelCounts = {}
        self._mt = {}            # cache por mtime dos arquivos externos
        self._people = {}
        self._fichas = jload(FICHAS, {})
        self._events = []
        st = jload(STATS, {})
        self._stats = st if st.get("day") == datetime.now().strftime("%Y-%m-%d") else {"day": datetime.now().strftime("%Y-%m-%d"), "done": 0}
        self.cfg.setdefault("sounds", True)
        self._extTimer = QTimer(self, interval=30_000, timeout=self._reloadExternal)
        self._extTimer.start()
        self._reloadExternal()
        self._threads = []
        self._counts = {}
        self._labels = {}
        self._undo = None
        self._pending = {}       # envios esperando o "desfazer"
        self._seen = None        # ids já avisados (None = primeira sincronização)
        self._contacts = jload(os.path.join(DATA, "contatos.json"), {})
        self._openThread = None
        self.tray = None
        self._gen = 0
        self._themeTimer = QTimer(self, interval=5000, timeout=self._checkTheme)
        self._themeTimer.start()
        self._syncTimer = QTimer(self, interval=60_000, timeout=self.syncAll)
        self._jobsTimer = QTimer(self, interval=30_000, timeout=self._runJobs)
        if self._logged:
            QTimer.singleShot(0, self._start)

    # ------------------------------------------------------------ util
    def _bg(self, fn, done=None, fail=None):
        def run():
            try:
                r = fn()
            except gmail.AuthError as e:
                amsg = str(e)
                self._main.emit(lambda: self._authLost(amsg))
                return
            except Exception as e:
                msg = str(e)
                self._main.emit(lambda: (fail or self._error)(msg))
                return
            if done:
                self._main.emit(lambda: done(r))
        self.pool.submit(run)

    def _error(self, msg):
        self.toast.emit("Não deu certo: " + amigavel(msg) + ". Tente de novo em instantes.", False)

    def _authLost(self, msg):
        self._logged = False
        self._syncTimer.stop()
        self.authChanged.emit()
        self.toast.emit("O login do Google expirou. Entre de novo.", False)

    def _setBusy(self, b):
        if b != self._busy:
            self._busy = b
            self.loadingChanged.emit()

    def _saveJobs(self):
        jsave(JOBS, self.jobs)

    def _start(self):
        self._syncTimer.start()
        self._jobsTimer.start()
        self._showCached()
        self._bg(self._loadAccount, lambda _: self.authChanged.emit())
        self.syncAll()
        QTimer.singleShot(5000, self._runJobs)

    def _loadAccount(self):
        p = self.g.profile()
        self._account = p.get("emailAddress", "")
        try:
            sa = self.g.call("GET", "/settings/sendAs").get("sendAs", [])
            prim = next((s for s in sa if s.get("isPrimary")), sa[0] if sa else {})
            self._name = prim.get("displayName", "") or self._name
            self._signature = prim.get("signature", "") or ""
        except Exception:
            pass
        for l in self.g.labels():
            self._labels[l["name"]] = l["id"]
        self.cfg.update({"account": self._account, "name": self._name, "signature": self._signature})
        jsave(CONFIG, self.cfg)

    def _labelId(self, name):
        if name not in self._labels:
            self._labels[name] = self.g.ensure_label(name)
        return self._labels[name]

    # ------------------------------------------------------------ login
    @pyqtProperty(bool, notify=authChanged)
    def loggedIn(self):
        return self._logged

    @pyqtProperty(str, notify=authChanged)
    def account(self):
        return self._account

    @pyqtProperty(str, notify=authChanged)
    def displayName(self):
        return self._name

    # Menu do clique direito no e-mail: copiar endereço; dica junto do cursor
    @pyqtSlot(str)
    def copyText(self, text):
        QGuiApplication.clipboard().setText(text)

    @pyqtSlot(result=QPointF)
    def cursorPos(self):
        return QPointF(QCursor.pos())

    @pyqtSlot()
    def login(self):
        def go():
            return gmail.login(lambda url: subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))

        def ok(_):
            self._logged = True
            self.g = gmail.Gmail()
            self.authChanged.emit()
            self._start()
        self._bg(go, ok, lambda m: self.toast.emit("Não deu para entrar: " + m[:120], False))

    @pyqtSlot()
    def logout(self):
        gmail.logout()
        self._logged = False
        self._syncTimer.stop()
        self._threads = []
        self.threadsChanged.emit()
        self.authChanged.emit()

    # ------------------------------------------------------------ abas e lista
    @pyqtProperty("QVariantList", notify=tabsChanged)
    def tabs(self):
        return [{"name": t["name"], "q": t["q"], "notify": t.get("notify", False),
                 "unread": self._counts.get(t["q"], 0)} for t in self.cfg["tabs"]]

    @pyqtProperty("QVariantMap", notify=threadsChanged)
    def view(self):
        return self._view

    @pyqtProperty("QVariantList", notify=threadsChanged)
    def threads(self):
        return self._threads

    @pyqtProperty(bool, notify=loadingChanged)
    def loading(self):
        return self._busy

    @pyqtProperty("QVariantList", constant=True)
    def views(self):
        return [{"key": k, "title": v[0]} for k, v in VIEWS.items()]

    @pyqtSlot(int)
    def selectTab(self, i):
        tabs = self.cfg["tabs"]
        if not tabs:
            return
        i %= len(tabs)
        self._view = {"kind": "tab", "index": i, "q": tabs[i]["q"], "title": tabs[i]["name"]}
        self._showCached()
        self.refresh()

    @pyqtSlot(str)
    def gotoView(self, key):
        if key not in VIEWS:
            return
        title, q = VIEWS[key]
        self._view = {"kind": "view", "index": -1, "q": q, "title": title, "key": key}
        self._showCached()
        self.refresh()

    @pyqtSlot(str)
    def search(self, q):
        q = q.strip()
        if not q:
            self.selectTab(max(0, self._view.get("index", 0)))
            return
        self._view = {"kind": "search", "index": -1, "q": q, "title": "Busca: " + q}
        self._threads = []
        self.threadsChanged.emit()
        self.refresh()

    # ---------------------------------------------------------- ficha do remetente
    def _changed(self, path):
        try:
            m = os.path.getmtime(path)
        except OSError:
            return False
        if self._mt.get(path) != m:
            self._mt[path] = m
            return True
        return False

    def _reloadExternal(self):
        changed = False
        if self._changed(GESTAO):
            people = {}
            for r in jload(GESTAO, []):
                if r.get("email"):
                    people.setdefault(r["email"], []).append(r)
            self._people = people
            changed = True
        if self._changed(CALENDAR):
            self._events = [e for e in jload(CALENDAR, {}).get("events", []) if not e.get("allDay")]
            changed = True
        if changed:
            self.dayChanged.emit()
            if self._inbox:
                self._applyInbox(self._inbox)

    @staticmethod
    def _first(name):
        n = (name or "").strip().split()
        return n[0] if n else ""

    def _nextEvent(self, name):
        """Próximo compromisso da agenda com o primeiro nome da pessoa no título."""
        first = self._first(name).lower()
        if len(first) < 3:
            return None
        now = time.time() * 1000
        for e in sorted(self._events, key=lambda e: e["start"]):
            if e["end"] > now and re.search(r"\b" + re.escape(first), e.get("title", "").lower()):
                return e
        return None

    def _when(self, ms):
        d = datetime.fromtimestamp(ms / 1000)
        today = datetime.now().date()
        if d.date() == today:
            day = "hoje"
        elif d.date() == today + timedelta(days=1):
            day = "amanhã"
        else:
            day = DIAS[d.weekday()]
        return f"{day} {d.strftime('%H:%M')}"

    def ficha(self, addr, name=""):
        """{papel, tag, linhas} juntando Gestão, marcação manual, agenda e histórico."""
        addr = (addr or "").lower()
        rows = self._people.get(addr, [])
        manual = self._fichas.get(addr, {})
        papel = manual.get("papel") or (rows[0]["papel"] if rows else "")
        nome = (rows[0].get("nome") if rows else "") or name
        linhas, tag = [], ""
        if papel == "aluno":
            r = next((r for r in rows if r["papel"] == "aluno"), {})
            tag = "Aluno" if not r else ("Aluno · " + (r.get("nivel") or r.get("turma") or ""))
            if r.get("turma"):
                linhas.append(f"Turma {r['turma']}" + (f" · {r['nivel']}" if r.get("nivel") else ""))
            if r.get("status") and r["status"] != "ativa":
                linhas.append("Matrícula " + r["status"])
        elif papel == "responsavel":
            alunos = [r["aluno"] for r in rows if r["papel"] == "responsavel" and r.get("aluno")]
            tag = "Responsável" + (" por " + ", ".join(dict.fromkeys(self._first(a) for a in alunos)) if alunos else "")
            nome_aluno = alunos[0] if alunos else ""
            name = nome_aluno or name
        elif papel == "interessado":
            r = next((r for r in rows if r["papel"] == "interessado"), {})
            tag = "Interessado" + (" · " + r["status"] if r.get("status") else "")
        ev = self._nextEvent(name or nome)
        if ev:
            when = self._when(ev["start"])
            linhas.append(f"Próximo na agenda: {ev.get('title', '')} · {when}")
            if papel in ("aluno", "responsavel"):
                tag = (tag + " · " if tag else "") + "aula " + when
        n = (self._contacts.get(addr) or {}).get("n", 0)
        if n > 1:
            linhas.append(f"{n} mensagens trocadas")
        return {"papel": papel, "tag": tag, "linhas": linhas, "nome": nome}

    @pyqtSlot(str, str, result="QVariantMap")
    def fichaFor(self, addr, name):
        return self.ficha(addr, name)

    @pyqtSlot(str, str)
    def setPapel(self, addr, papel):
        addr = (addr or "").lower()
        if not addr:
            return
        if papel:
            self._fichas[addr] = {"papel": papel}
        else:
            self._fichas.pop(addr, None)
        jsave(FICHAS, self._fichas)
        nomes = {"aluno": "aluno", "responsavel": "responsável", "interessado": "interessado"}
        self.toast.emit(f"{addr} marcado como {nomes[papel]}" if papel else f"{addr} sem marcação", False)
        self._applyInbox(self._inbox)

    @pyqtSlot(str)
    def leadToGestao(self, tid):
        """Copia nome e e-mail e abre o Gestão para cadastrar o interessado."""
        d = next((d for d in self._threads + self._inbox if d["id"] == tid), None)
        if not d:
            return
        text = f"{d.get('senderName') or d.get('from')}\t{d.get('senderAddr')}"
        QApplication.clipboard().setText(text)
        launcher = os.path.join(HOME, ".local/share/applications/fastfluent-gestao.desktop")
        if os.path.exists(launcher):
            subprocess.Popen(["gtk-launch", "fastfluent-gestao"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            self.openExternal("https://gestao.fastfluent.com.br/")
        self.toast.emit("Nome e e-mail copiados. Cole no Gestão (Ctrl+V)", False)

    # ---------------------------------------------------------- o dia
    @pyqtProperty("QVariantMap", notify=dayChanged)
    def day(self):
        now = datetime.now()
        h = now.hour
        greet = "Bom dia" if 5 <= h < 12 else "Boa tarde" if h < 18 else "Boa noite"
        first = self._first(self._name) or "Tiago"
        if first.lower() == "professor":
            first = (self._name.split() + ["Tiago"])[1]
        start = datetime.combine(now.date(), datetime.min.time()).timestamp() * 1000
        end = start + 86400_000
        nowms = now.timestamp() * 1000
        today = sorted([e for e in self._events if start <= e["start"] < end], key=lambda e: e["start"])
        upcoming = [e for e in today if e["end"] > nowms]
        return {"greeting": f"{greet}, {first}",
                "eventsToday": len(today),
                "upcoming": [{"title": e.get("title", ""), "time": datetime.fromtimestamp(e["start"] / 1000).strftime("%H:%M")} for e in upcoming[:4]],
                "date": f"{['segunda','terça','quarta','quinta','sexta','sábado','domingo'][now.weekday()]}, {now.day} de {['janeiro','fevereiro','março','abril','maio','junho','julho','agosto','setembro','outubro','novembro','dezembro'][now.month-1]}"}

    @pyqtProperty("QVariantMap", notify=dayChanged)
    def wordOfDay(self):
        from palavras import PALAVRAS
        w = PALAVRAS[datetime.now().timetuple().tm_yday % len(PALAVRAS)]
        return {"word": w[0], "meaning": w[1], "example": w[2]}

    @pyqtProperty(int, notify=dayChanged)
    def resolvedToday(self):
        return self._stats.get("done", 0)

    def _bump(self):
        today = datetime.now().strftime("%Y-%m-%d")
        if self._stats.get("day") != today:
            self._stats = {"day": today, "done": 0}
        self._stats["done"] += 1
        jsave(STATS, self._stats)
        self.dayChanged.emit()
        if self._view["kind"] == "home" and not any(d["kind"] == "pessoa" for d in self._inbox):
            self.play("complete")

    @pyqtSlot(str)
    def play(self, name):
        if not self.cfg.get("sounds", True):
            return
        f = os.path.join(SOUNDS, name + ".oga")
        if os.path.exists(f):
            subprocess.Popen(["pw-play", "--volume", "0.5", f], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    @pyqtProperty(bool, notify=dayChanged)
    def soundsOn(self):
        return bool(self.cfg.get("sounds", True))

    @pyqtSlot(bool)
    def setSounds(self, on):
        self.cfg["sounds"] = bool(on)
        jsave(CONFIG, self.cfg)
        self.dayChanged.emit()

    # ---------------------------------------------------------- classificação
    def _known(self, addr):
        c = self._contacts.get(addr)
        return bool(c and c.get("sent"))

    def _classify(self, m):
        """pessoa | porteiro | avisos | noticias | recibos | bloqueado (+ primeiro contato)."""
        addr = m.get("senderAddr", "")
        scr = self.cfg["screener"]
        if m.get("fromMeOnly"):
            return "pessoa", False
        if addr in scr["blocked"]:
            return "bloqueado", False
        accepted = addr in scr["accepted"] or self._known(addr)
        labels = set(m.get("labels", []))
        text = (m.get("subject", "") + " " + m.get("snippet", ""))
        domain = addr.split("@")[-1]
        robot = bool(ROBOT.search(addr)) or "CATEGORY_UPDATES" in labels or "CATEGORY_FORUMS" in labels
        if accepted and not m.get("listUnsub") and not robot:
            return "pessoa", False
        if RECEIPT.search(text) and (robot or m.get("listUnsub") or domain not in PERSONAL_DOMAINS):
            return "recibos", False
        if m.get("listUnsub") or "CATEGORY_PROMOTIONS" in labels or "CATEGORY_SOCIAL" in labels:
            return "noticias", False
        if robot:
            return "avisos", False
        if accepted:
            return "pessoa", False
        # remetente novo: se parece gente, entra direto (é assim que chega aluno novo)
        name = m.get("senderName", "")
        human_name = bool(re.fullmatch(r"[A-Za-zÀ-ÿ'.-]+(\s+[A-Za-zÀ-ÿ'.-]+){0,4}", name)) and not re.search(
            r"(ltda|s\.?a\.?|inc|escola|loja|store|team|equipe|app|banco|shop)", name, re.I)
        if domain in PERSONAL_DOMAINS or human_name:
            return "pessoa", True
        return "porteiro", True

    def _decorate(self, m):
        d = dict(m)
        d["when"] = fmt_when(m.get("time", 0))
        d["snoozedUntil"] = self.jobs["snoozed"].get(m["id"], {}).get("until", 0)
        d["reminder"] = m["id"] in self.jobs["reminders"]
        kind, first = self._classify(m)
        d["kind"] = kind
        d["firstContact"] = first
        d["group"] = "Novos" if m.get("unread") else "Já vistos"
        d["tag"], d["papel"] = "", ""
        if kind == "pessoa" and not m.get("fromMeOnly"):
            f = self.ficha(m.get("senderAddr", ""), m.get("senderName", ""))
            d["tag"], d["papel"] = f["tag"], f["papel"]
            if not f["papel"] and LEAD.search(m.get("subject", "") + " " + m.get("snippet", "")):
                d["papel"] = "interessado?"
                d["tag"] = "interessado"
        return d

    def _applyInbox(self, metas):
        """Recalcula a tela principal, as pilhas e o porteiro a partir da caixa de entrada."""
        self._inbox = [self._decorate(m) for m in metas]
        blocked = [d["id"] for d in self._inbox if d["kind"] == "bloqueado"]
        if blocked:
            ids = list(blocked)
            self._bg(lambda: [self.g.modify_thread(t, remove=["INBOX", "UNREAD"]) for t in ids])
            self._inbox = [d for d in self._inbox if d["kind"] != "bloqueado"]
        v = self._view
        if v["kind"] == "home":
            people = [d for d in self._inbox if d["kind"] == "pessoa"]
            people.sort(key=lambda d: (not d["unread"], -d.get("time", 0)))
            self._threads = people
        elif v["kind"] == "pile" and v["key"] in ("avisos", "noticias", "recibos", "porteiro"):
            self._threads = [d for d in self._inbox if d["kind"] == v["key"]]
        self.threadsChanged.emit()
        self.tabsChanged.emit()

    @pyqtProperty("QVariantList", notify=tabsChanged)
    def piles(self):
        out = []
        for key, title, hint in PILES:
            if key in ("depois", "guardados"):
                n = self._labelCounts.get(key, 0)
                out.append({"key": key, "title": title, "count": n, "unread": 0, "hint": hint, "outline": True})
            else:
                items = [d for d in self._inbox if d["kind"] == key]
                cnt = {}
                for d in items:
                    n = (d.get("senderName") or d.get("from", "")).strip()
                    n = re.sub(r"\s*(\(.*\)|\|.*|-.*)$", "", n)[:22]
                    cnt[n] = cnt.get(n, 0) + 1
                top = sorted(cnt.items(), key=lambda kv: -kv[1])[:3]
                summary = " · ".join(f"{n} {c}" if c > 1 else n for n, c in top)
                out.append({"key": key, "title": title, "count": len(items), "unread": sum(1 for d in items if d["unread"]),
                            "hint": summary or hint or "nada novo", "outline": False})
        return out

    @pyqtProperty("QVariantList", notify=tabsChanged)
    def screener(self):
        seen, out = set(), []
        for d in self._inbox:
            if d["kind"] == "porteiro" and d["senderAddr"] not in seen:
                seen.add(d["senderAddr"])
                out.append({"addr": d["senderAddr"], "name": d.get("senderName") or d["senderAddr"], "id": d["id"]})
        return out

    @pyqtProperty(int, notify=tabsChanged)
    def peopleUnread(self):
        return sum(1 for d in self._inbox if d["kind"] == "pessoa" and d["unread"])

    @pyqtProperty(int, notify=tabsChanged)
    def peopleCount(self):
        return sum(1 for d in self._inbox if d["kind"] == "pessoa")

    @pyqtSlot()
    def goHome(self):
        self._view = {"kind": "home", "index": -1, "q": "in:inbox", "title": "Para você"}
        if self._inbox:
            self._applyInbox(self._inbox)
        else:
            self._showCached()
        self.refresh()

    @pyqtSlot(str)
    def openPile(self, key):
        if key in ("depois", "guardados"):
            self.gotoView(key)
            return
        titles = {k: t for k, t, _ in PILES}
        titles["porteiro"] = "Porteiro"
        self._view = {"kind": "pile", "index": -1, "q": "in:inbox", "title": titles.get(key, key), "key": key}
        self._applyInbox(self._inbox)

    def _showCached(self):
        ids = self.cache.get_list(self._view["q"])
        metas = self.cache.get_meta(ids)
        ordered = [metas[i] for i in ids if i in metas]
        if self._view["kind"] in ("home", "pile"):
            self._applyInbox(ordered)
            return
        self._threads = [self._decorate(m) for m in ordered]
        self.threadsChanged.emit()

    def _fetchList(self, q, max_results=50):
        """Busca a lista no Gmail e atualiza o cache (só baixa o que mudou)."""
        if q.startswith("@label:"):
            res = self.g.list_threads("", max_results, label_ids=[self._labelId(q[7:])])
        else:
            res = self.g.list_threads(q, max_results)
        items = res.get("threads", [])
        ids = [t["id"] for t in items]
        cached = self.cache.get_meta(ids)
        stale = [t["id"] for t in items if t["id"] not in cached or cached[t["id"]].get("v") != 2
                 or cached[t["id"]].get("historyId") != t.get("historyId")]
        fresh = []
        if stale:
            for t in self.pool_map(lambda tid: self.g.thread_meta(tid), stale):
                if t:
                    s = gmail.summarize_thread(t, self._account)
                    if s:
                        fresh.append(s)
                        self._learnContacts(t)
            self.cache.put_meta(fresh)
            cached.update({m["id"]: m for m in fresh})
        self.cache.put_list(q, ids)
        return [cached[i] for i in ids if i in cached]

    def pool_map(self, fn, items):
        # não usa o self.pool (já estamos dentro dele): um pool pequeno só para isto
        with ThreadPoolExecutor(max_workers=8) as ex:
            out = []
            for r in ex.map(lambda x: self._safe(fn, x), items):
                out.append(r)
            return out

    @staticmethod
    def _safe(fn, x):
        try:
            return fn(x)
        except gmail.AuthError:
            raise
        except Exception:
            return None

    @pyqtSlot()
    def refresh(self):
        if not self._logged:
            return
        self._gen += 1
        gen = self._gen
        v = dict(self._view)
        self._setBusy(True)

        def done(metas):
            self._setBusy(False)
            if gen != self._gen:
                return
            if v["kind"] in ("home", "pile"):
                self._applyInbox(metas)
            else:
                self._threads = [self._decorate(m) for m in metas]
                self.threadsChanged.emit()

        def fail(msg):
            self._setBusy(False)
            self._error(msg)
        mx = 100 if v["kind"] in ("home", "pile") else 50
        self._bg(lambda: self._fetchList(v["q"], mx), done, fail)

    @pyqtSlot()
    def syncAll(self):
        """Atualiza a caixa de entrada (tela principal, pilhas, avisos de e-mail novo)."""
        if not self._logged:
            return

        def work():
            metas = self._fetchList("in:inbox", 100)
            counts = {}
            for key, lbl in (("depois", LBL_LATER), ("guardados", LBL_KEEP)):
                try:
                    counts[key] = len(self.g.list_threads("", 100, label_ids=[self._labelId(lbl)]).get("threads", []))
                except RuntimeError:
                    pass
            return metas, counts

        def done(r):
            metas, counts = r
            self._labelCounts.update(counts)
            first = self._seen is None
            if first:
                self._seen = set()
            notify = []
            for m in metas:
                key = m["id"] + ":" + str(m.get("historyId"))
                if m.get("unread") and key not in self._seen:
                    self._seen.add(key)
                    if not first and not m.get("lastFromMe") and self._classify(m)[0] == "pessoa":
                        notify.append(m)
            if self._view["kind"] in ("home", "pile"):
                self._applyInbox(metas)
            else:
                self._inbox = [self._decorate(m) for m in metas]
                self.tabsChanged.emit()
            for m in notify[:4]:
                self._notify(m)
            self._updateTray()
        self._bg(work, done, lambda m: None)

    def _notify(self, m):
        subprocess.Popen(["notify-send", "-a", "Orbe Correio", "-i", APP_ICON,
                          m.get("from", ""), (m.get("subject", "") + "\n" + m.get("snippet", ""))[:220]],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def _learnContacts(self, t):
        for msg in t.get("messages", []):
            h = gmail.headers_of(msg)
            mine = "SENT" in msg.get("labelIds", [])
            for field in ("from", "to", "cc"):
                for name, addr in gmail.getaddresses([h.get(field, "")]):
                    addr = addr.lower()
                    if not addr or "noreply" in addr or "no-reply" in addr or addr == self._account.lower():
                        continue
                    c = self._contacts.setdefault(addr, {"name": "", "n": 0})
                    c["n"] += 1
                    if mine and field != "from":
                        c["sent"] = c.get("sent", 0) + 1
                    if name and not c["name"]:
                        c["name"] = name.strip('"')

    @pyqtSlot(str, result="QVariantList")
    def suggest(self, text):
        t = text.strip().lower()
        if len(t) < 1:
            return []
        out = [(v["n"], a, v["name"]) for a, v in self._contacts.items() if t in a or t in v["name"].lower()]
        out.sort(reverse=True)
        return [{"addr": a, "name": n, "label": (f"{n} <{a}>" if n else a)} for _, a, n in out[:6]]

    # ------------------------------------------------------------ abrir conversa
    @pyqtSlot(str)
    def openThread(self, tid):
        self._openThread = tid
        for t in self._threads:
            if t["id"] == tid and t.get("unread"):
                t["unread"] = False
                self.threadsChanged.emit()
                self._bg(lambda: self.g.modify_thread(tid, remove=["UNREAD"]), lambda _: self._recount())
                break

        def work():
            t = self.g.thread_full(tid)
            msgs = [gmail.parse_message(m, self._account) for m in t.get("messages", [])]
            # imagens embutidas (cid:) viram data: URLs
            for raw, m in zip(t.get("messages", []), msgs):
                for a in m["attachments"]:
                    if a["cid"] and f"cid:{a['cid']}" in m["html"] and a["size"] < 3_000_000:
                        try:
                            data = gmail.unb64url(a["data"]) if a["data"] else self.g.attachment(m["id"], a["id"])
                            import base64
                            m["html"] = m["html"].replace(f"cid:{a['cid']}", f"data:{a['mime']};base64,{base64.b64encode(data).decode()}")
                            a["inline"] = True
                        except Exception:
                            pass
                for a in m["attachments"]:
                    a.pop("data", None)
                m["attachments"] = [a for a in m["attachments"] if not a.get("inline")]
            return t, msgs

        def done(r):
            t, msgs = r
            if self._openThread != tid:
                return
            subject = msgs[0]["subject"] if msgs else ""
            self._threadData = {"id": tid, "subject": subject, "messages": msgs}
            labels = set()
            for m in t.get("messages", []):
                labels.update(m.get("labelIds", []))
            self.threadLoaded.emit({
                "id": tid, "subject": subject or "(sem assunto)", "count": len(msgs),
                "starred": "STARRED" in labels, "inbox": "INBOX" in labels,
                "html": self._threadHtml(subject, msgs),
                "participants": ", ".join(dict.fromkeys(m["from"] for m in msgs)),
            })
        self._bg(work, done)

    def _threadHtml(self, subject, msgs):
        t = self._theme
        items = []
        n = len(msgs)
        for i, m in enumerate(msgs):
            expanded = i == n - 1 or m["unread"]
            atts = "".join(
                f'<a class="att" href="https://orbe.correio/anexo/{m["id"]}/{a["id"]}/{QUrl.toPercentEncoding(a["name"]).data().decode()}">'
                f'<span class="ic">📎</span>{htmllib.escape(a["name"])}<span class="sz">{self._size(a["size"])}</span></a>'
                for a in m["attachments"] if a.get("id"))
            to = htmllib.escape(", ".join(gmail.short_name(x) for x in re.split(r",(?![^<]*>)", m["to"]) if x.strip()))
            items.append({
                "html": m["html"], "expanded": expanded,
                "head": (f'<div class="who"><span class="av" style="background:{self._color(m["fromAddr"])}">'
                         f'{htmllib.escape((m["from"] or "?")[0].upper())}</span><div class="names"><b>{htmllib.escape(m["from"])}</b>'
                         f'<span class="addr">{htmllib.escape(m["fromAddr"])}</span><div class="to">para {to}</div></div>'
                         f'<span class="date">{htmllib.escape(fmt_long(m["time"]))}</span></div>'
                         f'<div class="snip">{htmllib.escape(m["snippet"][:140])}</div>'),
                "atts": atts,
            })
        data = json.dumps(items).replace("</", "<\\/")
        return f"""<!doctype html><html><head><meta charset="utf-8">
<style>
:root {{ color-scheme: dark; }}
body {{ margin: 0; background: transparent; color: {t['fg']}; font: 14px/1.5 'Inter', 'Geist', sans-serif; }}
.wrap {{ max-width: 860px; margin: 0 auto; padding: 8px 28px 80px; }}
.msg {{ background: rgba(0,0,0,0.38); border-radius: 16px; margin: 10px 0; overflow: hidden; border: 1px solid rgba(255,255,255,0.10); }}
.msg.col {{ cursor: pointer; }}
.msg.col:hover {{ background: rgba(0,0,0,0.5); }}
.hd {{ padding: 14px 18px; cursor: pointer; }}
.who {{ display: flex; align-items: center; gap: 12px; }}
.av {{ width: 34px; height: 34px; border-radius: 50%; display: flex; align-items: center; justify-content: center; font-weight: 700; color: #fff; flex: none; }}
.names {{ flex: 1; min-width: 0; }}
.names b {{ font-weight: 600; }}
.addr {{ color: #c2c2c2; font-size: 12.5px; margin-left: 8px; }}
.to {{ color: #a3a3a3; font-size: 12.5px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }}
.date {{ color: #c2c2c2; font-size: 12.5px; white-space: nowrap; }}
.snip {{ color: #c2c2c2; margin: 4px 0 0 46px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }}
.msg:not(.col) .snip {{ display: none; }}
.msg.col .bd, .msg.col .atts {{ display: none; }}
.bd {{ background: #ffffff; color: #1d1f26; margin: 0 12px 12px; border-radius: 12px; padding: 18px 20px; overflow-x: auto; }}
.atts {{ display: flex; flex-wrap: wrap; gap: 8px; padding: 0 18px 16px; }}
.att {{ display: inline-flex; gap: 8px; align-items: center; padding: 8px 12px; border-radius: 10px; background: {t['s3']}; color: {t['fg']}; text-decoration: none; font-size: 13px; }}
.att:hover {{ background: {t['s4']}; }}
.att .sz {{ color: {t['fgDim']}; font-size: 12px; }}
</style></head><body><div class="wrap" id="w"></div>
<script>
const items = {data};
const w = document.getElementById('w');
items.forEach((it, i) => {{
  const box = document.createElement('div');
  box.className = 'msg' + (it.expanded ? '' : ' col');
  box.innerHTML = '<div class="hd">' + it.head + '</div><div class="bd"></div><div class="atts">' + it.atts + '</div>';
  const bd = box.querySelector('.bd');
  const sh = bd.attachShadow({{ mode: 'open' }});
  sh.innerHTML = '<style>:host{{all:initial;display:block;color:#1d1f26;font:14.5px/1.55 Inter,Arial,sans-serif;word-wrap:break-word}} img{{max-width:100%;height:auto}} a{{color:#1a66d6}} blockquote{{margin:8px 0 8px 4px;padding-left:12px;border-left:3px solid #d0d4dc;color:#555}} pre{{white-space:pre-wrap}}</style>' + it.html;
  sh.querySelectorAll('a[href]').forEach(a => a.setAttribute('target', '_blank'));
  box.querySelector('.hd').addEventListener('click', () => box.classList.toggle('col'));
  box.addEventListener('click', e => {{ if (box.classList.contains('col')) {{ box.classList.remove('col'); }} }});
  w.appendChild(box);
}});
const last = w.lastElementChild;
const firstOpen = w.querySelector('.msg:not(.col)');
if (firstOpen && firstOpen !== last) firstOpen.scrollIntoView();
window.expandAll = () => w.querySelectorAll('.msg').forEach(b => b.classList.remove('col'));
</script></body></html>"""

    @staticmethod
    def _size(n):
        n = n or 0
        if n >= 1 << 20:
            return f"{n / (1 << 20):.1f} MB"
        return f"{max(1, n // 1024)} KB"

    @staticmethod
    def _color(seed):
        palette = ["#0a84ff", "#30d158", "#ff9f0a", "#bf5af2", "#ff375f", "#64d2ff", "#ffd60a", "#ac8e68"]
        return palette[sum(map(ord, seed or "?")) % len(palette)]

    @pyqtSlot(str, str, str, bool)
    def attachment(self, mid, aid, name, open_it):
        name = QUrl.fromPercentEncoding(name.encode()) if "%" in name else name
        dest_dir = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True).stdout.strip() or os.path.join(HOME, "Downloads")
        os.makedirs(dest_dir, exist_ok=True)
        base, ext = os.path.splitext(os.path.basename(name) or "anexo")
        path = os.path.join(dest_dir, base + ext)
        k = 1
        while os.path.exists(path):
            path = os.path.join(dest_dir, f"{base} ({k}){ext}")
            k += 1

        def work():
            data = self.g.attachment(mid, aid)
            with open(path, "wb") as f:
                f.write(data)
            return path

        def done(p):
            self.toast.emit("Salvo em Downloads: " + os.path.basename(p), False)
            if open_it:
                subprocess.Popen(["xdg-open", p], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.toast.emit("Baixando " + os.path.basename(path) + "…", False)
        self._bg(work, done)

    # ------------------------------------------------------------ ações
    def _drop(self, tid):
        self._threads = [t for t in self._threads if t["id"] != tid]
        self._inbox = [t for t in self._inbox if t["id"] != tid]
        self.threadsChanged.emit()
        self.tabsChanged.emit()

    def _recount(self):
        self.tabsChanged.emit()
        self._updateTray()

    def _patchCache(self, tid, **kw):
        m = self.cache.get_meta([tid]).get(tid)
        if m:
            m.update(kw)
            m["historyId"] = ""     # força rebaixar na próxima sincronização
            self.cache.put_meta([m])

    def _act(self, tid, add=(), remove=(), drop=True, msg="", undo=None):
        snapshot = [dict(t) for t in self._threads]
        if drop:
            self._drop(tid)
        self._undo = undo
        if msg:
            self.toast.emit(msg, undo is not None)

        def work():
            r = self.g.modify_thread(tid, add=add, remove=remove)
            self._patchCache(tid)
            return r

        def fail(m):
            self._threads = snapshot
            self.threadsChanged.emit()
            self._error(m)
        self._bg(work, lambda _: self._recount(), fail)

    @pyqtSlot(str)
    def archive(self, tid):
        self._bump()
        self._act(tid, remove=["INBOX"], msg="Arquivado", undo=("modify", tid, ["INBOX"], []))

    @pyqtSlot(str)
    def unarchive(self, tid):
        self._act(tid, add=["INBOX"], drop=False, msg="De volta à caixa de entrada")

    @pyqtSlot(str)
    def trash(self, tid):
        self._bump()
        snapshot = [dict(t) for t in self._threads]
        self._drop(tid)
        self._undo = ("untrash", tid)
        self.toast.emit("Movido para a lixeira", True)

        def fail(m):
            self._threads = snapshot
            self.threadsChanged.emit()
            self._error(m)
        self._bg(lambda: self.g.trash_thread(tid), lambda _: self._recount(), fail)

    @pyqtSlot(str)
    def spam(self, tid):
        self._act(tid, add=["SPAM"], remove=["INBOX"], msg="Marcado como spam", undo=("modify", tid, ["INBOX"], ["SPAM"]))

    @pyqtSlot(str, bool)
    def setStar(self, tid, on):
        for t in self._threads:
            if t["id"] == tid:
                t["starred"] = on
        self.threadsChanged.emit()
        self._act(tid, add=["STARRED"] if on else [], remove=[] if on else ["STARRED"], drop=False)

    @pyqtSlot(str, bool)
    def setUnread(self, tid, on):
        for t in self._threads:
            if t["id"] == tid:
                t["unread"] = on
        self.threadsChanged.emit()
        self._act(tid, add=["UNREAD"] if on else [], remove=[] if on else ["UNREAD"], drop=False,
                  msg="Marcado como não lido" if on else "")

    @pyqtSlot(str, bool)
    def setImportant(self, tid, on):
        self._act(tid, add=["IMPORTANT"] if on else [], remove=[] if on else ["IMPORTANT"], drop=False,
                  msg="Marcado como importante" if on else "Não é importante")

    @pyqtSlot()
    def undo(self):
        u, self._undo = self._undo, None
        if not u:
            self.toast.emit("Nada para desfazer", False)
            return
        kind, tid = u[0], u[1]
        if kind == "modify":
            fn = lambda: self.g.modify_thread(tid, add=u[2], remove=u[3])
        elif kind == "untrash":
            fn = lambda: self.g.untrash_thread(tid)
        elif kind == "unsnooze":
            self.jobs["snoozed"].pop(tid, None)
            self._saveJobs()
            fn = lambda: self.g.modify_thread(tid, add=["INBOX"], remove=[self._labelId(LBL_SNOOZE)])
        else:
            return
        self.toast.emit("Desfeito", False)
        self._bg(fn, lambda _: self.refresh())

    # ------------------------------------------------------------ estilo Hey
    @pyqtSlot(str)
    def replyLater(self, tid):
        self._bump()
        def work():
            lid = self._labelId(LBL_LATER)
            self.g.modify_thread(tid, add=[lid], remove=["INBOX"])
            return lid
        self._drop(tid)
        self._labelCounts["depois"] = self._labelCounts.get("depois", 0) + 1
        self.toast.emit("Separado para responder depois", True)
        self._bg(work, lambda lid: setattr(self, "_undo", ("modify", tid, ["INBOX"], [lid])) or self._recount())

    @pyqtSlot(str)
    def keep(self, tid):
        self._bump()
        def work():
            lid = self._labelId(LBL_KEEP)
            self.g.modify_thread(tid, add=[lid], remove=["INBOX"])
            return lid
        self._drop(tid)
        self._labelCounts["guardados"] = self._labelCounts.get("guardados", 0) + 1
        self.toast.emit("Guardado para consulta", True)
        self._bg(work, lambda lid: setattr(self, "_undo", ("modify", tid, ["INBOX"], [lid])) or self._recount())

    @pyqtSlot(str)
    def doneLater(self, tid):
        """Tira de 'Responder depois'/'Guardados' (já resolvido)."""
        lbls = [self._labels.get(LBL_LATER), self._labels.get(LBL_KEEP)]
        self._drop(tid)
        self.toast.emit("Resolvido", False)
        self._bg(lambda: self.g.modify_thread(tid, remove=[l for l in lbls if l]), lambda _: self.syncAll())

    @pyqtSlot(str)
    def acceptSender(self, addr):
        scr = self.cfg["screener"]
        if addr in scr["blocked"]:
            scr["blocked"].remove(addr)
        if addr not in scr["accepted"]:
            scr["accepted"].append(addr)
        jsave(CONFIG, self.cfg)
        self.toast.emit("Aceito: " + addr, False)
        self._applyInbox(self._inbox)

    @pyqtSlot(str)
    def blockSender(self, addr):
        scr = self.cfg["screener"]
        if addr in scr["accepted"]:
            scr["accepted"].remove(addr)
        if addr not in scr["blocked"]:
            scr["blocked"].append(addr)
        jsave(CONFIG, self.cfg)
        self.toast.emit("Bloqueado: " + addr + " (vai direto para o arquivo)", False)
        self._applyInbox(self._inbox)

    @pyqtSlot(str, str)
    def saveDraft(self, key, data):
        """Guarda (data = JSON) ou apaga (data = "") o rascunho da conversa `key`."""
        d = jload(DRAFTS, {})
        if data:
            d[key] = {"d": data, "t": int(time.time())}
        else:
            d.pop(key, None)
        # rascunhos com mais de 30 dias somem
        d = {k: v for k, v in d.items() if time.time() - v.get("t", 0) < 30 * 86400}
        os.makedirs(os.path.dirname(DRAFTS), exist_ok=True)
        jsave(DRAFTS, d)

    @pyqtSlot(str, result=str)
    def loadDraft(self, key):
        return (jload(DRAFTS, {}).get(key) or {}).get("d", "")

    @pyqtSlot(str, result=str)
    def senderOf(self, tid):
        for d in self._threads + self._inbox:
            if d["id"] == tid:
                return d.get("senderAddr", "")
        return ""

    @pyqtSlot()
    def archiveAllHere(self):
        ids = [t["id"] for t in self._threads]
        if not ids:
            return
        self._threads = []
        self._inbox = [d for d in self._inbox if d["id"] not in set(ids)]
        self.threadsChanged.emit()
        self.tabsChanged.emit()
        self.toast.emit(f"{len(ids)} arquivados", False)
        self._bg(lambda: [self.g.modify_thread(t, remove=["INBOX", "UNREAD"]) for t in ids], lambda _: self._recount())

    # ------------------------------------------------------------ adiar
    @pyqtSlot(result="QVariantList")
    def snoozeOptions(self):
        return snooze_options()

    @pyqtSlot(str, result=int)
    def parseWhen(self, text):
        return parse_when(text)

    @pyqtSlot(int, result=str)
    def describeWhen(self, ts):
        return fmt_long(ts) if ts else ""

    @pyqtSlot(str, int)
    def snooze(self, tid, until):
        self._bump()
        if until <= time.time():
            self.toast.emit("Escolha um horário no futuro", False)
            return
        subj = next((t["subject"] for t in self._threads if t["id"] == tid), "")
        self.jobs["snoozed"][tid] = {"until": until, "subject": subj}
        self._saveJobs()
        self._drop(tid)
        self._undo = ("unsnooze", tid)
        self.toast.emit("Adiado até " + fmt_long(until), True)
        self._bg(lambda: self.g.modify_thread(tid, add=[self._labelId(LBL_SNOOZE)], remove=["INBOX"]), lambda _: self._recount())

    # ------------------------------------------------------------ lembrete "sem resposta"
    @pyqtSlot(str, int)
    def remindIfNoReply(self, tid, days):
        self.jobs["reminders"][tid] = {"at": int(time.time() + days * 86400), "since": int(time.time())}
        self._saveJobs()
        self.toast.emit(f"Te aviso se ninguém responder em {days} dia{'s' if days != 1 else ''}", False)

    @pyqtSlot(str)
    def cancelReminder(self, tid):
        if self.jobs["reminders"].pop(tid, None):
            self._saveJobs()
            self.toast.emit("Lembrete cancelado", False)

    def _runJobs(self):
        if not self._logged:
            return
        now = time.time()
        due_snooze = [tid for tid, j in self.jobs["snoozed"].items() if j["until"] <= now]
        due_send = [j for j in self.jobs["scheduled"] if j["when"] <= now]
        due_rem = [tid for tid, j in self.jobs["reminders"].items() if j["at"] <= now]
        if not (due_snooze or due_send or due_rem):
            return

        def work():
            back, sent, nudged = [], [], []
            for tid in due_snooze:
                try:
                    self.g.modify_thread(tid, add=["INBOX", "UNREAD"], remove=[self._labelId(LBL_SNOOZE)])
                    back.append(tid)
                except RuntimeError:
                    pass
            for j in due_send:
                try:
                    self.g.send_raw(gmail.unb64url(j["raw"]), j.get("threadId"))
                    sent.append(j)
                except RuntimeError:
                    pass
            for tid in due_rem:
                try:
                    t = self.g.thread_meta(tid)
                    last = t["messages"][-1]
                    if "SENT" in last.get("labelIds", []):
                        self.g.modify_thread(tid, add=["INBOX", self._labelId(LBL_NOREPLY)])
                        nudged.append((tid, gmail.summarize_thread(t, self._account)))
                    else:
                        nudged.append((tid, None))
                except RuntimeError:
                    pass
            return back, sent, nudged

        def done(r):
            back, sent, nudged = r
            for tid in back:
                j = self.jobs["snoozed"].pop(tid, {})
                subprocess.Popen(["notify-send", "-a", "Orbe Correio", "-i", APP_ICON, "Voltou para a caixa de entrada", j.get("subject", "")])
            for j in sent:
                self.jobs["scheduled"] = [x for x in self.jobs["scheduled"] if x["id"] != j["id"]]
                self.sendState.emit(j["id"], "enviado")
                subprocess.Popen(["notify-send", "-a", "Orbe Correio", "-i", APP_ICON, "E-mail agendado enviado", j.get("subject", "")])
            for tid, s in nudged:
                self.jobs["reminders"].pop(tid, None)
                if s:
                    subprocess.Popen(["notify-send", "-a", "Orbe Correio", "-i", APP_ICON, "Ninguém respondeu ainda",
                                      s.get("subject", "") + " — quer cobrar?"])
            self._saveJobs()
            if back or nudged:
                self.syncAll()
        self._bg(work, done, lambda m: None)

    # ------------------------------------------------------------ escrever / enviar
    @pyqtSlot(str, str)
    def prepareReply(self, tid, mode):
        """mode: reply | all | forward. Responde com replyReady({to, cc, subject, …})."""
        td = getattr(self, "_threadData", None)
        if not td or td["id"] != tid or not td["messages"]:
            return
        msgs = td["messages"]
        last = msgs[-1]
        me = self._account.lower()
        subj = last["subject"] or td["subject"]
        if mode == "forward":
            subject = subj if subj.lower().startswith(("fwd:", "enc:")) else "Fwd: " + subj
            to, cc = "", ""
        else:
            subject = subj if subj.lower().startswith(("re:", "res:")) else "Re: " + subj
            ref = next((m for m in reversed(msgs) if not m["fromMe"]), last)
            if last["fromMe"]:
                to = last["to"]
                cc = last["cc"] if mode == "all" else ""
            else:
                to = ref["replyTo"] or f'{ref["from"]} <{ref["fromAddr"]}>'
                cc = ""
                if mode == "all":
                    pool = gmail.getaddresses([ref["to"], ref["cc"]])
                    toaddrs = {a.lower() for _, a in gmail.getaddresses([to])}
                    cc = ", ".join(f"{n} <{a}>" if n else a for n, a in pool
                                   if a and a.lower() != me and a.lower() not in toaddrs)
        self.replyReady.emit({"mode": mode, "threadId": tid if mode != "forward" else "", "to": to, "cc": cc,
                              "subject": subject, "quoteFrom": last["from"], "quoteDate": fmt_long(last["time"])})

    def _build(self, d):
        td = getattr(self, "_threadData", None)
        body = d.get("body", "")
        html_body = f'<div dir="ltr">{text_to_html(body)}</div>'
        text = body
        in_reply_to, references = "", ""
        attachments = list(d.get("files", []))
        mode = d.get("mode", "new")
        if self._signature and d.get("signature", True):
            html_body += f'<br><div class="gmail_signature">{self._signature}</div>'
        if td and mode in ("reply", "all", "forward") and td["messages"]:
            last = td["messages"][-1]
            if mode == "forward":
                hdr = (f"---------- Mensagem encaminhada ---------<br>De: {htmllib.escape(last['from'])} &lt;{htmllib.escape(last['fromAddr'])}&gt;<br>"
                       f"Data: {htmllib.escape(last['date'])}<br>Assunto: {htmllib.escape(last['subject'])}<br>Para: {htmllib.escape(last['to'])}<br><br>")
                html_body += f'<br><div class="gmail_quote">{hdr}{last["html"]}</div>'
                text += "\n\n---------- Mensagem encaminhada ---------\n" + last["text"]
                for a in last["attachments"]:
                    if a.get("id"):
                        p = os.path.join(DATA, "tmp", a["name"])
                        os.makedirs(os.path.dirname(p), exist_ok=True)
                        with open(p, "wb") as f:
                            f.write(self.g.attachment(last["id"], a["id"]))
                        attachments.append(p)
            else:
                in_reply_to = last["messageId"]
                references = last["references"]
                when = fmt_long(last["time"])
                html_body += (f'<br><div class="gmail_quote"><div dir="ltr">Em {htmllib.escape(when)}, {htmllib.escape(last["from"])} '
                              f'&lt;{htmllib.escape(last["fromAddr"])}&gt; escreveu:<br></div>'
                              f'<blockquote class="gmail_quote" style="margin:0 0 0 .8ex;border-left:1px #ccc solid;padding-left:1ex">{last["html"]}</blockquote></div>')
                text += f"\n\nEm {when}, {last['from']} <{last['fromAddr']}> escreveu:\n" + "\n".join("> " + l for l in last["text"].splitlines())
        raw = gmail.build_message(self._account, self._name, d.get("to", ""), d.get("cc", ""), d.get("bcc", ""),
                                  d.get("subject", ""), text, html_body, in_reply_to, references, attachments)
        return raw

    @pyqtSlot("QVariantMap", result=str)
    def send(self, d):
        d = dict(d)
        if not gmail.addresses(d.get("to", "") + "," + d.get("cc", "") + "," + d.get("bcc", "")):
            self.toast.emit("Falta o destinatário", False)
            return ""
        sid = "s" + str(int(time.time() * 1000))
        tid = d.get("threadId") or None
        remind = int(d.get("remindDays", 0) or 0)
        when = int(d.get("when", 0) or 0)

        def build():
            return self._build(d)

        def built(raw):
            if when:
                self.jobs["scheduled"].append({"id": sid, "when": when, "raw": gmail.b64url(raw), "threadId": tid,
                                               "subject": d.get("subject", ""), "to": d.get("to", "")})
                self._saveJobs()
                self.sendState.emit(sid, "agendado")
                self.toast.emit("Agendado para " + fmt_long(when), False)
                return
            timer = QTimer(self, singleShot=True, interval=int(self.cfg.get("undoSeconds", 10)) * 1000)
            self._pending[sid] = (raw, tid, timer, remind)
            timer.timeout.connect(lambda: self._reallySend(sid))
            timer.start()
            self.sendState.emit(sid, "pendente")
        self._bg(build, built)
        return sid

    def _reallySend(self, sid):
        p = self._pending.pop(sid, None)
        if not p:
            return
        raw, tid, timer, remind = p

        def done(r):
            self.sendState.emit(sid, "enviado")
            self.toast.emit("Enviado", False)
            self.play("message")
            newtid = r.get("threadId") or tid
            if remind and newtid:
                self.remindIfNoReply(newtid, remind)
            if self._openThread and self._openThread == newtid:
                self.openThread(newtid)

        def fail(m):
            self.sendState.emit(sid, "erro")
            self.toast.emit("Não enviou: " + amigavel(m) + ". O rascunho voltou.", False)
        self._bg(lambda: self.g.send_raw(raw, tid), done, fail)

    @pyqtSlot(str, result=bool)
    def cancelSend(self, sid):
        p = self._pending.pop(sid, None)
        if p:
            p[2].stop()
            self.sendState.emit(sid, "cancelado")
            return True
        before = len(self.jobs["scheduled"])
        self.jobs["scheduled"] = [j for j in self.jobs["scheduled"] if j["id"] != sid]
        if len(self.jobs["scheduled"]) != before:
            self._saveJobs()
            self.sendState.emit(sid, "cancelado")
            return True
        return False

    @pyqtSlot(str)
    def sendNow(self, sid):
        p = self._pending.get(sid)
        if p:
            p[2].stop()
            self._reallySend(sid)

    def flushPending(self):
        """Ao sair: manda o que estava esperando o 'desfazer'."""
        for sid, (raw, tid, timer, remind) in list(self._pending.items()):
            timer.stop()
            try:
                self.g.send_raw(raw, tid)
            except Exception:
                pass
        self._pending.clear()

    @pyqtProperty("QVariantList", notify=threadsChanged)
    def scheduled(self):
        return [{"id": j["id"], "subject": j.get("subject", ""), "to": j.get("to", ""), "when": fmt_long(j["when"])}
                for j in sorted(self.jobs["scheduled"], key=lambda j: j["when"])]

    @pyqtSlot()
    def pickFiles(self):
        """Seletor do Orbe Arquivos (sem travar a janela); se o shell não
        responder, cai no seletor do Qt."""
        tool = os.path.join(HOME, ".config/hypr/scripts/orbe-escolher")

        def work():
            if not os.path.exists(tool):
                return None
            r = subprocess.run([tool, "--multiple", "--title", "Orbe Correio"], capture_output=True, text=True)
            if r.returncode == 0:
                return [l for l in r.stdout.splitlines() if l.strip()]
            return [] if r.returncode == 1 else None

        def done(files):
            if files is None:
                files, _ = QFileDialog.getOpenFileNames(None, "Anexar arquivos", HOME)
            if files:
                self.filesPicked.emit(files)
        self._bg(work, done)

    @pyqtProperty(int, constant=True)
    def undoSeconds(self):
        return int(self.cfg.get("undoSeconds", 10))

    @pyqtProperty(str, constant=True)
    def iconUrl(self):
        for p in (os.path.join(HOME, ".local/share/icons/hicolor/scalable/apps/orbe-correio.svg"),
                  os.path.join(HOME, ".local/share/orbe/icones/orbe-correio.svg")):
            if os.path.exists(p):
                return QUrl.fromLocalFile(p).toString()
        return ""

    # ------------------------------------------------------------ respostas prontas
    @pyqtProperty("QVariantList", notify=snippetsChanged)
    def snippets(self):
        return self._snippets

    @pyqtSlot(str, str)
    def saveSnippet(self, key, text):
        key = key.strip().lstrip(";").lower().replace(" ", "-")
        if not key:
            return
        self._snippets = [s for s in self._snippets if s["atalho"] != key] + [{"atalho": key, "texto": text}]
        self._snippets.sort(key=lambda s: s["atalho"])
        jsave(SNIPPETS, self._snippets)
        self.snippetsChanged.emit()

    @pyqtSlot(str)
    def deleteSnippet(self, key):
        self._snippets = [s for s in self._snippets if s["atalho"] != key]
        jsave(SNIPPETS, self._snippets)
        self.snippetsChanged.emit()

    # ------------------------------------------------------------ abas (edição)
    @pyqtSlot("QVariantList")
    def setTabs(self, tabs):
        clean = [{"name": t["name"].strip(), "q": t["q"].strip(), "notify": bool(t.get("notify"))}
                 for t in tabs if t.get("name", "").strip() and t.get("q", "").strip()]
        if not clean:
            return
        self.cfg["tabs"] = clean
        jsave(CONFIG, self.cfg)
        self.tabsChanged.emit()
        self.selectTab(0)
        self.syncAll()

    @pyqtSlot()
    def resetTabs(self):
        self.setTabs(DEFAULT_TABS)

    # ------------------------------------------------------------ IA
    @pyqtProperty(bool, constant=True)
    def aiAvailable(self):
        return os.path.exists(os.path.join(HOME, ".config/orbe/anthropic.key"))

    @pyqtSlot(str)
    def aiSummary(self, tid):
        td = getattr(self, "_threadData", None)
        if not td or td["id"] != tid:
            return
        import ia
        self._bg(lambda: ia.resumir(td["messages"]), lambda t: self.aiResult.emit("resumo", t, ""),
                 lambda m: self.aiResult.emit("resumo", "", m))

    @pyqtSlot(str, str, str)
    def aiDraft(self, tid, instruction, current):
        td = getattr(self, "_threadData", None)
        msgs = td["messages"] if td and tid and td["id"] == tid else []
        import ia
        self._bg(lambda: ia.rascunhar(msgs, instruction, current), lambda t: self.aiResult.emit("rascunho", t, ""),
                 lambda m: self.aiResult.emit("rascunho", "", m))

    # ------------------------------------------------------------ diversos
    @pyqtSlot(str)
    def openExternal(self, url):
        subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    @pyqtSlot(str)
    def openInGmail(self, tid):
        self.openExternal(f"https://mail.google.com/mail/u/{self._account}/#all/{tid}")

    @pyqtProperty("QVariantMap", notify=themeChanged)
    def theme(self):
        return self._theme

    def _checkTheme(self):
        t = load_theme()
        if t != self._theme:
            self._theme = t
            self.themeChanged.emit()

    def _updateTray(self):
        n = sum(1 for d in self._inbox if d.get("kind") == "pessoa" and d.get("unread"))
        try:   # a nova aba do Orbe Navegador mostra "Esperando você"
            os.makedirs(os.path.join(HOME, ".local/state/orbe"), exist_ok=True)
            jsave(os.path.join(HOME, ".local/state/orbe/correio.json"), {"pessoas": n, "t": int(time.time())})
        except OSError:
            pass
        if self.tray:
            self.tray.setToolTip(f"Orbe Correio · {n} não lidos" if n else "Orbe Correio")

    def saveState(self):
        jsave(os.path.join(DATA, "contatos.json"), self._contacts)


def main():
    hidden = "--hidden" in sys.argv
    sock = QLocalSocket()
    sock.connectToServer(SOCKET)
    if sock.waitForConnected(300):
        sock.write(b"hidden" if hidden else b"show")
        sock.waitForBytesWritten(300)
        return 0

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
    app.setApplicationName("orbe-correio")
    app.setDesktopFileName("orbe-correio")
    app.setWindowIcon(QIcon.fromTheme(APP_ICON))
    app.setQuitOnLastWindowClosed(False)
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

    def show():
        win.setProperty("visible", True)
        win.raise_()
        win.requestActivate()
    backend.showRequested.connect(show)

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

    if QSystemTrayIcon.isSystemTrayAvailable():
        tray = QSystemTrayIcon(QIcon.fromTheme(APP_ICON), app)
        menu = QMenu()
        a_open = QAction("Abrir", menu)
        a_open.triggered.connect(show)
        a_sync = QAction("Atualizar agora", menu)
        a_sync.triggered.connect(backend.syncAll)
        a_quit = QAction("Sair", menu)
        a_quit.triggered.connect(app.quit)
        for a in (a_open, a_sync, a_quit):
            menu.addAction(a)
        tray.setContextMenu(menu)
        tray.activated.connect(lambda r: show() if r == QSystemTrayIcon.ActivationReason.Trigger else None)
        tray.show()
        backend.tray = tray
        backend._updateTray()

    def quitting():
        backend.flushPending()
        backend.saveState()
    app.aboutToQuit.connect(quitting)
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
