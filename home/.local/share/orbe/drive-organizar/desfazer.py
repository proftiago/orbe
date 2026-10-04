"""Desfaz a organização do Drive: volta cada item ao lugar e ao nome de antes,
na ordem inversa (lê log.jsonl). Pastas criadas só são removidas se vazias.
  python3 desfazer.py
"""
import json, gd

ops = [json.loads(l) for l in open(gd.LOG)]
for op in reversed(ops):
    if op["op"] == "move":
        f = gd.get(op["id"])
        params = {"fields": "id"}
        if f["parents"][0] != op["from"]:
            params.update(addParents=op["from"], removeParents=f["parents"][0])
        import urllib.parse
        gd.call("PATCH", f"{gd.API}/{op['id']}?" + urllib.parse.urlencode(params), {"name": op["old_name"]})
        print("voltou:", op["new_name"], "→", op["old_name"])
    elif op["op"] == "mkdir":
        if not gd.children(op["id"]):
            gd.call("PATCH", f"{gd.API}/{op['id']}?fields=id", {"trashed": True})
            print("pasta criada removida:", op["name"])
open(gd.LOG + ".desfeito", "a").write(open(gd.LOG).read()); open(gd.LOG, "w").close()
