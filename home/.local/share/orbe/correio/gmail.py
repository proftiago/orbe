"""Conversa com o Gmail pela API oficial (só urllib, sem bibliotecas do Google).

Login: OAuth de app de desktop com PKCE e redirecionamento para 127.0.0.1
(o navegador abre, você autoriza, o código volta para um servidorzinho local).
Credencial do app: ~/.config/orbe/correio/cliente.json (criada no Google Cloud,
projeto "Aether Calendar"); o token fica em ~/.config/orbe/correio/token.json.
"""
import base64
import hashlib
import html
import json
import os
import re
import secrets
import socket
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from email.message import EmailMessage
from email.utils import formataddr, getaddresses, parseaddr, parsedate_to_datetime, make_msgid
from http.server import BaseHTTPRequestHandler, HTTPServer

HOME = os.path.expanduser("~")
CONF = os.path.join(HOME, ".config/orbe/correio")
CLIENT = os.path.join(CONF, "cliente.json")
TOKEN = os.path.join(CONF, "token.json")
SCOPES = "https://www.googleapis.com/auth/gmail.modify"
API = "https://gmail.googleapis.com/gmail/v1/users/me"


class AuthError(Exception):
    pass


def _write_private(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(data, f)
    os.replace(tmp, path)


def _client():
    c = json.load(open(CLIENT))
    return c.get("installed") or c.get("web")


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


def unb64url(s: str) -> bytes:
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


# ---------------------------------------------------------------- login
def login(open_browser, timeout=300):
    """Faz o login no navegador. open_browser(url) abre a página do Google."""
    c = _client()
    verifier = b64url(secrets.token_bytes(48))
    challenge = b64url(hashlib.sha256(verifier.encode()).digest())
    state = secrets.token_urlsafe(16)
    result = {}

    class H(BaseHTTPRequestHandler):
        def do_GET(self):
            q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            if q.get("state", [""])[0] != state:
                self.send_response(400); self.end_headers(); return
            result.update({k: v[0] for k, v in q.items()})
            ok = "code" in q
            body = ("<h2 style='font-family:sans-serif'>Pronto! Pode voltar para o Orbe Correio.</h2>" if ok
                    else "<h2 style='font-family:sans-serif'>Login cancelado.</h2>")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            self.wfile.write(body.encode())

        def log_message(self, *a):
            pass

    srv = HTTPServer(("127.0.0.1", 0), H)
    srv.timeout = 1
    redirect = f"http://127.0.0.1:{srv.server_port}"
    url = c["auth_uri"] + "?" + urllib.parse.urlencode({
        "client_id": c["client_id"], "redirect_uri": redirect, "response_type": "code",
        "scope": SCOPES, "access_type": "offline", "prompt": "consent",
        "code_challenge": challenge, "code_challenge_method": "S256", "state": state,
    })
    open_browser(url)
    end = time.time() + timeout
    while "code" not in result and "error" not in result and time.time() < end:
        srv.handle_request()
    srv.server_close()
    if "code" not in result:
        raise AuthError(result.get("error", "tempo esgotado"))
    tok = _post(c["token_uri"], {
        "code": result["code"], "client_id": c["client_id"], "client_secret": c["client_secret"],
        "redirect_uri": redirect, "grant_type": "authorization_code", "code_verifier": verifier,
    })
    tok["expires_at"] = time.time() + tok.get("expires_in", 3600) - 60
    _write_private(TOKEN, tok)
    return tok


def _post(url, form):
    req = urllib.request.Request(url, data=urllib.parse.urlencode(form).encode(), method="POST")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        raise AuthError(e.read().decode(errors="replace"))


def logout():
    try:
        tok = json.load(open(TOKEN))
        urllib.request.urlopen(urllib.request.Request(
            "https://oauth2.googleapis.com/revoke?token=" + urllib.parse.quote(tok.get("refresh_token") or tok["access_token"]),
            method="POST"), timeout=10)
    except Exception:
        pass
    try:
        os.remove(TOKEN)
    except OSError:
        pass


def has_token():
    return os.path.exists(TOKEN)


# ---------------------------------------------------------------- cliente
class Gmail:
    def __init__(self):
        self._lock = threading.Lock()
        self._tok = None

    def _token(self):
        with self._lock:
            if self._tok is None:
                if not os.path.exists(TOKEN):
                    raise AuthError("sem login")
                self._tok = json.load(open(TOKEN))
            if time.time() >= self._tok.get("expires_at", 0):
                c = _client()
                if not self._tok.get("refresh_token"):
                    raise AuthError("sem refresh_token")
                new = _post(c["token_uri"], {
                    "client_id": c["client_id"], "client_secret": c["client_secret"],
                    "refresh_token": self._tok["refresh_token"], "grant_type": "refresh_token",
                })
                self._tok.update(new)
                self._tok["expires_at"] = time.time() + new.get("expires_in", 3600) - 60
                _write_private(TOKEN, self._tok)
            return self._tok["access_token"]

    def call(self, method, path, params=None, body=None, retries=3):
        url = API + path
        if params:
            url += "?" + urllib.parse.urlencode(params, doseq=True)
        data = json.dumps(body).encode() if body is not None else None
        for attempt in range(retries):
            req = urllib.request.Request(url, data=data, method=method)
            req.add_header("Authorization", "Bearer " + self._token())
            if data is not None:
                req.add_header("Content-Type", "application/json")
            try:
                with urllib.request.urlopen(req, timeout=40) as r:
                    raw = r.read()
                    return json.loads(raw) if raw else {}
            except urllib.error.HTTPError as e:
                msg = e.read().decode(errors="replace")
                if e.code == 401 and attempt == 0:
                    with self._lock:
                        if self._tok:
                            self._tok["expires_at"] = 0
                    continue
                if e.code in (429, 500, 502, 503) and attempt < retries - 1:
                    time.sleep(1.5 * (attempt + 1))
                    continue
                if e.code in (400, 401) and "invalid_grant" in msg:
                    raise AuthError(msg)
                raise RuntimeError(f"Gmail {e.code}: {msg[:300]}")
            except (urllib.error.URLError, socket.timeout, ConnectionError) as e:
                if attempt < retries - 1:
                    time.sleep(2)
                    continue
                raise RuntimeError(f"sem conexão: {e}")

    # -- atalhos
    def profile(self):
        return self.call("GET", "/profile")

    def list_threads(self, q, max_results=50, page_token=None, label_ids=None):
        p = {"maxResults": max_results}
        if q:
            p["q"] = q
        if label_ids:
            p["labelIds"] = list(label_ids)
        if page_token:
            p["pageToken"] = page_token
        return self.call("GET", "/threads", p)

    def thread_meta(self, tid):
        return self.call("GET", f"/threads/{tid}", {"format": "metadata",
                         "metadataHeaders": ["From", "To", "Cc", "Subject", "Date", "Message-ID", "List-Unsubscribe", "Reply-To"]})

    def thread_full(self, tid):
        return self.call("GET", f"/threads/{tid}", {"format": "full"})

    def modify_thread(self, tid, add=(), remove=()):
        return self.call("POST", f"/threads/{tid}/modify", body={"addLabelIds": list(add), "removeLabelIds": list(remove)})

    def trash_thread(self, tid):
        return self.call("POST", f"/threads/{tid}/trash")

    def untrash_thread(self, tid):
        return self.call("POST", f"/threads/{tid}/untrash")

    def attachment(self, mid, aid):
        return unb64url(self.call("GET", f"/messages/{mid}/attachments/{aid}")["data"])

    def labels(self):
        return self.call("GET", "/labels").get("labels", [])

    def ensure_label(self, name):
        for l in self.labels():
            if l["name"] == name:
                return l["id"]
        return self.call("POST", "/labels", body={"name": name, "labelListVisibility": "labelShow",
                                                   "messageListVisibility": "show"})["id"]

    def send_raw(self, raw: bytes, thread_id=None):
        body = {"raw": b64url(raw)}
        if thread_id:
            body["threadId"] = thread_id
        return self.call("POST", "/messages/send", body=body)


# ---------------------------------------------------------------- leitura
def headers_of(msg):
    return {h["name"].lower(): h["value"] for h in msg.get("payload", {}).get("headers", [])}


def short_name(addr):
    name, email = parseaddr(addr)
    name = name.strip().strip('"')
    return name or email.split("@")[0]


def msg_time(msg):
    try:
        return int(msg.get("internalDate", 0)) // 1000
    except (TypeError, ValueError):
        return 0


def summarize_thread(t, me=""):
    """Resumo para a lista: remetentes, assunto, trecho, data, lida/estrela."""
    msgs = t.get("messages", [])
    if not msgs:
        return None
    first = headers_of(msgs[0])
    last = msgs[-1]
    labels = set()
    for m in msgs:
        labels.update(m.get("labelIds", []))
    names = []
    for m in msgs:
        h = headers_of(m)
        frm = h.get("from", "")
        n = "eu" if me and me.lower() in frm.lower() else short_name(frm)
        if n not in names:
            names.append(n)
    others = [n for n in names if n != "eu"]
    who = ", ".join(others[-3:]) if others else ("eu → " + short_name(headers_of(msgs[0]).get("to", "")))
    unread = any("UNREAD" in m.get("labelIds", []) for m in msgs)
    # quem escreveu (a última mensagem que não é minha), para classificar
    sender = next((headers_of(m) for m in reversed(msgs) if not (me and me.lower() in headers_of(m).get("from", "").lower())), None)
    s_name, s_addr = parseaddr((sender or {}).get("from", ""))
    list_unsub = any("list-unsubscribe" in headers_of(m) for m in msgs)
    return {
        "v": 2,
        "senderName": s_name.strip().strip('"'),
        "senderAddr": s_addr.lower(),
        "listUnsub": list_unsub,
        "fromMeOnly": sender is None,
        "id": t["id"],
        "historyId": t.get("historyId", ""),
        "subject": first.get("subject", "") or "(sem assunto)",
        "from": who,
        "fromAddr": parseaddr(headers_of(last).get("from", ""))[1],
        "count": len(msgs),
        "snippet": html.unescape(last.get("snippet", "")),
        "time": msg_time(last),
        "unread": unread,
        "starred": "STARRED" in labels,
        "important": "IMPORTANT" in labels,
        "inbox": "INBOX" in labels,
        "labels": sorted(labels),
        "lastFromMe": "SENT" in last.get("labelIds", []),
    }


def _decode(part):
    data = part.get("body", {}).get("data")
    if not data:
        return ""
    raw = unb64url(data)
    charset = "utf-8"
    for h in part.get("headers", []):
        if h["name"].lower() == "content-type":
            m = re.search(r'charset="?([\w-]+)', h["value"], re.I)
            if m:
                charset = m.group(1)
    try:
        return raw.decode(charset, errors="replace")
    except LookupError:
        return raw.decode("utf-8", errors="replace")


def _walk(part, out):
    mt = part.get("mimeType", "")
    hdrs = {h["name"].lower(): h["value"] for h in part.get("headers", [])}
    fname = part.get("filename") or ""
    body = part.get("body", {})
    if mt.startswith("multipart/"):
        parts = part.get("parts", [])
        if mt == "multipart/alternative":
            # fica com a melhor versão (html) mas guarda o texto também
            for p in parts:
                _walk(p, out)
        else:
            for p in parts:
                _walk(p, out)
        return
    cid = hdrs.get("content-id", "").strip("<>")
    if fname or (body.get("attachmentId") and not mt.startswith("text/")):
        out["attachments"].append({
            "name": fname or ("imagem" if mt.startswith("image/") else "anexo"),
            "mime": mt, "size": body.get("size", 0), "id": body.get("attachmentId", ""),
            "cid": cid, "inline": bool(cid) and "inline" in hdrs.get("content-disposition", "inline"),
            "data": body.get("data", ""),
        })
        return
    if mt == "text/html":
        out["html"] += _decode(part)
    elif mt == "text/plain":
        out["text"] += _decode(part)


TRACKER = re.compile(r'<img[^>]+(?:width=["\']?1["\']?[^>]+height=["\']?1["\']?|height=["\']?1["\']?[^>]+width=["\']?1["\']?)[^>]*>', re.I)


def text_to_html(t):
    t = html.escape(t)
    t = re.sub(r"(https?://[^\s<]+)", r'<a href="\1">\1</a>', t)
    return f'<div style="white-space:pre-wrap;font-family:inherit">{t}</div>'


def parse_message(m, me=""):
    h = headers_of(m)
    out = {"html": "", "text": "", "attachments": []}
    _walk(m.get("payload", {}), out)
    body = out["html"] or text_to_html(out["text"])
    body = TRACKER.sub("", body)
    frm = h.get("from", "")
    return {
        "id": m["id"],
        "from": short_name(frm),
        "fromAddr": parseaddr(frm)[1],
        "fromMe": bool(me) and me.lower() in frm.lower(),
        "to": h.get("to", ""),
        "cc": h.get("cc", ""),
        "replyTo": h.get("reply-to", ""),
        "subject": h.get("subject", ""),
        "date": h.get("date", ""),
        "time": msg_time(m),
        "messageId": h.get("message-id", ""),
        "references": h.get("references", ""),
        "snippet": html.unescape(m.get("snippet", "")),
        "unread": "UNREAD" in m.get("labelIds", []),
        "html": body,
        "text": out["text"] or re.sub(r"<[^>]+>", " ", out["html"]),
        "attachments": out["attachments"],
    }


# ---------------------------------------------------------------- envio
def build_message(me_addr, me_name, to, cc, bcc, subject, text, html_body=None,
                  in_reply_to="", references="", attachments=()):
    msg = EmailMessage()
    msg["From"] = formataddr((me_name, me_addr)) if me_name else me_addr
    msg["To"] = to
    if cc:
        msg["Cc"] = cc
    if bcc:
        msg["Bcc"] = bcc
    msg["Subject"] = subject
    msg["Message-ID"] = make_msgid(domain=me_addr.split("@")[-1] if "@" in me_addr else None)
    if in_reply_to:
        msg["In-Reply-To"] = in_reply_to
        msg["References"] = (references + " " + in_reply_to).strip()
    msg.set_content(text)
    if html_body:
        msg.add_alternative(html_body, subtype="html")
    import mimetypes
    for path in attachments:
        ctype, _ = mimetypes.guess_type(path)
        maintype, subtype = (ctype or "application/octet-stream").split("/", 1)
        with open(path, "rb") as f:
            msg.add_attachment(f.read(), maintype=maintype, subtype=subtype, filename=os.path.basename(path))
    return msg.as_bytes()


def addresses(s):
    return [a for _, a in getaddresses([s]) if a]
