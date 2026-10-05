#!/usr/bin/env python3
"""Gera a versão do professor (com gabarito) a partir de caderno-aluno.html.

Preenche, na ordem em que aparecem: lacunas, alternativas, Verdadeiro/Falso, o
"Choose the correct form" da unidade 4, as reescritas com "unless" e um modelo
de redação. Confere a quantidade de respostas antes de gerar (se o caderno do
aluno mudar, este arquivo avisa em vez de gabaritar errado).
    python3 professor.py   ->  caderno-professor.html
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "caderno-aluno.html"), encoding="utf-8").read()

# ---------------------------------------------------------------- respostas
GAPS = [
    # U1 A
    "has played", "have won", "have never seen", "Has", "scored", "have already finished", "has broken",
    "hasn't arrived", "Have", "done",
    # U2 A
    "broke", "trained", "studied", "didn't stop", "Did", "watch", "planned", "won", "didn't arrive",
    # U2 C
    "played", "stopped", "studied", "went", "won", "had",
    # U3 B
    "broke", "has trained", "Did", "see", "have never scored", "won", "have already bought",
    # U4 B
    "takes place", "are going to train", "I'll bring", "will win", "are meeting", "is going to rain",
    # U5 A
    "trains", "rains", "recovers", "score", "win", "practise", "arrives", "wins",
    # U6 A
    "boots", "whistle", "championship", "record",
    # U6 B
    "scored a goal", "won", "go for a run",
    # Open cloze
    "is", "for", "against", "in", "for", "won't", "to", "to",
]
# Alternativa certa (0 = a/A, 1 = b/B, 2 = c/C), por questão, na ordem
OPTS = [
    1, 2, 1, 0, 1, 0,              # U1 B
    1, 2, 0, 1, 0, 1,              # U2 B
    1, 0, 1, 0, 1, 0, 1, 0,        # U3 A
    0, 0, 1, 0, 2, 0,              # U5 B
    1, 2, 0,                       # Reading 2
]
# Verdadeiro/Falso (só os exercícios; os quadradinhos dos checklists ficam vazios)
TF = ["T", "F", "T", "F",          # U1 C
      "T", "F", "F",               # U3 C
      "T", "F", "T",               # U4 C
      "T", "F", "T", "F", "T"]     # Reading 1
U4A = [("will rain", "is going to rain", 1), ("I answer", "I'll answer", 1), ("are playing", "will play", 0),
       ("leaves", "is going to leave", 0), ("will win", "wins", 0), ("is going to play", "will play", 0),
       ("starts", "is starting", 0), ("is going to hit", "hits", 0)]
UNLESS = ["Unless you train, you won't improve.",
          "Unless he hurries, he will miss the match.",
          "Unless we practise, we won't win."]
# Notas para o professor (aparecem logo depois do título de cada exercício indicado)
NOTES = {
    "U3C3": "Falso: nos irregulares a forma muda (<i>broke</i> × <i>has broken</i>), não só o <i>have/has</i>.",
    "U4B2": "Aceite também <i>are training</i> (compromisso já planejado).",
    "U6A": "<i>KICK OFF</i> sobra (distrator).",
    "U6B": "Aceite variações no tempo certo: <i>scored (a goal)</i>, <i>won</i>, <i>go for a run / go running</i>.",
}
MODEL = ("Last month, I watched the final of the school football championship. It was really exciting because "
         "the score was 1-1 until the last minute, when our captain scored an amazing goal. I have watched many "
         "matches, but I have never seen a final like that! Next year, I am going to try out for the team. "
         "If I train hard, I will play in the final too.")

# ---------------------------------------------------------------- aplicar
out = src
count = {"gap": 0, "opt": 0, "tf": 0}

def fill_gap(m):
    i = count["gap"]
    count["gap"] += 1
    if i >= len(GAPS):
        sys.exit(f"faltou resposta para a lacuna {i + 1}")
    return f'<span class="{m.group(1)} ans-gap">{GAPS[i]}</span>'

out = re.sub(r'<span class="(gap(?: s| l)?)"></span>', fill_gap, out)

def fill_opts(m):
    li = m.group(0)
    if 'class="opt"' not in li:
        return li
    i = count["opt"]
    count["opt"] += 1
    if i >= len(OPTS):
        sys.exit(f"faltou alternativa para a questão {i + 1}")
    k = {"n": 0}
    def mark(o):
        n = k["n"]; k["n"] += 1
        return '<span class="opt ok">' if n == OPTS[i] else o.group(0)
    return re.sub(r'<span class="opt">', mark, li)

out = re.sub(r"<li>.*?</li>", fill_opts, out, flags=re.S)

def fill_tf(m):
    i = count["tf"]
    count["tf"] += 1
    if i >= len(TF):
        return m.group(0)                      # checklists: ficam em branco
    return f'<span class="tf ans-tf">{TF[i]}</span>'

out = re.sub(r'<span class="tf"></span>', fill_tf, out)

for a, b, right in U4A:
    old = f"<b>{a} / {b}</b>"
    if old not in out:
        sys.exit("não achei: " + old)
    pa = f'<span class="ans-pick">{a}</span>' if right == 0 else f'<span class="ans-no">{a}</span>'
    pb = f'<span class="ans-pick">{b}</span>' if right == 1 else f'<span class="ans-no">{b}</span>'
    out = out.replace(old, f"<b>{pa} / {pb}</b>", 1)

for s in UNLESS:
    out = out.replace('<div class="wline"></div></li>', f'<div class="wline ans-line">{s}</div></li>', 1)

out = out.replace('<div style="margin-top:12px" id="writing-lines">',
    '<div class="box ans-box" style="margin-top:12px"><div class="lbl">Modelo de resposta (67 palavras)</div>' + MODEL +
    '<div class="small" style="margin-top:6px">Critérios: Simple Past (watched, was, scored) · Present Perfect (have watched, have never seen) · '
    'going to · If + present, will · 60–80 palavras.</div></div>'
    '<div style="margin-top:8px" id="writing-lines">', 1)
# Na versão do professor bastam menos linhas
out = re.sub(r'(<div style="margin-top:8px" id="writing-lines">\s*)((?:<div class="wline"></div>){12})',
             lambda m: m.group(1) + '<div class="wline"></div>' * 5, out, count=1)

def note(anchor_regex, key, nth=1):
    global out
    ms = list(re.finditer(anchor_regex, out))
    if len(ms) < nth:
        sys.exit("âncora da nota não encontrada: " + key)
    pos = ms[nth - 1].end()
    out = out[:pos] + f'<div class="ans-note"><b>Professor:</b> {NOTES[key]}</div>' + out[pos:]

note(r'We can use the same verb in both tenses, just changing have/has\.</li>\s*</ol>', "U3C3")
note(r'\(train\) every day this week — it\'s already planned\.</li>', "U4B2")
note(r'for the 100m race\.</li>\s*</ol>', "U6A")
note(r'every morning before school\.</li>\s*</ol>', "U6B")

# Conferência: tudo usado?
if count["gap"] != len(GAPS) or count["opt"] != len(OPTS) or count["tf"] < len(TF):
    sys.exit(f"contagem não bate: lacunas {count['gap']}/{len(GAPS)}, alternativas {count['opt']}/{len(OPTS)}, V/F {count['tf']}/{len(TF)}")

# ---------------------------------------------------------------- identidade
out = out.replace("<title>Fast Fluent — Eduardo — Test 3 — Aluno</title>", "<title>Fast Fluent — Eduardo — Test 3 — Professor</title>")
out = out.replace('<span class="tag">Aluno · Eduardo</span>', '<span class="tag" style="border-color:#2f7d4a;color:#2f7d4a">Professor · Gabarito</span>')
out = out.replace(">CADERNO DO ALUNO</div>", ">CADERNO DO PROFESSOR</div>")
out = out.replace("Preparatório completo para o <b>Eduardo</b>, cobrindo todo o conteúdo do Test 3",
                  "<b>Versão do professor, com gabarito completo</b> do caderno do Eduardo — respostas em verde, notas de correção e modelo de redação. Cobre todo o conteúdo do Test 3")
out = out.replace('<div class="kicker">Material de estudo · 8º ano · Test 3 · 3º trimestre</div>',
                  '<div class="kicker">Material de estudo · 8º ano · Test 3 · 3º trimestre · <span style="color:#2f7d4a">Com gabarito</span></div>')
STYLE = """
  /* Gabarito (versão do professor) */
  .ans-gap { color: #2f7d4a; font-family: "Montserrat"; font-weight: 700; font-size: 9pt; text-align: center; height: auto; line-height: 13px; padding: 0 4px; }
  .opt.ok { color: #2f7d4a; font-weight: 700; }
  .opt.ok i { border: 1.6px solid #2f7d4a; background: #2f7d4a; color: #ffffff; font-weight: 800; }
  .ans-tf { color: #2f7d4a; font-family: "Montserrat"; font-weight: 800; font-size: 8pt; text-align: center; line-height: 13px; border-color: #2f7d4a !important; }
  .ans-pick { color: #2f7d4a; text-decoration: underline; text-decoration-thickness: 1.6px; text-underline-offset: 2px; }
  .ans-no { color: #9a9ea6; font-weight: 500; }
  .ans-line { color: #2f7d4a; font-family: "Montserrat"; font-weight: 700; font-size: 9pt; line-height: 20px; height: auto; }
  .ans-box { border-color: #2f7d4a; } .ans-box .lbl { color: #2f7d4a; }
  .ans-note { font-size: 8.2pt; color: #2f7d4a; border-left: 2px solid #2f7d4a; padding: 2px 8px; margin: 4px 0 8px 20px; }
"""
out = out.replace("</style>", STYLE + "</style>", 1)

open(os.path.join(HERE, "caderno-professor.html"), "w", encoding="utf-8").write(out)
print(f"ok: {count['gap']} lacunas, {count['opt']} alternativas, {min(count['tf'], len(TF))} V/F, {len(U4A)} escolhas, {len(UNLESS)} reescritas, modelo de redação")
