#!/usr/bin/env python3
"""Orbe Texto: editor de documentos no estilo do Word, com a cara do Orbe.

    orbe-texto [arquivo…]     abre (cada arquivo numa janela; .docx, .txt, .md, .html)

Interface em index.html/texto.js; a conversão .docx <-> HTML fica em docx_io.py.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "common"))
sys.path.insert(0, HERE)

from PyQt6.QtCore import pyqtSlot  # noqa: E402

import docx_io  # noqa: E402
from office import BaseBackend, OfficeApp, lang_pt  # noqa: E402

FILTERS_OPEN = ("Documentos (*.docx *.txt *.md *.markdown *.html *.htm);;Word (*.docx);;"
                "Texto (*.txt);;Markdown (*.md *.markdown);;Página da web (*.html *.htm);;Todos (*)")
FILTERS_SAVE = ("Documento do Word (*.docx);;PDF (*.pdf);;Texto sem formatação (*.txt);;"
                "Página da web (*.html)")


class TextoBackend(BaseBackend):
    current_path = ""

    @pyqtSlot(result=str)
    def startPath(self):
        return self.start_path

    @pyqtSlot(result=str)
    def openDialogDoc(self):
        return self.openDialog(FILTERS_OPEN)

    @pyqtSlot(str, result=str)
    def load(self, path):
        """Abre um arquivo -> {ok, path, name, html, settings} ou {error}."""
        try:
            ext = os.path.splitext(path)[1].lower()
            settings = dict(docx_io.DEFAULT_SETTINGS)
            if ext == ".docx":
                html, settings = docx_io.docx_to_html(path)
            elif ext in (".md", ".markdown"):
                html = docx_io.markdown_to_html(open(path, encoding="utf-8", errors="replace").read())
            elif ext in (".html", ".htm"):
                import re
                raw = open(path, encoding="utf-8", errors="replace").read()
                m = re.search(r"<body[^>]*>(.*)</body>", raw, re.S | re.I)
                html = m.group(1) if m else raw
            elif ext == ".doc":
                return json.dumps({"error": "doc"})
            else:
                html = docx_io.text_to_html(open(path, encoding="utf-8", errors="replace").read())
            self.current_path = path
            if ext in (".docx", ".txt", ".md", ".markdown", ".html", ".htm"):
                self.app.recent.add(path)
            return json.dumps({"ok": True, "path": path, "name": os.path.basename(path), "html": html,
                               "settings": settings, "editable": ext == ".docx"}, ensure_ascii=False)
        except Exception as e:
            return json.dumps({"error": str(e)})

    @pyqtSlot(str, str, str, result=str)
    def saveTo(self, path, html, settings):
        """Grava no formato pela extensão. PDF é feito pelo printPdf (JS)."""
        try:
            s = json.loads(settings or "{}")
            ext = os.path.splitext(path)[1].lower()
            tmp = path + ".orbe-tmp"
            if ext == ".docx":
                docx_io.html_to_docx(html, s, tmp)
            elif ext == ".txt" or ext == ".md":
                open(tmp, "w", encoding="utf-8").write(docx_io.html_to_text(html))
            elif ext in (".html", ".htm"):
                name = os.path.splitext(os.path.basename(path))[0]
                open(tmp, "w", encoding="utf-8").write(
                    f"<!doctype html><html><head><meta charset='utf-8'><title>{name}</title></head>"
                    f"<body style=\"font-family: {s.get('font', 'Calibri')}, sans-serif; max-width: 21cm; "
                    f"margin: 2cm auto\">{html}</body></html>")
            else:
                return json.dumps({"error": "formato"})
            os.replace(tmp, path)
            if ext == ".docx":
                self.current_path = path
            self.app.recent.add(path)
            return json.dumps({"ok": True, "path": path, "name": os.path.basename(path)}, ensure_ascii=False)
        except Exception as e:
            try:
                os.remove(path + ".orbe-tmp")
            except OSError:
                pass
            return json.dumps({"error": str(e)})

    @pyqtSlot(str, result=str)
    def saveAsDialog(self, suggested):
        return self.saveDialog(suggested, FILTERS_SAVE)

    @pyqtSlot(str, result=str)
    def pdfDialog(self, suggested):
        return self.saveDialog(suggested, "PDF (*.pdf)")


def main():
    app = OfficeApp("texto", "Orbe Texto", "orbe-texto", os.path.join(HERE, "index.html"), TextoBackend)
    sys.exit(app.run())


if __name__ == "__main__":
    main()
