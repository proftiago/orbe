#!/usr/bin/env python3
"""Ponte Alexa -> TV Philco.

Finge ser uma central Philips Hue (v1) na rede local: o Echo descobre os
"aparelhos" abaixo como lâmpadas, e ligar/desligar cada um vira um comando
adb na TV. Precisa da porta 80 (TCP) e 1900 (UDP, SSDP) liberadas para a LAN.
"""
import json, re, socket, struct, subprocess, threading, time, hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TV = "192.168.1.20:5555"
LOG = lambda *a: print(time.strftime("%H:%M:%S"), *a, flush=True)

# nome dito para a Alexa -> app a abrir (None = só liga/desliga a TV)
APARELHOS = {
    "1": ("TV", None),
    "2": ("YouTube", "com.google.android.youtube.tv"),
    "3": ("Globoplay", "com.globo.globotv"),
    "4": ("Disney", "com.disney.disneyplus"),
    "5": ("Max", "com.wbd.stream"),
}

def adb(*cmd, t=10):
    subprocess.run(["adb", "connect", TV], capture_output=True, timeout=t)
    r = subprocess.run(["adb", "-s", TV, "shell", *cmd], capture_output=True, text=True, timeout=t)
    return r.stdout

def tv_ligada():
    try: return "mWakefulness=Awake" in adb("dumpsys power | grep -m1 mWakefulness")
    except Exception: return False

def acao(lid, on):
    nome, app = APARELHOS[lid]
    LOG(f"{nome} -> {'ligar' if on else 'desligar'}")
    try:
        if on:
            if not tv_ligada(): adb("input keyevent KEYCODE_WAKEUP"); time.sleep(1.5)
            if app: adb(f"monkey -p {app} -c android.intent.category.LEANBACK_LAUNCHER 1")
        else:
            adb("input keyevent KEYCODE_SLEEP")
    except Exception as e:
        LOG("erro:", e)

def meu_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try: s.connect((TV.split(":")[0], 9)); return s.getsockname()[0]
    finally: s.close()

def mac():
    ip = meu_ip()
    for l in subprocess.run(["ip", "-o", "addr"], capture_output=True, text=True).stdout.splitlines():
        if f" {ip}/" in l:
            dev = l.split()[1]
            return open(f"/sys/class/net/{dev}/address").read().strip()
    return "02:00:00:00:00:01"

MAC = mac(); MACH = MAC.replace(":", "")
BRIDGEID = (MACH[:6] + "FFFE" + MACH[6:]).upper()
UUID = "2f402f80-da50-11e1-9b23-" + MACH

def luz(lid):
    nome, app = APARELHOS[lid]
    on = tv_ligada() if app is None else False
    uid = hashlib.md5(nome.encode()).hexdigest()
    return {"state": {"on": on, "bri": 254, "alert": "none", "mode": "homeautomation", "reachable": True},
            "type": "Dimmable light", "name": nome, "modelid": "LWB010", "manufacturername": "Philips",
            "productname": "Hue white lamp", "uniqueid": ":".join(uid[i:i+2] for i in range(0, 16, 2)) + "-0b",
            "swversion": "1.46.13_r26312"}

def config():
    ip = meu_ip()
    return {"name": "Orbe", "bridgeid": BRIDGEID, "mac": MAC, "ipaddress": ip, "modelid": "BSB002",
            "swversion": "1941132080", "apiversion": "1.41.0", "dhcp": True, "linkbutton": True,
            "zigbeechannel": 15, "factorynew": False, "replacesbridgeid": None, "datastoreversion": "98"}

def descricao():
    ip = meu_ip()
    return f"""<?xml version="1.0" encoding="UTF-8" ?>
<root xmlns="urn:schemas-upnp-org:device-1-0">
<specVersion><major>1</major><minor>0</minor></specVersion>
<URLBase>http://{ip}:80/</URLBase>
<device>
<deviceType>urn:schemas-upnp-org:device:Basic:1</deviceType>
<friendlyName>Orbe ({ip})</friendlyName>
<manufacturer>Royal Philips Electronics</manufacturer>
<manufacturerURL>http://www.philips.com</manufacturerURL>
<modelDescription>Philips hue Personal Wireless Lighting</modelDescription>
<modelName>Philips hue bridge 2015</modelName>
<modelNumber>BSB002</modelNumber>
<modelURL>http://www.meethue.com</modelURL>
<serialNumber>{MACH}</serialNumber>
<UDN>uuid:{UUID}</UDN>
</device>
</root>"""

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def resp(self, obj, ctype="application/json"):
        b = (obj if isinstance(obj, str) else json.dumps(obj)).encode()
        self.send_response(200); self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def corpo(self):
        n = int(self.headers.get("Content-Length") or 0)
        try: return json.loads(self.rfile.read(n) or b"{}")
        except Exception: return {}
    def do_GET(self):
        p = self.path.rstrip("/")
        LOG("GET", p, self.client_address[0])
        if p == "/description.xml": return self.resp(descricao(), "text/xml")
        m = re.fullmatch(r"/api/[^/]+/lights/(\d+)", p)
        if m and m[1] in APARELHOS: return self.resp(luz(m[1]))
        if re.fullmatch(r"/api/[^/]+/lights", p): return self.resp({k: luz(k) for k in APARELHOS})
        if re.fullmatch(r"/api/[^/]+/config|/api/config", p): return self.resp(config())
        if re.fullmatch(r"/api/[^/]+", p):
            return self.resp({"lights": {k: luz(k) for k in APARELHOS}, "config": config(), "groups": {}, "scenes": {}, "schedules": {}, "sensors": {}, "rules": {}})
        self.resp([])
    def do_POST(self):
        LOG("POST", self.path, self.client_address[0]); self.corpo()
        if self.path.rstrip("/") == "/api": return self.resp([{"success": {"username": "orbeAlexaPonte0000000000000000000"}}])
        self.resp([])
    def do_PUT(self):
        m = re.fullmatch(r"/api/[^/]+/lights/(\d+)/state", self.path.rstrip("/"))
        d = self.corpo(); LOG("PUT", self.path, d)
        if not m or m[1] not in APARELHOS: return self.resp([])
        lid = m[1]; out = []
        if "on" in d:
            threading.Thread(target=acao, args=(lid, bool(d["on"])), daemon=True).start()
            out.append({"success": {f"/lights/{lid}/state/on": bool(d["on"])}})
        for k in ("bri", "ct", "xy", "hue", "sat"):
            if k in d: out.append({"success": {f"/lights/{lid}/state/{k}": d[k]}})
        self.resp(out)

def ssdp():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(("", 1900))
    s.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, struct.pack("4sl", socket.inet_aton("239.255.255.250"), socket.INADDR_ANY))
    while True:
        data, addr = s.recvfrom(2048)
        txt = data.decode(errors="ignore")
        if "M-SEARCH" not in txt or "ssdp:discover" not in txt: continue
        st = re.search(r"(?im)^ST:\s*(.+?)\s*$", txt); st = st[1] if st else ""
        if not any(x in st.lower() for x in ("ssdp:all", "upnp:rootdevice", "device:basic:1")): continue
        LOG("descoberta de", addr[0], st)
        ip = meu_ip()
        for st_r, usn in (("upnp:rootdevice", f"uuid:{UUID}::upnp:rootdevice"),
                          (f"uuid:{UUID}", f"uuid:{UUID}"),
                          ("urn:schemas-upnp-org:device:basic:1", f"uuid:{UUID}")):
            msg = ("HTTP/1.1 200 OK\r\nHOST: 239.255.255.250:1900\r\nEXT:\r\nCACHE-CONTROL: max-age=100\r\n"
                   f"LOCATION: http://{ip}:80/description.xml\r\nSERVER: Linux/3.14.0 UPnP/1.0 IpBridge/1.41.0\r\n"
                   f"hue-bridgeid: {BRIDGEID}\r\nST: {st_r}\r\nUSN: {usn}\r\n\r\n")
            s.sendto(msg.encode(), addr); time.sleep(0.05)

if __name__ == "__main__":
    threading.Thread(target=ssdp, daemon=True).start()
    LOG("ponte no ar em", meu_ip(), "bridgeid", BRIDGEID)
    ThreadingHTTPServer(("", 80), H).serve_forever()
