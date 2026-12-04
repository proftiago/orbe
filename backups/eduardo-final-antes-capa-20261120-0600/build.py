#!/usr/bin/env python3
"""Final Exam do Eduardo (8º ano): caderno + simulado, versões Aluno / Professor.

python3 build.py            -> gera os 4 PDFs em out/
python3 build.py --drive    -> também copia para o Drive (Eduardo e Tiago)
python3 build.py caderno    -> só o caderno (ou: simulado)
"""
import glob, os, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "out")
BASE = os.path.expanduser("~/Google Drive/02. Áreas/Alunos particulares")
DRIVES = [os.path.join(BASE, "Eduardo"), os.path.join(BASE, "Tiago")]
TEMA = "Eduardo - 8º ano Final Exam"
os.makedirs(OUT, exist_ok=True)

FONTS = ('<link rel="stylesheet" href="https://fonts.googleapis.com/css2?'
         'family=Inter:wght@300;400;500;600;700&family=Source+Serif+4:ital,opsz,wght@0,8..60,300..700;1,8..60,400..600&display=swap">')

DOCS = {
    "caderno": dict(src=lambda: "".join(open(f).read() for f in sorted(glob.glob(os.path.join(ROOT, "parts", "*.html")))),
                    modes={
                        "aluno": dict(ed="Caderno do Aluno", conf="", tag="Caderno do Aluno",
                                      name=f"Fast Fluent - Caderno do Aluno - {TEMA}.pdf"),
                        "prof": dict(ed="Caderno do Professor", conf=" — confidencial, uso do professor",
                                     tag="Caderno do Professor · com gabarito",
                                     name=f"Fast Fluent - Caderno do Professor (com gabarito) - {TEMA}.pdf")}),
    "simulado": dict(src=lambda: open(os.path.join(ROOT, "simulado.html")).read(),
                     modes={
                         "aluno": dict(ed="Simulado", conf="", tag="Simulado · Aluno",
                                       name=f"Fast Fluent - Simulado do Aluno - {TEMA}.pdf"),
                         "prof": dict(ed="Simulado · Professor", conf=" — confidencial, uso do professor",
                                      tag="Simulado · Professor · com gabarito",
                                      name=f"Fast Fluent - Simulado do Professor (com gabarito) - {TEMA}.pdf")}),
}


def build(doc, mode):
    m = DOCS[doc]["modes"][mode]
    css = open(os.path.join(ROOT, "style.css")).read()
    css = css.replace("__ED__", m["ed"]).replace("__CONF__", m["conf"])
    body = DOCS[doc]["src"]().replace("__TAG__", m["tag"])
    html = (f'<!doctype html><html lang="en"><head><meta charset="utf-8">{FONTS}'
            f"<style>{css}</style></head><body class=\"{mode}\">{body}</body></html>")
    src = os.path.join(OUT, f"{doc}-{mode}.html")
    open(src, "w").write(html)
    pdf = os.path.join(OUT, m["name"])
    subprocess.run(["google-chrome-stable", "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                    "--virtual-time-budget=15000", "--run-all-compositor-stages-before-draw",
                    f"--print-to-pdf={pdf}", "file://" + src],
                   check=True, stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    info = subprocess.run(["pdfinfo", pdf], capture_output=True, text=True).stdout
    pages = [l for l in info.splitlines() if l.startswith("Pages")][0].split()[-1]
    print(f"{doc}/{mode}: {pages} páginas -> {m['name']}")
    if "--drive" in sys.argv:
        for d in DRIVES:
            os.makedirs(d, exist_ok=True)
            shutil.copy(pdf, d)


args = [a for a in sys.argv[1:] if not a.startswith("--")]
for doc in (args or DOCS):
    for mode in DOCS[doc]["modes"]:
        build(doc, mode)
