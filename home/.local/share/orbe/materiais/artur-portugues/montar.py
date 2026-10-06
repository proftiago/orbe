#!/usr/bin/env python3
"""Monta a apostila do Artur (Língua Portuguesa): versão do aluno e do professor.

    python3 montar.py   ->  apostila-aluno.html, apostila-professor.html

O estilo vem de estilo.css.html (o mesmo do caderno do Eduardo). A versão do
professor preenche as respostas na ordem em que aparecem e confere a contagem.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
style = open(os.path.join(HERE, "estilo.css.html"), encoding="utf-8").read()
body = open(os.path.join(HERE, "corpo.html"), encoding="utf-8").read()

def page(title, content, extra_style=""):
    return ('<!doctype html>\n<html lang="pt-BR">\n<head>\n<meta charset="utf-8">\n'
            f"<title>{title}</title>\n" + style.replace("</style>", extra_style + "</style>") +
            "\n</head>\n<body>\n" + content + "\n</body>\n</html>\n")

open(os.path.join(HERE, "apostila-aluno.html"), "w", encoding="utf-8").write(
    page("Fast Fluent — Artur — Português — Aluno", body))

# ---------------------------------------------------------------- gabarito
GAPS = [
    # U1 A
    "artigo", "substantivo", "adjetivo", "verbo", "advérbio", "preposição + artigo (crase)", "substantivo", "adjetivo",
    # U1 B
    "M", "S", "M", "S", "M", "S",
    # U1 C
    "advérbio", "conjunção", "numeral", "pronome", "interjeição", "preposição",
    # U2 A (ordem da grade: linha por linha)
    "FN", "FN", "FV", "FV", "FN", "FN",
    # U2 B
    "1", "simples", "2", "composto", "1", "simples", "3", "composto", "2", "composto", "1", "simples",
    # U3 A
    "jogadores", "chegou", "cansado", "longe", "escola", "tarde",
    # U3 B
    "SN", "SAdv", "SV", "SN", "SAdj", "SV",
    # U3 C
    "Os alunos da turma", "organizaram a feira", "Minha irmã mais nova", "adora chocolate",
    "O cachorro do vizinho", "latiu a noite toda",
    # U4 A
    "O professor", "simples", "Lucas e Marina", "composto", "(nós)", "oculto", "—", "indeterminado",
    "—", "oração sem sujeito", "—", "oração sem sujeito", "—", "indeterminado", "dúvidas", "simples (posposto)",
    # U5 A
    "PV", "PN", "PVN", "PN", "PV", "PVN",
    # U5 B
    "ficou", "escuro", "continua", "doente", "estavam", "ansiosos", "virou", "médico",
    # U5 C
    "O diretor da escola", "anunciou as férias", "os vencedores", "Muito felizes ficaram (nominal)",
    "Os estudantes", "chegaram cansados (verbo-nominal)",
    # U6 A
    "Que experiência incrível!", "2 orações · período composto", "os alunos da turma · núcleo: alunos",
    "predicado nominal", "predicado verbo-nominal", "oração sem sujeito", "pronome (indefinido)", "muito simpático",
    # U6 B
    "artigo", "adjunto adnominal", "substantivo", "núcleo do sujeito", "adjetivo", "adjunto adnominal",
    "verbo", "núcleo verbal do predicado", "adjetivo", "predicativo do sujeito",
]
OPTS = [1, 0, 0, 1, 0]                       # U4 B
TF = ["F", "V", "V", "F",                    # U2 C
      "V", "F", "F", "V"]                    # U4 C
NOTES = [
    (r"<td>6\. As crianças estão brincando no parque\.</td><td>.*?</tr>\s*</table>",
     "3 e 6: locução verbal (<i>vou viajar</i>, <i>estão brincando</i>) = 1 oração. 5: <i>quero</i> + <i>venha</i> = 2 orações."),
    (r"<td>8\. Surgiram dúvidas durante a aula\.</td>.*?</tr>\s*</table>",
     "7: verbo transitivo indireto + <i>se</i> → sujeito indeterminado. 8: sujeito posposto (<i>Quem surgiu? dúvidas</i>)."),
    (r"A turma toda .*?</li>\s*</ol>",
     "2 e 3: <i>fazer</i> (tempo) e <i>haver</i> (existir) são impessoais → singular. 4: sujeito posposto plural. 5: <i>turma</i> é singular."),
    (r"Os estudantes chegaram cansados\.</i>.*?</li>\s*</ol>",
     "2: ordem inversa — <i>Quem ficou muito feliz? os vencedores</i>. Aceite o predicado sem a classificação entre parênteses."),
    (r"Copie do texto um <b>sintagma adjetival</b>\..*?</li>\s*</ol>",
     "2: <i>O guia era muito simpático</i> | <i>e explicou cada obra com paciência</i>. 3: aceite também \"os alunos da turma (simples)\". 8: aceite \"animados\"."),
]

out = body
n = {"gap": 0, "opt": 0, "tf": 0}

def fill_gap(m):
    i = n["gap"]; n["gap"] += 1
    if i >= len(GAPS):
        sys.exit(f"faltou resposta para a lacuna {i + 1}")
    return f'<span class="{m.group(1)} ans-gap">{GAPS[i]}</span>'
out = re.sub(r'<span class="(gap(?: s| l)?)"></span>', fill_gap, out)

def fill_opts(m):
    li = m.group(0)
    if 'class="opt"' not in li:
        return li
    i = n["opt"]; n["opt"] += 1
    k = {"c": 0}
    def mark(o):
        c = k["c"]; k["c"] += 1
        return '<span class="opt ok">' if c == OPTS[i] else o.group(0)
    return re.sub(r'<span class="opt">', mark, li)
out = re.sub(r"<li>.*?</li>", fill_opts, out, flags=re.S)

def fill_tf(m):
    i = n["tf"]; n["tf"] += 1
    return f'<span class="tf ans-tf">{TF[i]}</span>' if i < len(TF) else m.group(0)
out = re.sub(r'<span class="tf"></span>', fill_tf, out)

for rx, text in NOTES:
    mm = re.search(rx, out, re.S)
    if not mm:
        sys.exit("âncora da nota não encontrada: " + rx[:40])
    out = out[:mm.end()] + f'<div class="ans-note"><b>Professor:</b> {text}</div>' + out[mm.end():]

if n["gap"] != len(GAPS) or n["opt"] != len(OPTS) or n["tf"] < len(TF):
    sys.exit(f"contagem não bate: lacunas {n['gap']}/{len(GAPS)}, alternativas {n['opt']}/{len(OPTS)}, V/F {n['tf']}/{len(TF)}")

out = out.replace('<span class="tag">Aluno · Artur</span>', '<span class="tag" style="border-color:#2f7d4a;color:#2f7d4a">Professor · Gabarito</span>')
out = out.replace(">APOSTILA DO ALUNO</div>", ">APOSTILA DO PROFESSOR</div>")
out = out.replace("Apostila preparada para o <b>Artur</b>,", "<b>Versão do professor, com gabarito completo</b> da apostila do Artur — respostas em verde e notas de correção. Apostila")
out = out.replace('<div class="kicker">Material de estudo · Língua Portuguesa · Gramática</div>',
                  '<div class="kicker">Material de estudo · Língua Portuguesa · Gramática · <span style="color:#2f7d4a">Com gabarito</span></div>')
STYLE = """
  .ans-gap { color: #2f7d4a; font-family: "Montserrat"; font-weight: 700; font-size: 8.8pt; text-align: center; height: auto; line-height: 13px; padding: 0 4px; }
  .opt.ok { color: #2f7d4a; font-weight: 700; }
  .opt.ok i { border: 1.6px solid #2f7d4a; background: #2f7d4a; color: #ffffff; font-weight: 800; }
  .ans-tf { color: #2f7d4a; font-family: "Montserrat"; font-weight: 800; font-size: 8pt; text-align: center; line-height: 13px; border-color: #2f7d4a !important; }
  .ans-note { font-size: 8.2pt; color: #2f7d4a; border-left: 2px solid #2f7d4a; padding: 2px 8px; margin: 4px 0 8px 0; }
"""
open(os.path.join(HERE, "apostila-professor.html"), "w", encoding="utf-8").write(
    page("Fast Fluent — Artur — Português — Professor", out, STYLE))
print(f"ok: {n['gap']} lacunas, {n['opt']} alternativas, {min(n['tf'], len(TF))} V/F, {len(NOTES)} notas")
