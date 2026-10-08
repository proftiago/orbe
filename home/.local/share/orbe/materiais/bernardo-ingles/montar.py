#!/usr/bin/env python3
"""Monta o Caderno de Inglês do Bernardo: versão do aluno e do professor (PDF).

    python3 montar.py   ->  caderno-aluno.pdf, caderno-professor.pdf

O texto corre livre (cada assunto ocupa o espaço que precisa); cabeçalho e número
de página vêm do @page. As respostas ficam no próprio HTML: data-a nas lacunas
(.gap) e nos V/F (.tf), data-ok na alternativa certa (.opt) e <div class="prof">
para as notas do professor. A versão do aluno remove tudo isso.

O sumário é preenchido em duas passadas: gera o PDF, lê em que página cada
unidade começou (marcadores invisíveis) e gera de novo.
"""
import glob
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
base = open(os.path.join(HERE, "estilo.css.html"), encoding="utf-8").read()
partes = sorted(glob.glob(os.path.join(HERE, "[0-9][0-9]-*.html")))
corpo = "\n".join(open(p, encoding="utf-8").read() for p in partes)

FLOW = """
  @page { size: A4; margin: 21mm 16mm 17mm;
    @top-left { content: "FAST FLUENT IDIOMAS  ·  CADERNO DE INGLÊS"; font: 800 7pt Montserrat; letter-spacing: .14em; color: #1d2b4f; border-bottom: 1.2px solid #1d2b4f; vertical-align: bottom; padding-bottom: 5px; margin-bottom: 4mm; }
    @top-right { content: "%TAG%"; font: 700 7pt Montserrat; letter-spacing: .1em; color: %TAGCOLOR%; border-bottom: 1.2px solid #1d2b4f; vertical-align: bottom; padding-bottom: 5px; margin-bottom: 4mm; }
    @bottom-left { content: "Fast Fluent Idiomas — Material exclusivo para uso didático"; font: 7pt Inter; color: #9a9ea6; vertical-align: top; padding-top: 4mm; }
    @bottom-right { content: counter(page); font: 700 8pt Montserrat; color: #1d2b4f; vertical-align: top; padding-top: 4mm; } }
  @page :first { margin: 0; @top-left { content: none } @top-right { content: none } @bottom-left { content: none } @bottom-right { content: none } }
  body { font-size: 10pt; line-height: 1.5; }
  .cover { position: relative; width: 210mm; height: 297mm; break-after: page; overflow: hidden; }
  .unit { break-before: page; position: relative; }
  .unit p { text-align: justify; hyphens: auto; }
  .parte-capa { break-before: page; height: 240mm; display: flex; flex-direction: column; justify-content: center; padding: 0 8mm; border-left: 3px solid #c08a1e; }
  .parte-capa h1 { font-size: 34pt; font-weight: 800; color: #1d2b4f; margin: 4px 0 14px; letter-spacing: -.02em; }
  .parte-capa p { font-size: 11pt; line-height: 1.6; max-width: 140mm; }
  h2 { font-size: 21pt; }
  h3 { font-size: 11.5pt; margin: 16px 0 6px; break-after: avoid; }
  .resumo, .box, .tip, .err, table tr, svg, .ex .q, ol.items li, .two > div, .three > div { break-inside: avoid; }
  table { break-inside: auto; }
  .ex .q { break-after: avoid; }
  ol.small { padding-left: 18px; margin: 0 0 8px; } ol.small li { margin-bottom: 2px; }
  .exs { margin-top: 18px; border-top: 2px solid #1d2b4f; padding-top: 4px; }
  .exs::before { content: "EXERCÍCIOS"; display: block; font-family: Montserrat; font-weight: 800; font-size: 8pt; letter-spacing: .2em; color: #c08a1e; margin: 2px 0 10px; }
  .ex { margin-bottom: 16px; }
  ol.items li { margin-bottom: 8px; }
  .sumario td { padding: 3px 7px; } .sumario tr.parte td { font-family: Montserrat; font-weight: 800; font-size: 8pt; letter-spacing: .12em; text-transform: uppercase; color: #c08a1e; padding-top: 9px; }
  .pg { font-family: Montserrat; font-weight: 700; color: #1d2b4f; }
  .mk { position: absolute; left: 0; top: 0; font-size: 2pt; color: #fff; }
  .prof { display: none; }
"""
PROF = """
  .ans-gap { color: #2f7d4a; font-family: "Montserrat"; font-weight: 700; font-size: 8.8pt; text-align: center; height: auto; line-height: 13px; padding: 0 4px; }
  .opt.ok { color: #2f7d4a; font-weight: 700; }
  .opt.ok i { border: 1.6px solid #2f7d4a; background: #2f7d4a; color: #ffffff; font-weight: 800; }
  .ans-tf { color: #2f7d4a; font-family: "Montserrat"; font-weight: 800; font-size: 8pt; text-align: center; line-height: 13px; border-color: #2f7d4a !important; }
  .prof { display: block; font-size: 8.4pt; color: #2f7d4a; border-left: 2px solid #2f7d4a; padding: 2px 8px; margin: 6px 0 4px; break-inside: avoid; }
  .prof::before { content: "Professor: "; font-weight: 700; }
"""

def versao(prof, paginas):
    s = corpo
    # marcadores invisíveis para descobrir a página de cada unidade
    s = re.sub(r'(<section class="unit" id="(u\d+)">)', r'\1<span class="mk">@@\2@@</span>', s)
    s = re.sub(r'<span class="pg" data-for="(u\d+)"></span>',
               lambda m: f'<span class="pg">{paginas.get(m.group(1), "")}</span>', s)
    n = {"gap": 0, "opt": 0, "tf": 0}
    def gap(m):
        n["gap"] += 1
        st = m.group(2) or ""
        return f'<span class="{m.group(1)} ans-gap"{st}>{m.group(3)}</span>' if prof else f'<span class="{m.group(1)}"{st}></span>'
    s = re.sub(r'<span class="(gap(?: s| l)?)"( style="[^"]*")? data-a="([^"]*)"></span>', gap, s)
    def tf(m):
        n["tf"] += 1
        return f'<span class="tf ans-tf">{m.group(1)}</span>' if prof else '<span class="tf"></span>'
    s = re.sub(r'<span class="tf" data-a="([^"]*)"></span>', tf, s)
    def opt(m):
        n["opt"] += 1
        return '<span class="opt ok">' if prof else '<span class="opt">'
    s = re.sub(r'<span class="opt" data-ok>', opt, s)
    if not prof:
        s = re.sub(r'\s*<div class="prof">.*?</div>', "", s, flags=re.S)
    # conferência: nenhuma lacuna, V/F ou alternativa sem resposta
    sobra = re.findall(r'<span class="gap[^"]*"></span>', corpo)
    if sobra:
        sys.exit(f"{len(sobra)} lacuna(s) sem data-a")
    for li in re.findall(r"<li>.*?</li>", corpo, re.S):
        if 'class="opt"' in li and "data-ok" not in li:
            sys.exit("questão de alternativa sem data-ok: " + re.sub("<[^>]+>", "", li)[:60])
    tag, cor = ("PROFESSOR · GABARITO", "#2f7d4a") if prof else ("ALUNO · BERNARDO", "#1d2b4f")
    s = s.replace("{{CAPA_TAG}}", "CADERNO DO PROFESSOR" if prof else "CADERNO DO ALUNO")
    s = s.replace("{{CAPA_KICKER}}", ' · <span style="color:#2f7d4a">Com gabarito</span>' if prof else "")
    s = s.replace("{{CAPA_TEXTO}}",
        "<b>Versão do professor, com gabarito completo</b> do caderno do Bernardo — respostas em verde e notas de correção."
        if prof else
        "Caderno preparado para o <b>Bernardo</b> (7º ano): teoria completa, explicada passo a passo, com exemplos, dicas de prova e exercícios ao fim de cada assunto.")
    css = base.replace("@page { size: A4; margin: 0; }", "")
    css = css.replace("</style>", FLOW.replace("%TAG%", tag).replace("%TAGCOLOR%", cor) + (PROF if prof else "") + "</style>")
    titulo = "Fast Fluent — Bernardo — Caderno de Inglês — " + ("Professor" if prof else "Aluno")
    html = ('<!doctype html>\n<html lang="pt-BR">\n<head>\n<meta charset="utf-8">\n'
            f"<title>{titulo}</title>\n{css}\n</head>\n<body>\n{s}\n</body>\n</html>\n")
    return html, n

def pdf(nome, html):
    h = os.path.join(HERE, nome + ".html")
    p = os.path.join(HERE, nome + ".pdf")
    open(h, "w", encoding="utf-8").write(html)
    subprocess.run(["google-chrome-stable", "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                    f"--print-to-pdf={p}", "file://" + h], check=True, capture_output=True, timeout=180)
    return p

def ler_paginas(p):
    txt = subprocess.run(["pdftotext", "-layout", p, "-"], capture_output=True, text=True, check=True).stdout
    out = {}
    for i, pg in enumerate(txt.split("\f"), 1):
        for u in re.findall(r"@@(u\d+)@@", pg):
            out.setdefault(u, i)
    return out

for prof, nome in ((False, "caderno-aluno"), (True, "caderno-professor")):
    html, n = versao(prof, {})
    paginas = ler_paginas(pdf(nome, html))
    html, n = versao(prof, paginas)
    p = pdf(nome, html)
    if ler_paginas(p) != paginas:
        sys.exit("o sumário mudou a paginação")
    total = subprocess.run(["pdfinfo", p], capture_output=True, text=True).stdout
    total = re.search(r"Pages:\s+(\d+)", total).group(1)
    print(f"{nome}: {total} páginas · {n['gap']} lacunas, {n['opt']} alternativas, {n['tf']} V/F · unidades {paginas}")
