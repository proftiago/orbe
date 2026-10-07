"""Tradução das mensagens dos scripts: segue o idioma do sistema (LANG).
Os textos do código estão em português; em qualquer outro idioma usa a mesma
lista de traduções da interface (~/.config/quickshell/services/strings-en.json).
"""
import json
import os

LANG = (os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "en")[:2]
PT = LANG == "pt"
_EN = {}
if not PT:
    try:
        with open(os.path.join(os.environ.get("QS_CONFIG_PATH") or os.path.expanduser("~/.config/quickshell"), "services/strings-en.json")) as f:
            _EN = json.load(f)
    except (OSError, json.JSONDecodeError):
        pass


def _(s):
    return s if PT else _EN.get(s, s)
