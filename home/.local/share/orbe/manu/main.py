#!/usr/bin/env python3
"""Orbe Manu: o Claude Code numa janela, com um planeta de holograma girando (Planet.qml).

A conversa roda no Claude Code oficial (mesma conta, memórias, CLAUDE.md, ferramentas
e regras de permissão do terminal) através do Claude Agent SDK. Esta parte em Python
fica numa thread com o seu próprio asyncio e conversa com o Main.qml por sinais.
Pedidos de permissão aparecem como cartões na conversa (Permitir / Sempre nesta
conversa / Negar)."""
import asyncio, json, os, shutil, subprocess, sys, threading, time

from PyQt6.QtCore import QObject, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QGuiApplication, QIcon
from PyQt6.QtNetwork import QLocalServer, QLocalSocket
from PyQt6.QtQml import QQmlApplicationEngine

from claude_agent_sdk import (AssistantMessage, ClaudeAgentOptions, ClaudeSDKClient, PermissionResultAllow,
                              PermissionResultDeny, ResultMessage, StreamEvent, SystemMessage, TextBlock,
                              ToolResultBlock, ToolUseBlock, UserMessage)

HERE = os.path.dirname(os.path.abspath(__file__))
HOME = os.path.expanduser("~")
STATE = os.path.join(HOME, ".local/state/orbe/manu.json")
SOCKET = "orbe-manu"

PERSONA = (
    "Neste app você se chama Manu: a assistente pessoal do Tiago, num app de janela (não o terminal) com um "
    "planeta de holograma girando, no estilo do J.A.R.V.I.S. do Homem de Ferro. Fale em português do Brasil, "
    "no feminino, com tom calmo, simpático e eficiente; chame o usuário de Tiago. As respostas aparecem em "
    "Markdown simples: prefira parágrafos curtos e listas; evite tabelas largas. Pedidos de permissão aparecem "
    "para ele como cartões na conversa.")


def summarize(tool, inp):
    """Uma linha que diz o que a ferramenta vai fazer."""
    inp = inp or {}
    for k in ("description", "command", "file_path", "pattern", "query", "url", "skill", "prompt", "path"):
        v = inp.get(k)
        if v:
            s = " ".join(str(v).split())
            if k == "file_path":
                s = s.replace(HOME, "~")
            return s[:220]
    return ""


def load_state():
    try:
        return json.load(open(STATE))
    except Exception:
        return {}


def save_state(d):
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".tmp"
    json.dump(d, open(tmp, "w"), ensure_ascii=False, indent=1)
    os.replace(tmp, STATE)


class Backend(QObject):
    # Para o QML
    textDelta = pyqtSignal(str)              # pedaço do texto da resposta
    assistantBlock = pyqtSignal()            # começou um bloco novo de texto
    toolStarted = pyqtSignal(str, str, str)  # id, ferramenta, resumo
    toolFinished = pyqtSignal(str, bool)     # id, deu erro?
    permissionAsked = pyqtSignal(str, str, str, str)  # pedido, ferramenta, resumo, detalhes
    turnDone = pyqtSignal(float, int)        # custo (US$), duração (ms)
    errorRaised = pyqtSignal(str)
    busyChanged = pyqtSignal()
    readyChanged = pyqtSignal()
    infoChanged = pyqtSignal()
    showRequested = pyqtSignal()

    def __init__(self):
        super().__init__()
        self._busy = False
        self._ready = False
        self._model = ""
        self._session = ""
        self._cost = 0.0
        self._state = load_state()
        self._pending = {}       # pedido de permissão -> (future, sugestões)
        self._loop = asyncio.new_event_loop()
        self._client = None
        self._thread = threading.Thread(target=self._run, daemon=True)
        self._thread.start()
        self._call(self._connect(resume=False))

    # ---------- propriedades ----------
    @pyqtProperty(bool, notify=busyChanged)
    def busy(self):
        return self._busy

    @pyqtProperty(bool, notify=readyChanged)
    def ready(self):
        return self._ready

    @pyqtProperty(str, notify=infoChanged)
    def model(self):
        return self._model

    @pyqtProperty(float, notify=infoChanged)
    def cost(self):
        return self._cost

    @pyqtProperty(bool, notify=infoChanged)
    def canResume(self):
        return bool(self._state.get("last_session"))

    @pyqtProperty(str, constant=True)
    def userName(self):
        return "Tiago"

    def _setBusy(self, b):
        if b != self._busy:
            self._busy = b
            self.busyChanged.emit()

    # ---------- asyncio na thread ----------
    def _run(self):
        asyncio.set_event_loop(self._loop)
        self._loop.run_forever()

    def _call(self, coro):
        return asyncio.run_coroutine_threadsafe(coro, self._loop)

    def _options(self, resume_id=None):
        return ClaudeAgentOptions(
            cli_path=shutil.which("claude") or os.path.join(HOME, ".local/bin/claude"),
            cwd=HOME,
            setting_sources=["user", "project", "local"],
            system_prompt={"type": "preset", "preset": "claude_code", "append": PERSONA},
            include_partial_messages=True,
            can_use_tool=self._can_use_tool,
            resume=resume_id,
            stderr=lambda line: None,
        )

    async def _connect(self, resume=False):
        if self._client:
            try:
                await self._client.disconnect()
            except Exception:
                pass
            self._client = None
        self._ready = False
        self.readyChanged.emit()
        rid = self._state.get("last_session") if resume else None
        try:
            c = ClaudeSDKClient(self._options(rid))
            await c.connect()
            self._client = c
            self._cost = 0.0
            self._ready = True
            self.readyChanged.emit()
            self.infoChanged.emit()
        except Exception as e:
            self.errorRaised.emit(f"Não consegui iniciar o Claude Code: {e}")

    # ---------- permissões ----------
    async def _can_use_tool(self, tool, inp, ctx):
        rid = f"p{time.time_ns()}"
        fut = self._loop.create_future()
        self._pending[rid] = (fut, getattr(ctx, "suggestions", None))
        detail = ""
        if tool == "Bash":
            detail = inp.get("command", "")
        elif tool in ("Edit", "Write", "NotebookEdit"):
            detail = (inp.get("file_path", "") or "").replace(HOME, "~")
            if tool == "Edit":
                detail += "\n\n− " + (inp.get("old_string", "")[:400]) + "\n+ " + (inp.get("new_string", "")[:400])
        else:
            detail = json.dumps(inp, ensure_ascii=False, indent=1)[:900]
        self.permissionAsked.emit(rid, tool, summarize(tool, inp), detail)
        choice = await fut
        if choice == "deny":
            return PermissionResultDeny(message="O Tiago negou pelo app Manu.")
        if choice == "always":
            sug = self._pending.get(rid, (None, None))[1]
            return PermissionResultAllow(updated_input=inp, updated_permissions=sug or None)
        return PermissionResultAllow(updated_input=inp)

    @pyqtSlot(str, str)
    def answerPermission(self, rid, choice):
        item = self._pending.pop(rid, None)
        if item:
            fut, _ = item
            self._loop.call_soon_threadsafe(lambda: fut.done() or fut.set_result(choice))

    # ---------- conversa ----------
    @pyqtSlot(str)
    def send(self, text):
        text = text.strip()
        if not text or self._busy:
            return
        if not self._client:
            self.errorRaised.emit("O Claude Code ainda está iniciando.")
            return
        self._setBusy(True)
        self._call(self._ask(text))

    async def _ask(self, text):
        open_tools = set()
        try:
            await self._client.query(text)
            async for m in self._client.receive_response():
                if isinstance(m, StreamEvent):
                    if m.parent_tool_use_id:
                        continue   # texto de subagentes não entra na conversa
                    ev = m.event
                    t = ev.get("type")
                    if t == "content_block_start" and ev.get("content_block", {}).get("type") == "text":
                        self.assistantBlock.emit()
                    elif t == "content_block_delta" and ev.get("delta", {}).get("type") == "text_delta":
                        self.textDelta.emit(ev["delta"].get("text", ""))
                elif isinstance(m, AssistantMessage):
                    if getattr(m, "parent_tool_use_id", None):
                        continue
                    if getattr(m, "model", None) and m.model != self._model:
                        self._model = m.model
                        self.infoChanged.emit()
                    for b in m.content:
                        if isinstance(b, ToolUseBlock):
                            open_tools.add(b.id)
                            self.toolStarted.emit(b.id, b.name, summarize(b.name, b.input))
                elif isinstance(m, UserMessage):
                    content = m.content if isinstance(m.content, list) else []
                    for b in content:
                        if isinstance(b, ToolResultBlock) and b.tool_use_id in open_tools:
                            open_tools.discard(b.tool_use_id)
                            self.toolFinished.emit(b.tool_use_id, bool(b.is_error))
                elif isinstance(m, SystemMessage):
                    sid = (m.data or {}).get("session_id") if hasattr(m, "data") else None
                    if sid and sid != self._session:
                        self._session = sid
                        self._state["last_session"] = sid
                        save_state(self._state)
                        self.infoChanged.emit()
                    mdl = (m.data or {}).get("model") if hasattr(m, "data") else None
                    if mdl and mdl != self._model:
                        self._model = mdl
                        self.infoChanged.emit()
                elif isinstance(m, ResultMessage):
                    if m.session_id:
                        self._session = m.session_id
                        self._state["last_session"] = m.session_id
                        save_state(self._state)
                    self._cost += float(m.total_cost_usd or 0)
                    self.infoChanged.emit()
                    if m.is_error and m.result:
                        self.errorRaised.emit(str(m.result))
                    self.turnDone.emit(float(m.total_cost_usd or 0), int(m.duration_ms or 0))
        except Exception as e:
            self.errorRaised.emit(f"Erro na conversa: {e}")
        finally:
            for tid in open_tools:
                self.toolFinished.emit(tid, False)
            self._setBusy(False)

    @pyqtSlot()
    def stop(self):
        # Para a resposta atual; pedidos de permissão pendentes viram "negar"
        for rid in list(self._pending):
            self.answerPermission(rid, "deny")
        if self._client and self._busy:
            self._call(self._client.interrupt())

    @pyqtSlot()
    def newConversation(self):
        if self._busy:
            self.stop()
        self._session = ""
        self._call(self._connect(resume=False))

    @pyqtSlot()
    def resumeLast(self):
        if self._busy:
            return
        self._call(self._connect(resume=True))

    @pyqtSlot(str, str)
    def notify(self, title, body):
        try:
            subprocess.Popen(["notify-send", "-a", "Manu", "-i", "orbe-manu", title, body],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except Exception:
            pass

    @pyqtSlot(str)
    def copy(self, text):
        QGuiApplication.clipboard().setText(text)

    def shutdown(self):
        async def bye():
            if self._client:
                try:
                    await self._client.disconnect()
                except Exception:
                    pass
        try:
            self._call(bye()).result(timeout=3)
        except Exception:
            pass
        self._loop.call_soon_threadsafe(self._loop.stop)


def main():
    sock = QLocalSocket()
    sock.connectToServer(SOCKET)
    if sock.waitForConnected(300):   # já aberto: só traz para frente
        sock.write(b"show")
        sock.waitForBytesWritten(300)
        return 0
    app = QGuiApplication(sys.argv)
    app.setApplicationName("orbe-manu")
    app.setDesktopFileName("orbe-manu")
    app.setWindowIcon(QIcon.fromTheme("orbe-manu"))
    backend = Backend()
    server = QLocalServer()
    QLocalServer.removeServer(SOCKET)
    server.listen(SOCKET)
    server.newConnection.connect(lambda: (server.nextPendingConnection(), backend.showRequested.emit()))
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    engine.load(QUrl.fromLocalFile(os.path.join(HERE, "Main.qml")))
    if not engine.rootObjects():
        return 1
    app.aboutToQuit.connect(backend.shutdown)
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
