#!/usr/bin/env python3
"""Fala com a máquina virtual pelo monitor do QEMU (iso/run-vm.sh).
    vm-cmd.py type "texto"      digita o texto (\\n = Enter)
    vm-cmd.py key ctrl-alt-f2   aperta uma combinação
    vm-cmd.py raw "comando"     comando do monitor (ex.: screendump /tmp/x.ppm)
"""
import os, socket, sys, time
W = os.environ.get("ORBE_ISO_DIR", os.path.expanduser("~/.cache/orbe-iso"))
KEYS = {" ": "spc", "\n": "ret", "-": "minus", "=": "equal", "/": "slash", ".": "dot", ",": "comma",
        ";": "semicolon", "'": "apostrophe", "\\": "backslash", "[": "bracket_left", "]": "bracket_right", "`": "grave_accent",
        "\t": "tab"}
SHIFT = {"_": "minus", "+": "equal", "?": "slash", ">": "dot", "<": "comma", ":": "semicolon", '"': "apostrophe",
         "|": "backslash", "{": "bracket_left", "}": "bracket_right", "~": "grave_accent",
         "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0"}
def send(cmds):
    s = socket.socket(socket.AF_UNIX); s.connect(os.path.join(W, "monitor.sock")); s.settimeout(1)
    try: s.recv(4096)
    except OSError: pass
    for c in cmds:
        s.sendall((c + "\n").encode()); time.sleep(0.03)
    time.sleep(0.2); s.close()
def key_of(ch):
    if ch.isalpha(): return ("shift-" if ch.isupper() else "") + ch.lower()
    if ch.isdigit(): return ch
    if ch in KEYS: return KEYS[ch]
    if ch in SHIFT: return "shift-" + SHIFT[ch]
    raise SystemExit(f"sem tecla para {ch!r}")
op, arg = sys.argv[1], sys.argv[2].encode().decode("unicode_escape")
if op == "type": send(["sendkey " + key_of(c) for c in arg])
elif op == "key": send(["sendkey " + arg])
else: send([arg])
