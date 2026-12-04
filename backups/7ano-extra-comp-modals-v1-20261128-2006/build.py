#!/usr/bin/env python3
"""Exercícios extras (Reavaliação Final 02/12, Inglês 7º ano): comparatives/superlatives + modal verbs.
Visual Curso Meta 10. Complementa ../7ano-final-0212. Genérico (capa com linha em branco).

python3 build.py            -> gera os 2 PDFs em out/
python3 build.py --drive    -> também copia para o Drive (Fast Fluent - Pedagógico/01. Inglês/02. 7º ano)
"""
import glob, os, re, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "out")
DRIVE = os.path.expanduser("~/Google Drive/02. Áreas/02. Fast Fluent - Pedagógico/01. Inglês/02. 7º ano")
TEMA = "Exercícios Extras - Comparatives, Superlatives e Modals - Inglês 7º ano"
os.makedirs(OUT, exist_ok=True)

FONTS = ('<link rel="stylesheet" href="https://fonts.googleapis.com/css2?'
         'family=Inter:wght@300;400;500;600;700&family=Source+Serif+4:ital,opsz,wght@0,8..60,300..700;1,8..60,400..600&display=swap">')

MODES = {
    "aluno": dict(ed="Caderno do Aluno", conf="", tag="Caderno do Aluno",
                  name=f"{TEMA} - Caderno do Aluno.pdf"),
    "prof": dict(ed="Caderno do Professor", conf=" — confidencial, uso do professor",
                 tag="Caderno do Professor · com gabarito",
                 name=f"{TEMA} - Caderno do Professor (com gabarito).pdf"),
}

# Sumário: marcador {{Pnn}} -> texto que aparece no topo da seção; a página real sai de um 1º build
SECOES = {"P00": "Como usar este caderno",
          "P01": "Lembrete: comparatives and superlatives", "P02": "Comparatives and superlatives: exercises",
          "P03": "Lembrete: modal verbs", "P04": "Modal verbs: exercises",
          "P05": "Mixed challenge"}


def paginas(pdf):
    n = int([l for l in subprocess.run(["pdfinfo", pdf], capture_output=True, text=True).stdout.splitlines()
             if l.startswith("Pages")][0].split()[-1])
    achou = {}
    for p in range(3, n + 1):
        t = " ".join(subprocess.run(["pdftotext", "-f", str(p), "-l", str(p), pdf, "-"],
                                    capture_output=True, text=True).stdout.split())
        for k, titulo in SECOES.items():
            if k != "P00" and "P00" not in achou:
                continue
            if k not in achou and titulo in t and (k == "P00" or p > achou["P00"]):
                achou[k] = p
    return achou


def build(mode, nums=None):
    m = MODES[mode]
    css = open(os.path.join(ROOT, "style.css")).read().replace("__ED__", m["ed"]).replace("__CONF__", m["conf"])
    body = "".join(open(f).read() for f in sorted(glob.glob(os.path.join(ROOT, "parts", "*.html"))))
    body = body.replace("__TAG__", m["tag"])
    if mode == "aluno":  # o PDF do aluno não leva as respostas nem escondidas
        body = re.sub(r'(<span class="b[^"]*">)[^<]*(</span>)', r'\1&nbsp;\2', body)
        body = re.sub(r'(<span class="w">).*?(</span>)', r'\1&nbsp;\2', body, flags=re.S)
        body = re.sub(r'<span class="cm">.*?</span>', '', body, flags=re.S)
        body = re.sub(r'<div class="t[ "].*?</div><!--/t-->', '', body, flags=re.S)
        body = body.replace('<span class="c">', '<span>')
    for k in SECOES:
        body = body.replace("{{%s}}" % k, str((nums or {}).get(k, "00")))
    html = (f'<!doctype html><html lang="en"><head><meta charset="utf-8">{FONTS}'
            f"<style>{css}</style></head><body class=\"{mode}\">{body}</body></html>")
    src = os.path.join(OUT, f"{mode}.html")
    open(src, "w").write(html)
    pdf = os.path.join(OUT, m["name"])
    subprocess.run(["google-chrome-stable", "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                    "--virtual-time-budget=15000", "--run-all-compositor-stages-before-draw",
                    f"--print-to-pdf={pdf}", "file://" + src],
                   check=True, stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    if nums is None:
        return build(mode, paginas(pdf))
    if len(nums) < len(SECOES):
        print("  AVISO: sumário sem página para", sorted(set(SECOES) - set(nums)))
    info = subprocess.run(["pdfinfo", pdf], capture_output=True, text=True).stdout
    pages = [l for l in info.splitlines() if l.startswith("Pages")][0].split()[-1]
    print(f"{mode}: {pages} páginas -> {m['name']}")
    if "--drive" in sys.argv:
        shutil.copy(pdf, DRIVE)


for mode in ([a for a in sys.argv[1:] if not a.startswith("--")] or MODES):
    build(mode)
