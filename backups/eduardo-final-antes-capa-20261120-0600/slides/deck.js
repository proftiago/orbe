// Slides de aula — Eduardo · Final Exam (estilo Fast Fluent, igual aos slides da Laís)
const pptxgen = require("pptxgenjs");
const { applyTheme } = require("/home/tiago/.claude/skills/synced/0d1d5cc2-98d3-4e68-a96f-2343ce9c4af6_e2489df5-5a8c-4ae9-9a0d-82547f7143f8/pptx/scripts/apply_theme.js");

const NAVY = "16223F", GOLD = "C9A227", GOLDD = "A5811A", GRAY = "5B6478", INK = "333333";
const CREAM = "F3F1E9", BEIGE = "F6F2E7", BEIGEB = "E6DFC8", BLUE = "EAF0F8", BLUEB = "CBDCEF";
const PINK = "FBECEA", PINKB = "F0C9C3", RED = "B03A2E", WHITE = "FFFFFF", NAVY2 = "1E2D52";
const HEAD = "Cambria", BODY = "Calibri";
const THEME = {
  name: "Fast Fluent", headFontFace: HEAD, bodyFontFace: BODY,
  colors: { dk1: "000000", lt1: WHITE, dk2: NAVY, lt2: CREAM, accent1: NAVY, accent2: GOLD, accent3: "204A75",
    accent4: GOLDD, accent5: GRAY, accent6: RED, hlink: "204A75", folHlink: GRAY },
};

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE"; // 13.333 × 7.5
pres.author = "Tiago"; pres.company = "Fast Fluent Idiomas";
pres.title = "Slides - Final Exam (Eduardo, 8º ano)";
pres.theme = { headFontFace: HEAD, bodyFontFace: BODY };

const footer = (color) => [
  { text: { text: "FAST FLUENT IDIOMAS", options: { x: 0.6, y: 7.0, w: 4, h: 0.3, fontFace: BODY, fontSize: 9, bold: true, color, charSpacing: 2, margin: 0 } } },
];
pres.defineSlideMaster({ title: "CONTENT", background: { color: WHITE }, objects: footer(GRAY),
  slideNumber: { x: 12.2, y: 7.0, w: 0.55, h: 0.3, fontFace: BODY, fontSize: 9, color: GRAY, align: "right" } });
pres.defineSlideMaster({ title: "PRACTICE", background: { color: CREAM }, objects: footer(GRAY),
  slideNumber: { x: 12.2, y: 7.0, w: 0.55, h: 0.3, fontFace: BODY, fontSize: 9, color: GRAY, align: "right" } });
pres.defineSlideMaster({ title: "DARK", background: { color: NAVY }, objects: footer("8A93AB"),
  slideNumber: { x: 12.2, y: 7.0, w: 0.55, h: 0.3, fontFace: BODY, fontSize: 9, color: "8A93AB", align: "right" } });

const tb = (s, text, o) => s.addText(text, Object.assign({ isTextBox: true, fontFace: BODY, margin: 0, valign: "top" }, o));
const box = (s, x, y, w, h, fill, line, name) =>
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.08, fill: { color: fill }, line: { color: line || fill, width: 0.75 }, objectName: name });
const circle = (s, x, y, d, fill, label, fc, fs) => {
  s.addShape(pres.shapes.OVAL, { x, y, w: d, h: d, fill: { color: fill }, line: { color: fill } });
  tb(s, label, { x, y, w: d, h: d, align: "center", valign: "middle", fontFace: HEAD, bold: true, fontSize: fs || 14, color: fc || WHITE });
};
function header(s, kicker, title, dark) {
  tb(s, kicker.toUpperCase(), { x: 0.6, y: 0.42, w: 10, h: 0.3, fontSize: 11, bold: true, color: GOLD, charSpacing: 2 });
  tb(s, title, { x: 0.6, y: 0.72, w: 12.1, h: 0.75, fontFace: HEAD, fontSize: 32, bold: true, color: dark ? WHITE : NAVY, valign: "middle" });
}
function sideLabel(s, text, dark) {
  tb(s, text, { x: 7.0, y: 7.0, w: 5.0, h: 0.3, fontSize: 9, color: dark ? "8A93AB" : GRAY, align: "right" });
}
function formula(s, text, x, y, w) {
  s.addShape(pres.shapes.RECTANGLE, { x, y, w, h: 0.5, fill: { color: NAVY }, line: { color: NAVY } });
  tb(s, text, { x, y, w, h: 0.5, fontFace: "Courier New", fontSize: 16, bold: true, color: WHITE, align: "center", valign: "middle" });
}
// Enunciado com lacunas: "____" vira linha; partes entre ** ficam em negrito
function runs(str, base) {
  const out = [];
  str.split(/(\*\*[^*]+\*\*)/).forEach(p => {
    if (!p) return;
    if (p.startsWith("**")) out.push({ text: p.slice(2, -2), options: Object.assign({}, base, { bold: true, color: NAVY }) });
    else out.push({ text: p.replace(/____/g, "__________"), options: Object.assign({}, base) });
  });
  return out;
}
function practice(s, items, y0, gap, fs) {
  const h = gap - 0.14;
  items.forEach((it, i) => {
    const y = y0 + i * gap;
    box(s, 0.6, y, 12.1, h, WHITE, BEIGEB);
    circle(s, 0.85, y + (h - 0.42) / 2, 0.42, NAVY, String(i + 1), WHITE, 13);
    tb(s, runs(it, { fontSize: fs || 18, color: INK }), { x: 1.5, y, w: 11.0, h, valign: "middle" });
  });
}
function errorBox(s, x, y, w, h, rows) {
  box(s, x, y, w, h, PINK, PINKB);
  tb(s, "ERRO COMUM", { x: x + 0.3, y: y + 0.18, w: 3, h: 0.25, fontSize: 11, bold: true, color: RED, charSpacing: 2 });
  const t = [];
  rows.forEach(([bad, good], i) => {
    t.push({ text: bad, options: { strike: "sngStrike", color: RED, fontSize: 15 } });
    t.push({ text: "  →  ", options: { color: GRAY, fontSize: 15 } });
    t.push({ text: good, options: { bold: true, color: NAVY, fontSize: 15, breakLine: i < rows.length - 1 } });
  });
  tb(s, t, { x: x + 0.3, y: y + 0.5, w: w - 0.6, h: h - 0.6, paraSpaceAfter: 4 });
}
function tipBox(s, x, y, w, h, label, text) {
  box(s, x, y, w, h, BLUE, BLUEB);
  tb(s, [{ text: label + "  ", options: { bold: true, color: "204A75" } }, ...runs(text, { color: INK })],
    { x: x + 0.3, y, w: w - 0.6, h, fontSize: 15, valign: "middle" });
}
const add = (master, section) => pres.addSlide({ masterName: master, sectionTitle: section });


// ───────────── helpers deste deck
// Cartões lado a lado: [título, fórmula, uso, exemplo]
function cards(s, list, y, h) {
  const n = list.length, gap = 0.25, w = (12.1 - gap * (n - 1)) / n;
  list.forEach(([t, f, use, ex], i) => {
    const x = 0.6 + i * (w + gap), fill = i % 2 ? BLUE : BEIGE;
    box(s, x, y, w, h, fill, fill === BLUE ? BLUEB : BEIGEB);
    tb(s, t, { x: x + 0.3, y: y + 0.18, w: w - 0.6, h: 0.5, fontFace: HEAD, fontSize: 21, bold: true, color: NAVY });
    if (f) formula(s, f, x + 0.3, y + 0.78, w - 0.6);
    tb(s, use, { x: x + 0.3, y: y + 1.45, w: w - 0.6, h: 0.8, fontSize: 15, color: INK });
    tb(s, ex, { x: x + 0.3, y: y + 2.25, w: w - 0.6, h: h - 2.4, fontSize: 15, italic: true, color: "204A75" });
  });
}
// Tabela simples de 3 colunas
function table3(s, head, rows, y, colW, fs) {
  const H = head.map(t => ({ text: t, options: { bold: true, color: WHITE, fill: { color: NAVY }, fontSize: 12, charSpacing: 1 } }));
  const R = rows.map((r, i) => r.map((t, j) => ({ text: t, options: { fill: { color: i % 2 ? WHITE : BEIGE }, color: j === 0 ? GOLDD : (j === 2 ? "204A75" : INK), bold: j === 0, italic: j === 2, fontSize: fs || 15 } })));
  s.addTable([H, ...R], { x: 0.6, y, w: 12.1, colW, rowH: 0.46, fontFace: BODY, border: { type: "none" }, valign: "middle", margin: [0, 0.15, 0, 0.15] });
}

// ───────────── 1. Capa
pres.addSection({ title: "Abertura" });
let s = add("DARK", "Abertura");
tb(s, "FAST FLUENT IDIOMAS", { x: 9.2, y: 0.5, w: 3.5, h: 0.3, fontSize: 10, bold: true, color: "B8C4DA", align: "right", charSpacing: 2 });
tb(s, "MATERIAL DE AULA · 8º ANO · FINAL EXAM · 27/11", { x: 0.9, y: 1.85, w: 9, h: 0.3, fontSize: 12, bold: true, color: GOLD, charSpacing: 2 });
tb(s, [{ text: "Final Exam", options: { color: WHITE, breakLine: true } }, { text: "Review class", options: { color: GOLD } }],
  { x: 0.9, y: 2.25, w: 11, h: 1.9, fontFace: HEAD, fontSize: 44, bold: true });
tb(s, "Os pontos que mais caem e mais confundem: conditionals, Present Perfect, modal verbs e uma passada rápida pelos outros pontos da lista.",
  { x: 0.9, y: 4.35, w: 8.6, h: 0.9, fontSize: 16, color: "C9D1E3" });
s.addShape(pres.shapes.LINE, { x: 0.9, y: 6.2, w: 3.6, h: 0, line: { color: "3A4A72", width: 1 } });
tb(s, "Aluno: Eduardo · 8º ano · Blue Group", { x: 0.9, y: 6.4, w: 6, h: 0.3, fontSize: 12, color: "B8C4DA" });
tb(s, "Professor: Tiago", { x: 8.7, y: 6.4, w: 4, h: 0.3, fontSize: 12, color: "B8C4DA", align: "right" });
s.addNotes("0:00–1:00 · Boas-vindas. A lista da prova é longa (13 pontos de gramática). Hoje: o que vale mais e confunde mais. O resto ele estuda em casa pela apostila, com o plano de estudo da p. 2.");

// ───────────── 2. Roteiro
s = add("CONTENT", "Abertura");
header(s, "Roteiro da aula", "O que vamos ver hoje");
const agenda = [
  ["01", "Warm-up: Have you ever…?", "4 min"], ["02", "Conditionals 0 · 1 · 2", "10 min"],
  ["03", "Present Perfect + adverbs", "8 min"], ["04", "For · since · participles", "7 min"],
  ["05", "Modal verbs", "12 min"], ["06", "Os pontos rápidos", "13 min"],
  ["07", "Desafio no formato da prova", "4 min"], ["08", "Plano até 27/11", "2 min"],
];
agenda.forEach(([n, t, m], i) => {
  const x = 0.6 + (i % 4) * 3.1, y = 1.8 + Math.floor(i / 4) * 2.35, fill = (Math.floor(i / 4) + i) % 2 ? BEIGE : BLUE;
  box(s, x, y, 2.85, 2.1, fill, fill === BLUE ? BLUEB : BEIGEB);
  circle(s, x + 0.3, y + 0.3, 0.6, NAVY, n, WHITE, 15);
  tb(s, t, { x: x + 0.3, y: y + 1.05, w: 2.3, h: 0.6, fontFace: HEAD, fontSize: 16, bold: true, color: NAVY });
  tb(s, m, { x: x + 0.3, y: y + 1.65, w: 2.3, h: 0.3, fontSize: 13, color: GRAY, italic: true });
});
sideLabel(s, "Roteiro");
s.addNotes("1:00 · Mostrar o roteiro. Pontos rápidos = too/enough, as…as, -ing, reflexivos, so/such, which, passiva: 1 slide de teoria cada par + prática mista.");

// ───────────── 3. Warm-up
s = add("PRACTICE", "Abertura");
header(s, "Warm-up", "Have you ever…?");
practice(s, [
  "Have you ever **been** to another country?  →  If yes: **When did you go?**",
  "Have you ever **tried** a water sport, like surfing or snorkelling?",
  "Have you ever **watched** a horror film alone?",
  "What would you do **if you won** a trip to anywhere in the world?",
], 1.8, 1.1, 20);
sideLabel(s, "Warm-up");
s.addNotes("1:00–5:00 · Conversa rápida. Observar se ele usa particípio (been, tried, watched) e se troca para Simple Past quando dá o tempo (When did you go? I went in 2024). Pergunta 4 já introduz o Second Conditional.");

// ───────────── 4. Conditionals
pres.addSection({ title: "Conditionals" });
s = add("CONTENT", "Conditionals");
header(s, "Bloco 2 · Grammar", "Zero, First and Second Conditional");
cards(s, [
  ["Zero", "if + present, present", "Verdades gerais: sempre acontece.", "If you heat ice, it melts.\nIf I drink coffee at night, I don't sleep."],
  ["First", "if + present, will", "Situação possível e real no futuro.", "If it rains tomorrow, we'll stay home.\nIf you don't study, you won't pass."],
  ["Second", "if + past, would", "Situação imaginária ou improvável.", "If I had a lot of money, I'd travel.\nIf I were you, I'd apologise."],
], 1.7, 3.6);
tipBox(s, 0.6, 5.55, 12.1, 0.55, "Regra de ouro:", "nunca **will** nem **would** depois de **if**. Com be no Second: **If I were…**");
tipBox(s, 0.6, 6.2, 12.1, 0.55, "Teste:", "dá para trocar if por **when**? → Zero. É real e possível? → First. É sonho / hipótese? → Second.");
sideLabel(s, "Bloco 2 · Conditionals");
s.addNotes("5:00–9:00 · Comparar as três colunas. Pedir um exemplo próprio de cada. Lembrar: no Second, o passado não fala do passado (If I had = se eu tivesse, agora).");

// ───────────── 5. Conditionals practice
s = add("PRACTICE", "Conditionals");
header(s, "Vamos praticar", "Zero, First or Second?");
practice(s, [
  "If you ____ (mix) blue and yellow, you get green.",
  "If it ____ (be) sunny on Saturday, we ____ (go) to the beach.",
  "If I ____ (be) a superhero, I ____ (fly) to school every day.",
  "My mum ____ (be) angry if I ____ (get) home late tonight.",
  "If I ____ (have) more free time, I ____ (learn) to surf.",
  "**Rewrite:** I don't have a dog, so I don't go to the park.  →  If I…",
], 1.7, 0.84);
sideLabel(s, "Bloco 2 · Prática");
s.addNotes("9:00–15:00 · Gabarito: 1 mix (zero) · 2 is / 'll go (first) · 3 were / would fly (second) · 4 will be / get (first) · 5 had / would learn (second) · 6 If I had a dog, I would go to the park. Pedir o porquê de cada escolha.");

// ───────────── 6. Present Perfect
pres.addSection({ title: "Present Perfect" });
s = add("CONTENT", "Present Perfect");
header(s, "Bloco 3 · Grammar", "Present Perfect: forms and adverbs");
[["+", "I've / She's visited Bahia.", 0.6], ["–", "We haven't / He hasn't seen it.", 4.73], ["?", "Have you / Has it finished?", 8.86]].forEach(([sym, ex, x]) => {
  box(s, x, 1.7, 3.84, 0.85, BEIGE, BEIGEB);
  circle(s, x + 0.2, 1.88, 0.5, NAVY, sym, WHITE, 18);
  tb(s, ex, { x: x + 0.85, y: 1.7, w: 2.9, h: 0.85, fontSize: 15, italic: true, color: "204A75", valign: "middle" });
});
table3(s, ["ADVÉRBIO", "SIGNIFICADO E POSIÇÃO", "EXEMPLO"], [
  ["ever", "alguma vez · perguntas, antes do particípio", "Have you ever ridden a horse?"],
  ["never", "nunca · antes do particípio (frase afirmativa)", "I've never ridden a horse."],
  ["just", "acabou de · antes do particípio", "The film has just started."],
  ["already", "já · antes do particípio (afirmativa)", "I've already eaten, thanks."],
  ["yet", "ainda (neg.) / já (pergunta) · NO FIM", "I haven't finished yet. Have you finished yet?"],
], 2.8, [1.6, 5.0, 5.5]);
errorBox(s, 0.6, 5.75, 12.1, 1.05, [["I haven't never been there.", "I've never been there."], ["I have seen him yesterday.", "I saw him yesterday."]]);
sideLabel(s, "Bloco 3 · Present Perfect");
s.addNotes("15:00–19:00 · has com he/she/it. Pedir 1 frase com cada advérbio sobre a vida dele. Atenção à posição: yet sempre no fim; never já é negativo.");

// ───────────── 7. For, since, participles
s = add("CONTENT", "Present Perfect");
header(s, "Bloco 4 · Grammar", "For, since and past participles");
box(s, 0.6, 1.7, 5.95, 1.6, BEIGE, BEIGEB);
tb(s, [{ text: "for", options: { bold: true, color: NAVY, fontFace: HEAD, fontSize: 24, breakLine: true } }, { text: "+ duração (há…): for two hours · for ten years · for ages", options: { fontSize: 15, color: INK, breakLine: true } }, { text: "I've had this phone for two years.", options: { fontSize: 15, italic: true, color: "204A75" } }],
  { x: 0.9, y: 1.8, w: 5.4, h: 1.4 });
box(s, 6.75, 1.7, 5.95, 1.6, BLUE, BLUEB);
tb(s, [{ text: "since", options: { bold: true, color: NAVY, fontFace: HEAD, fontSize: 24, breakLine: true } }, { text: "+ início (desde…): since 2020 · since Monday · since I was six", options: { fontSize: 15, color: INK, breakLine: true } }, { text: "I've had this phone since 2024.", options: { fontSize: 15, italic: true, color: "204A75" } }],
  { x: 7.05, y: 1.8, w: 5.4, h: 1.4 });
const vHead = ["BASE", "PAST", "PARTICIPLE"].map(t => ({ text: t, options: { bold: true, color: WHITE, fill: { color: NAVY }, fontSize: 12, charSpacing: 1 } }));
const vRow = (r, i) => r.map((t, j) => ({ text: t, options: { fill: { color: i % 2 ? WHITE : BEIGE }, color: j === 2 ? GOLDD : INK, bold: j === 2, fontSize: 14 } }));
const v1 = [["break", "broke", "broken"], ["choose", "chose", "chosen"], ["fly", "flew", "flown"], ["forget", "forgot", "forgotten"], ["ride", "rode", "ridden"]];
const v2 = [["swim", "swam", "swum"], ["write", "wrote", "written"], ["bring", "brought", "brought"], ["teach", "taught", "taught"], ["go", "went", "gone / been"]];
[[0.6, v1], [6.75, v2]].forEach(([x, rows]) =>
  s.addTable([vHead, ...rows.map(vRow)], { x, y: 3.5, w: 5.95, colW: [1.7, 2.0, 2.25], rowH: 0.4, fontFace: BODY, border: { type: "none" }, valign: "middle", margin: [0, 0.15, 0, 0.15] }));
tipBox(s, 0.6, 6.05, 12.1, 0.7, "Em português é presente:", "“Moro aqui **há** 5 anos” = I**'ve lived** here **for** five years. Regulares: -ed (studied, stopped, travelled).");
sideLabel(s, "Bloco 4 · For / since");
s.addNotes("19:00–23:00 · Ditado relâmpago de particípios (cobrir a coluna). Tabela completa na apostila, seção 04. Perguntar: How long have you studied at Cruzeiro? / How long have you known your best friend?");

// ───────────── 8. PP practice
s = add("PRACTICE", "Present Perfect");
header(s, "Vamos praticar", "Present Perfect: ever, never, just, already, yet, for, since");
practice(s, [
  "Don't tell me the end! I haven't watched the last episode ____.",
  "I'm not hungry. I've ____ had a big sandwich (5 minutes ago).",
  "My grandma has ____ used a smartphone.",
  "We ____ (know) our neighbours ____ ten years.",
  "She ____ (not / eat) meat ____ 2022.",
  "Has your brother ____ (take) his driving test yet?",
], 1.7, 0.84);
sideLabel(s, "Bloco 4 · Prática");
s.addNotes("23:00–27:00 · Gabarito: 1 yet · 2 just · 3 never · 4 have known / for · 5 hasn't eaten / since · 6 taken.");

// ───────────── 9. Modals
pres.addSection({ title: "Modal verbs" });
s = add("CONTENT", "Modal verbs");
header(s, "Bloco 5 · Grammar", "Modal verbs");
table3(s, ["MODAL", "USO", "EXEMPLO"], [
  ["must", "obrigação forte, necessidade", "You must wear a seatbelt."],
  ["mustn't", "proibição", "You mustn't use your phone in the exam."],
  ["can / can't", "habilidade, possibilidade, permissão", "She can speak three languages."],
  ["could", "habilidade no passado, possibilidade, pedido educado", "I could swim when I was five."],
  ["should / shouldn't", "conselho, recomendação", "You should drink more water."],
  ["might / may", "possibilidade (talvez)", "I might go to the party. I'm not sure."],
], 1.7, [2.4, 4.6, 5.1]);
tipBox(s, 0.6, 5.15, 12.1, 0.65, "Regras:", "modal + verbo **sem to** (should go) · **sem -s** (she can) · negativa com **not**, pergunta invertendo.");
errorBox(s, 0.6, 5.95, 12.1, 0.85, [["You should to study.", "You should study."]]);
sideLabel(s, "Bloco 5 · Modals");
s.addNotes("27:00–31:00 · Para cada linha, o Eduardo cria uma frase sobre a escola dele (regras, habilidades, conselhos).");

// ───────────── 10. Deduction
s = add("CONTENT", "Modal verbs");
header(s, "Bloco 5 · Grammar", "Deduction: must, might, can't");
[["must", "≈ 100% SIM", "He's been training all day.\nHe must be tired.", NAVY, WHITE],
 ["may / might / could", "TALVEZ", "She isn't answering.\nShe might be asleep.", "C9D1E3", NAVY],
 ["can't", "≈ 100% NÃO", "That can't be Ana.\nShe's in Portugal.", RED, WHITE]].forEach(([m, lab, ex, fill, fc], i) => {
  const x = 0.6 + i * 4.13;
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y: 1.75, w: 3.84, h: 1.2, rectRadius: 0.08, fill: { color: fill }, line: { color: fill } });
  tb(s, m, { x, y: 1.8, w: 3.84, h: 0.65, fontFace: HEAD, fontSize: 24, bold: true, color: fc, align: "center", valign: "middle" });
  tb(s, lab, { x, y: 2.42, w: 3.84, h: 0.4, fontSize: 13, bold: true, color: fc, align: "center", charSpacing: 2 });
  tb(s, ex, { x, y: 3.1, w: 3.84, h: 0.9, fontSize: 16, italic: true, color: "204A75", align: "center" });
});
tipBox(s, 0.6, 4.3, 12.1, 0.65, "Atenção:", "na dedução, o contrário de **must** é **can't**, não mustn't (mustn't = proibido).");
practice(s, [
  "Lucas has three dogs and two cats. He ____ love animals.",
  "That ____ be the teacher's car. She doesn't drive.",
], 5.15, 0.8);
sideLabel(s, "Bloco 5 · Deduction");
s.addNotes("31:00–35:00 · Gabarito: must · can't. Jogo rápido: o professor descreve uma situação (Ele está tremendo de frio / a luz da casa está apagada) e o Eduardo deduz com must / might / can't.");

// ───────────── 11. Modals practice
s = add("PRACTICE", "Modal verbs");
header(s, "Vamos praticar", "Choose the right modal");
practice(s, [
  "You ____ run near the pool. It's against the rules.",
  "When I was five, I ____ ride a bike without help.",
  "You've got a fever. You ____ see a doctor.",
  "Take an umbrella. It ____ rain this afternoon.",
  "____ you pass me the salt, please?",
  "**Rewrite (must):** I'm sure she is at home. Her car is outside.",
], 1.7, 0.84);
sideLabel(s, "Bloco 5 · Prática");
s.addNotes("35:00–39:00 · Gabarito: 1 mustn't · 2 could · 3 should · 4 might / may · 5 Could / Can · 6 She must be at home.");

// ───────────── 12. Quick ones 1: too/enough + as…as
pres.addSection({ title: "Pontos rápidos" });
s = add("CONTENT", "Pontos rápidos");
header(s, "Bloco 6 · Pontos rápidos", "Too and enough · as … as");
cards(s, [
  ["too / enough", "too + adj · adj + enough", "Excesso (demais) × suficiência. enough vem ANTES do substantivo.", "The water is too cold to swim.\nShe's old enough to drive.\nWe don't have enough chairs."],
  ["as … as", "(not) as + adj + as", "Igualdade (tão … quanto) e desigualdade (não tão).", "Leo is as tall as his dad.\nThe bus isn't as fast as the metro.\n= The metro is faster than the bus."],
], 1.7, 3.4);
errorBox(s, 0.6, 5.3, 12.1, 1.4, [["She's enough old.", "She's old enough."], ["as tall than", "as tall as"]]);
sideLabel(s, "Bloco 6 · Rápidos");
s.addNotes("39:00–41:00 · Um exemplo oral de cada. Reescrita típica de prova: comparativo → not as … as.");

// ───────────── 13. Quick ones 2: -ing + reflexives
s = add("CONTENT", "Pontos rápidos");
header(s, "Bloco 6 · Pontos rápidos", "Verbs + -ing · reflexive pronouns");
cards(s, [
  ["Verb + -ing", "enjoy / think about + -ing", "enjoy, love, hate, don't mind, finish, stop, avoid, keep · e QUALQUER preposição + -ing.", "I enjoy swimming.\nWe're thinking about bringing the dog.\nHow about watching a film?"],
  ["Reflexives", "myself … themselves", "Sujeito = objeto; ênfase (eu mesmo); by + reflexivo = sozinho.", "I cut myself.\nHe did it by himself.\nEnjoy yourselves! (plural: -selves)"],
], 1.7, 3.4);
tipBox(s, 0.6, 5.3, 12.1, 1.1, "Cuidado:", "want, need, decide, hope, would like pedem **to + verbo** (I want **to go**). Não existe hisself nem theirselves: **himself, themselves**.");
sideLabel(s, "Bloco 6 · Rápidos");
s.addNotes("41:00–43:00 · Pedir: 3 coisas que ele enjoys doing e 1 coisa que fez by himself.");

// ───────────── 14. Quick ones 3: so/such + which
s = add("CONTENT", "Pontos rápidos");
header(s, "Bloco 6 · Pontos rápidos", "So and such · relative clauses with which");
cards(s, [
  ["so / such", "so + adj · such (a) + noun", "Ênfase. Olhe a palavra depois: só adjetivo → so; tem substantivo → such.", "The film was so funny!\nIt was such a funny film!\nIt was so cold that we stayed home."],
  ["which", "noun + which + …", "Liga frases e se refere a COISAS e animais (pessoas: who). Com vírgulas = informação extra.", "I bought a book which is about sharks.\nMy phone, which is new, has stopped working."],
], 1.7, 3.4);
errorBox(s, 0.6, 5.3, 12.1, 1.4, [["so a good party", "such a good party"], ["The girl which lives here", "The girl who lives here"]]);
sideLabel(s, "Bloco 6 · Rápidos");
s.addNotes("43:00–45:00 · Juntar duas frases com which ao vivo: We stayed at a hotel. It had three pools.");

// ───────────── 15. Passive
s = add("CONTENT", "Pontos rápidos");
header(s, "Bloco 6 · Pontos rápidos", "Passive voice: recognise it!");
formula(s, "be (any tense) + past participle", 0.6, 1.7, 12.1);
table3(s, ["TEMPO", "FORMA", "EXEMPLO"], [
  ["Present", "is / are + participle", "English is spoken all over the world."],
  ["Past", "was / were + participle", "This bridge was built in 1974."],
  ["Future", "will be + participle", "The new park will be opened next month."],
  ["Pres. Perfect", "has / have been + participle", "The match has been cancelled."],
  ["Modal", "must / can be + participle", "Towels must be returned to reception."],
], 2.4, [2.2, 4.0, 5.9]);
tipBox(s, 0.6, 5.5, 12.1, 0.95, "Como reconhecer:", "o sujeito **recebe** a ação. The pool **is cleaned** (passiva) × She **is cleaning** the pool (ativa, be + -ing). Avisos de hotel adoram passiva!");
sideLabel(s, "Bloco 6 · Passive");
s.addNotes("45:00–47:00 · A prova pede para RECONHECER. Mostrar um aviso de hotel e pedir que ele aponte as passivas.");

// ───────────── 16. Quick ones practice
s = add("PRACTICE", "Pontos rápidos");
header(s, "Vamos praticar", "Os pontos rápidos");
practice(s, [
  "This suitcase is ____ heavy. I can't carry it.   (too / enough)",
  "Kayaking isn't ____ difficult ____ surfing.",
  "She's afraid of ____ (walk) alone at night.",
  "We decorated the room ____. Nobody helped us.",
  "The test was ____ easy that everybody finished early.   (so / such)",
  "I lost the watch ____ my grandfather gave me.  ·  The winners ____ (announce) next Friday.",
], 1.7, 0.84, 17);
sideLabel(s, "Bloco 6 · Prática");
s.addNotes("47:00–52:00 · Gabarito: 1 too · 2 as / as · 3 walking · 4 ourselves · 5 so · 6 which / will be announced.");

// ───────────── 17. Desafio
pres.addSection({ title: "Fechamento" });
s = add("PRACTICE", "Fechamento");
header(s, "Desafio no formato da prova", "Find and correct the mistake");
practice(s, [
  "If it will be sunny, we'll go to the beach.",
  "Have you finished your homework already yet?",
  "You should to wear sunscreen at the beach.",
  "I'm not enough tall to ride this roller coaster.",
  "She enjoys to play the piano.",
  "The bridge was build in 1974.",
], 1.7, 0.84);
sideLabel(s, "Fechamento · Desafio");
s.addNotes("52:00–56:00 · Gabarito: 1 If it is sunny · 2 tirar already (Have you finished… yet?) · 3 should wear · 4 tall enough · 5 enjoys playing · 6 was built.");

// ───────────── 18. Cola
s = add("DARK", "Fechamento");
header(s, "Antes da prova, lembre-se", "Cola rápida", true);
[["Conditionals", ["if + present, present", "if + present, will", "if + past, would", "nunca will/would depois de if"]],
 ["Pres. Perfect", ["have / has + V3", "ever? · never · just · already", "yet no fim", "for período · since início"]],
 ["Modals", ["mustn't = proibido", "could = podia (passado)", "should = conselho", "must sim · can't não"]],
 ["Rápidos", ["too + adj · adj + enough", "so + adj · such a + noun", "which = coisas", "be + V3 = passiva"]]]
  .forEach(([t, list], i) => {
    const x = 0.6 + i * 3.1;
    box(s, x, 1.7, 2.85, 5.05, NAVY2, "2E3D63");
    tb(s, t, { x: x + 0.3, y: 1.9, w: 2.3, h: 0.5, fontFace: HEAD, fontSize: 19, bold: true, color: GOLD });
    tb(s, list.map((l, k) => ({ text: l, options: { bullet: true, breakLine: k < list.length - 1 } })),
      { x: x + 0.3, y: 2.65, w: 2.45, h: 3.9, fontSize: 17, color: "E3E8F3", paraSpaceAfter: 14 });
  });
sideLabel(s, "Fechamento · Revisão", true);
s.addNotes("56:00–58:00 · O Eduardo explica cada coluna com as próprias palavras.");

// ───────────── 19. Encerramento
s = add("DARK", "Fechamento");
tb(s, "You can do it, Eduardo!", { x: 0.6, y: 2.2, w: 12.1, h: 1.0, fontFace: HEAD, fontSize: 44, bold: true, color: WHITE, align: "center" });
tb(s, "Até a prova: siga o plano da página 2 da apostila. Na quinta (26/11), faça o simulado em 60 minutos, sem consultar nada.",
  { x: 2.0, y: 3.45, w: 9.3, h: 0.9, fontSize: 18, color: "C9D1E3", align: "center" });
tb(s, "45–50 pontos: pronto  ·  38–44: revise as seções dos erros  ·  abaixo de 38: refaça teoria + exercícios",
  { x: 1.5, y: 4.6, w: 10.3, h: 0.5, fontSize: 14, color: GOLD, align: "center" });
s.addNotes("58:00–60:00 · Combinar: ele manda foto do simulado feito na quinta para o professor corrigir.");

(async () => {
  await pres.writeFile({ fileName: "Slides - Final Exam.pptx" });
  await applyTheme("Slides - Final Exam.pptx", THEME);
  console.log("ok");
})();
