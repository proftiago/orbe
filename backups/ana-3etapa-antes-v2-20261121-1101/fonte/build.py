#!/usr/bin/env python3
"""Caderno da Ana (7º ano) — revisão da prova de 04/11 + 3ª etapa (Unit 8). Aluna / Professor, PDF pelo Chrome."""
import os, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "out")
DRIVE = os.path.expanduser("~/Google Drive/02. Áreas/Alunos particulares/Ana")
TEMA = "Ana - 7º ano 3ª etapa"
os.makedirs(OUT, exist_ok=True)

FONTS = ('<link rel="stylesheet" href="https://fonts.googleapis.com/css2?'
         'family=Inter:wght@300;400;500;600;700&family=Source+Serif+4:ital,opsz,wght@0,8..60,300..700;1,8..60,400..600&display=swap">')

MODES = {
    "aluno": dict(ed="Caderno da Aluna", conf="", tag="Caderno da Aluna",
                  name=f"Fast Fluent - Caderno da Aluna - {TEMA}.pdf"),
    "prof": dict(ed="Caderno do Professor", conf=" — confidencial, uso do professor",
                 tag="Caderno do Professor · com gabarito",
                 name=f"Fast Fluent - Caderno do Professor (com gabarito) - {TEMA}.pdf"),
}


def build(mode):
    m = MODES[mode]
    css = open(os.path.join(ROOT, "style.css")).read()
    css = css.replace("__ED__", m["ed"]).replace("__CONF__", m["conf"])
    body = open(os.path.join(ROOT, "body.html")).read().replace("__TAG__", m["tag"])
    html = (f'<!doctype html><html lang="en"><head><meta charset="utf-8">{FONTS}'
            f"<style>{css}</style></head><body class=\"{mode}\">{body}</body></html>")
    src = os.path.join(OUT, f"{mode}.html")
    open(src, "w").write(html)
    pdf = os.path.join(OUT, m["name"])
    subprocess.run(["google-chrome-stable", "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                    "--virtual-time-budget=15000", "--run-all-compositor-stages-before-draw",
                    f"--print-to-pdf={pdf}", "file://" + src],
                   check=True, stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    pages = subprocess.run(["pdfinfo", pdf], capture_output=True, text=True).stdout
    pages = [l for l in pages.splitlines() if l.startswith("Pages")][0].split()[-1]
    print(f"{mode}: {pages} páginas -> {pdf}")
    if "--drive" in sys.argv:
        shutil.copy(pdf, DRIVE)


for mode in ([a for a in sys.argv[1:] if not a.startswith("--")] or MODES):
    build(mode)
