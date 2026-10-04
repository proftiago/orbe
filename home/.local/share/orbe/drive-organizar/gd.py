"""Ajudante da API do Google Drive (usa o login do rclone "gdrive:").
Toda mudança fica registrada em log.jsonl para poder desfazer (desfazer.py)."""
import json, subprocess, urllib.request, urllib.parse, os, time

HERE = os.path.dirname(os.path.abspath(__file__))
LOG = os.path.join(HERE, "log.jsonl")
API = "https://www.googleapis.com/drive/v3/files"
_tok = None

def token():
    global _tok
    if _tok and _tok[1] > time.time() + 120:
        return _tok[0]
    subprocess.run(["rclone", "about", "gdrive:"], capture_output=True)      # renova o token se venceu
    t = json.loads(json.loads(subprocess.run(["rclone", "config", "dump"], capture_output=True, text=True).stdout)["gdrive"]["token"])
    exp = time.mktime(time.strptime(t["expiry"][:19], "%Y-%m-%dT%H:%M:%S")) - time.timezone
    _tok = (t["access_token"], exp if exp > time.time() else time.time() + 600)
    return _tok[0]

def call(method, url, body=None):
    for i in range(5):
        req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body is not None else None,
                                     headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req) as r:
                return json.loads(r.read() or b"{}")
        except urllib.error.HTTPError as e:
            if e.code in (403, 429, 500, 503) and i < 4:
                time.sleep(2 ** i); continue
            raise RuntimeError(f"{e.code} {e.read().decode()[:300]}")

def get(fid):
    return call("GET", f"{API}/{fid}?fields=id,name,mimeType,parents,trashed")

def children(pid):
    out, page = [], None
    while True:
        q = urllib.parse.urlencode({"q": f"'{pid}' in parents and trashed=false", "fields": "nextPageToken,files(id,name,mimeType,size,modifiedTime)", "pageSize": 1000, **({"pageToken": page} if page else {})})
        r = call("GET", f"{API}?{q}")
        out += r["files"]; page = r.get("nextPageToken")
        if not page: return out

def child(pid, name, folder=None):
    m = [f for f in children(pid) if f["name"] == name and (folder is None or (f["mimeType"] == "application/vnd.google-apps.folder") == folder)]
    if len(m) > 1: raise RuntimeError(f"nome repetido: {name}")
    return m[0]["id"] if m else None

def _log(entry):
    with open(LOG, "a") as f: f.write(json.dumps(entry, ensure_ascii=False) + "\n")

def mkdir(pid, name):
    fid = child(pid, name, True)
    if fid: return fid
    r = call("POST", API + "?fields=id", {"name": name, "mimeType": "application/vnd.google-apps.folder", "parents": [pid]})
    _log({"op": "mkdir", "id": r["id"], "name": name, "parent": pid})
    return r["id"]

def move(fid, newparent=None, newname=None):
    f = get(fid)
    old = f["parents"][0]
    params = {"fields": "id"}
    if newparent and newparent != old:
        params.update(addParents=newparent, removeParents=old)
    body = {"name": newname} if newname and newname != f["name"] else {}
    if len(params) == 1 and not body: return
    call("PATCH", f"{API}/{fid}?" + urllib.parse.urlencode(params), body)
    _log({"op": "move", "id": fid, "from": old, "to": newparent or old, "old_name": f["name"], "new_name": newname or f["name"]})

def trash(fid):
    f = get(fid)
    call("PATCH", f"{API}/{fid}?fields=id", {"trashed": True})
    _log({"op": "trash", "id": fid, "name": f["name"], "parent": f["parents"][0]})
