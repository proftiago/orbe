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

