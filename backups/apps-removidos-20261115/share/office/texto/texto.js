// Orbe Texto: editor de documentos no estilo do Word.
"use strict";

const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const T = s => Office.T(s);
const CM = 96 / 2.54;           // px por centímetro
const GAP = 22;                  // espaço entre folhas (px)
const PAGE_SIZES = { A4: [21, 29.7], Letter: [21.59, 27.94], Legal: [21.59, 35.56] };
const FONT_SIZES = [8, 9, 10, 10.5, 11, 12, 14, 16, 18, 20, 22, 24, 26, 28, 36, 48, 72];
const DEFAULT_SETTINGS = {
    size: "A4", orientation: "portrait", margins: { top: 2.5, bottom: 2.5, left: 3, right: 2 },
    header: "", footer: "", pageNumbers: "none", font: "Calibri", fontSize: 12,
};
const BLOCKS = "p, h1, h2, h3, h4, h5, h6, blockquote, li, pre";

const doc = $("#doc");
const S = {
    settings: structuredClone(DEFAULT_SETTINGS),
    path: "", name: "Documento1", dirty: false, zoom: 1, view: "print",
    pages: 1, user: "", key: Math.random().toString(36).slice(2, 10), docxOnly: true,
};

// ======================================================================
//  Inicialização
// ======================================================================
(async function init() {
    await Office.connect();
    Office.pt = await Office.call("portuguese");
    Object.assign(Office.en, EN);
    Office.applyTheme(JSON.parse(await Office.call("theme")));
    S.user = (await Office.call("userName")).split(" ")[0];
    S.fonts = JSON.parse(await Office.call("fonts"));
    Office.B.setKey(S.key);
    Office.B.closeRequested.connect(onCloseRequested);

    document.execCommand("styleWithCSS", false, true);
    document.execCommand("defaultParagraphSeparator", false, "p");

    buildStyles();
    Office.setupTabs(() => openBackstage("home"));
    Office.setupTips();
    bindActions();
    bindEditor();
    bindRuler();
    bindNav();
    Office.translate();

    const start = await Office.call("startPath");
    if (start.startsWith("template:")) newDocument(start.slice(9));
    else if (start) await openPath(start);
    else { newDocument("blank"); openBackstage("home"); }
    applyPage();
    history.reset();
    updateTitle();
    setInterval(autosave, 15000);
})();

// ======================================================================
//  Página: tamanho, margens, folhas, cabeçalho/rodapé
// ======================================================================
function pageDims() {
    const st = S.settings;
    let [w, h] = PAGE_SIZES[st.size] || PAGE_SIZES.A4;
    if (st.orientation === "landscape") [w, h] = [h, w];
    return { W: w * CM, H: h * CM, m: Object.fromEntries(Object.entries(st.margins).map(([k, v]) => [k, v * CM])) };
}

function applyPage() {
    const { W, m } = pageDims();
    const canvas = $("#canvas");
    canvas.style.width = W + "px";
    doc.style.padding = `${m.top}px ${m.right}px ${m.bottom}px ${m.left}px`;
    const root = document.documentElement.style;
    root.setProperty("--docfont", `'${S.settings.font}'`);
    root.setProperty("--docsize", S.settings.fontSize + "pt");
    applyZoom(S.zoom, true);
    paginate();
    drawRuler();
    updatePrintStyle();
}

let paginateTimer = null;
function schedulePaginate() {
    clearTimeout(paginateTimer);
    paginateTimer = setTimeout(paginate, 120);
}

function paginate() {
    if (S.view === "web") {
        $$(".pg-push", doc).forEach(unpush);
        $("#sheets").innerHTML = "";
        $("#hfs") && ($("#hfs").innerHTML = "");
        doc.style.minHeight = "";
        return;
    }
    const { H, m } = pageDims();
    const P = H + GAP;
    const kids = [...doc.children];
    kids.forEach(b => b.classList.contains("pg-push") && unpush(b));
    let page = 0, force = false;
    for (const b of kids) {
        if (b.classList.contains("page-break")) { force = true; continue; }
        const top = b.offsetTop, h = b.offsetHeight;
        page = Math.max(page, Math.floor(top / P));
        const contentTop = page * P + m.top;
        const bottomLimit = page * P + H - m.bottom;
        let target = null;
        if (force) { target = (page + 1) * P + m.top; force = false; }
        else if (top + h > bottomLimit + 0.5 && top > contentTop + 1 && h <= H - m.top - m.bottom) target = (page + 1) * P + m.top;
        else if (top < contentTop - 0.5) target = contentTop;
        if (target !== null) {
            const mt = parseFloat(getComputedStyle(b).marginTop) || 0;
            b.classList.add("pg-push");
            b.style.setProperty("--push", (mt + target - top) + "px");
            const now = b.offsetTop;
            if (Math.abs(now - target) > 0.5) b.style.setProperty("--push", (mt + target - top + target - now) + "px");
            page = Math.floor(target / P);
        }
    }
    const last = doc.lastElementChild;
    const end = last ? last.offsetTop + last.offsetHeight : 0;
    S.pages = Math.max(1, Math.floor(Math.max(0, end - 1) / P) + 1);
    doc.style.minHeight = (S.pages * P - GAP) + "px";
    renderSheets();
    updateStatus();
}

function unpush(b) {
    b.classList.remove("pg-push");
    b.style.removeProperty("--push");
    if (!b.getAttribute("style")) b.removeAttribute("style");
    if (!b.getAttribute("class")) b.removeAttribute("class");
}

function renderSheets() {
    const { W, H, m } = pageDims();
    const sheets = $("#sheets");
    let hfs = $("#hfs");
    if (!hfs) {
        hfs = document.createElement("div");
        hfs.id = "hfs";
        hfs.style.cssText = "position:absolute;inset:0;pointer-events:none;z-index:2";
        $("#canvas").appendChild(hfs);
    }
    const st = S.settings;
    while (sheets.children.length > S.pages) sheets.lastChild.remove();
    while (hfs.children.length > S.pages) hfs.lastChild.remove();
    for (let i = 0; i < S.pages; i++) {
        let sh = sheets.children[i];
        if (!sh) { sh = document.createElement("div"); sh.className = "sheet"; sheets.appendChild(sh); }
        sh.style.cssText = `top:${i * (H + GAP)}px;width:${W}px;height:${H}px`;
        let ol = hfs.children[i];
        if (!ol) {
            ol = document.createElement("div");
            ol.style.cssText = "position:absolute;left:0";
            ol.innerHTML = `<div class="hf head"></div><div class="hf foot"></div><div class="pn"></div>`;
            ol.querySelector(".head").addEventListener("dblclick", () => headerFooterDialog("header"));
            ol.querySelector(".foot").addEventListener("dblclick", () => headerFooterDialog("footer"));
            hfs.appendChild(ol);
        }
        ol.style.top = i * (H + GAP) + "px";
        ol.style.width = W + "px";
        ol.style.height = H + "px";
        const hd = ol.querySelector(".head"), ft = ol.querySelector(".foot"), pn = ol.querySelector(".pn");
        const hfTop = Math.min(1.25 * CM, m.top * 0.5);
        hd.style.cssText = `left:${m.left}px;right:${m.right}px;top:${hfTop}px;max-height:${Math.max(16, m.top - hfTop - 4)}px`;
        ft.style.cssText = `left:${m.left}px;right:${m.right}px;bottom:${hfTop}px;max-height:${Math.max(16, m.bottom - hfTop - 4)}px`;
        hd.textContent = st.header || T("Cabeçalho (clique duas vezes para editar)");
        ft.textContent = st.footer || T("Rodapé (clique duas vezes para editar)");
        hd.classList.toggle("empty", !st.header);
        ft.classList.toggle("empty", !st.footer);
        const n = String(i + 1);
        pn.textContent = st.pageNumbers === "none" ? "" : n;
        if (st.pageNumbers === "header-right") pn.style.cssText = `right:${m.right}px;top:${hfTop}px`;
        else if (st.pageNumbers === "footer-center") pn.style.cssText = `left:0;right:0;text-align:center;bottom:${hfTop}px`;
        else pn.style.cssText = `right:${m.right}px;bottom:${hfTop}px`;
    }
}

// Impressão/PDF: sai exatamente o que está na tela. As folhas ficam coladas
// (sem o espaço entre elas), a página do papel tem margem zero e as margens do
// documento são o próprio espaçamento das folhas.
function updatePrintStyle() {
    const st = S.settings;
    const size = (st.size === "Letter" ? "letter" : st.size === "Legal" ? "legal" : "A4") + " " + st.orientation;
    $("#print-style").textContent = `@page { size: ${size}; margin: 0; }`;
}
// Monta uma cópia do documento já dividida em folhas (uma caixa por página,
// com cabeçalho, rodapé e número). Cada folha é independente, então pequenas
// diferenças de medida entre tela e impressão não se acumulam.
function buildPrintRoot() {
    paginate();
    const { W, H, m } = pageDims();
    const P = H + GAP, st = S.settings;
    const root = document.createElement("div");
    root.id = "printroot";
    const pages = [];
    const page = i => {
        while (pages.length <= i) {
            const pg = document.createElement("div");
            pg.className = "pp";
            pg.style.cssText = `width:${W}px;min-height:${H - 1}px`;
            const body = document.createElement("div");
            body.className = "ppc";
            body.style.cssText = `padding:${m.top}px ${m.right}px 0 ${m.left}px`;
            pg.appendChild(body);
            const n = pages.length + 1;
            const hfTop = Math.min(1.25 * CM, m.top * 0.5);
            const hf = (cls, text, pos) => {
                if (!text) return;
                const d = document.createElement("div");
                d.className = "pph " + cls;
                d.textContent = text;
                d.style.cssText = pos;
                pg.appendChild(d);
            };
            hf("", st.header, `left:${m.left}px;right:${m.right}px;top:${hfTop}px`);
            hf("", st.footer, `left:${m.left}px;right:${m.right}px;bottom:${hfTop}px`);
            if (st.pageNumbers !== "none") {
                const pos = st.pageNumbers === "header-right" ? `right:${m.right}px;top:${hfTop}px`
                    : st.pageNumbers === "footer-center" ? `left:0;right:0;text-align:center;bottom:${hfTop}px` : `right:${m.right}px;bottom:${hfTop}px`;
                hf("", String(n), pos);
            }
            root.appendChild(pg);
            pages.push(body);
        }
        return pages[i];
    };
    page(0);
    for (const b of doc.children) {
        if (b.classList.contains("page-break")) continue;
        const i = Math.max(0, Math.floor(b.offsetTop / P));
        const c = b.cloneNode(true);
        unpush(c);
        $$(".sel", c).forEach(n => n.classList.remove("sel"));
        const target = page(i);
        if (!target.children.length) c.style.marginTop = "0";
        target.appendChild(c);
    }
    document.body.appendChild(root);
    return root;
}
async function withPrintLayout(fn) {
    selectImage(null);
    updatePrintStyle();
    const root = buildPrintRoot();
    document.body.classList.add("printing");
    await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
    try { return await fn(); }
    finally {
        document.body.classList.remove("printing");
        root.remove();
    }
}

// ======================================================================
//  Zoom
// ======================================================================
function applyZoom(z, quiet) {
    S.zoom = Math.max(0.3, Math.min(3, z));
    $("#canvas").style.zoom = S.zoom;
    $("#zoom").value = Math.round(S.zoom * 100);
    $("#zoomVal").textContent = Math.round(S.zoom * 100) + "%";
    drawRuler();
    if (!quiet) placeImgBox();
}
function zoomFitWidth() {
    const { W } = pageDims();
    applyZoom(($("#scroller").clientWidth - 60) / W);
}
function zoomFitPage() {
    const { H } = pageDims();
    applyZoom(($("#scroller").clientHeight - 50) / H);
}

// ======================================================================
//  Régua
// ======================================================================
function drawRuler() {
    const ruler = $("#ruler");
    if (ruler.hidden) return;
    const { W, m } = pageDims();
    const z = S.zoom;
    const canvas = $("#canvas"), sc = $("#scroller");
    const left = (canvas.offsetLeft * z) - sc.scrollLeft;
    const track = $(".track", ruler);
    track.style.left = left + "px";
    track.style.width = W * z + "px";
    const area = $(".area", ruler);
    area.style.left = m.left * z + "px";
    area.style.width = (W - m.left - m.right) * z + "px";
    $(".ml", ruler).style.left = m.left * z + "px";
    $(".mr", ruler).style.left = (W - m.right) * z + "px";
    const ticks = $(".ticks", ruler);
    let html = "";
    const total = W / CM;
    for (let c = 0.5; c < total; c += 0.5) {
        const x = c * CM * z;
        const rel = Math.round((c - m.left / CM) * 2) / 2;
        if (Number.isInteger(rel) && rel !== 0) html += `<b style="left:${x}px">${Math.abs(rel)}</b>`;
        else html += `<span class="${Number.isInteger(c) ? "" : "half"}" style="left:${x}px"></span>`;
    }
    ticks.innerHTML = html;
}

function bindRuler() {
    const ruler = $("#ruler");
    for (const side of ["ml", "mr"]) {
        $("." + side, ruler).addEventListener("mousedown", e => {
            e.preventDefault();
            const { W } = pageDims();
            const track = $(".track", ruler).getBoundingClientRect();
            const move = ev => {
                let cm = (ev.clientX - track.left) / S.zoom / CM;
                cm = Math.round(cm * 4) / 4;
                const m = S.settings.margins;
                if (side === "ml") m.left = Math.max(0.5, Math.min(W / CM - m.right - 3, cm));
                else m.right = Math.max(0.5, Math.min(W / CM - m.left - 3, W / CM - cm));
                applyPage();
            };
            const up = () => { removeEventListener("mousemove", move); removeEventListener("mouseup", up); markDirty(); };
            addEventListener("mousemove", move);
            addEventListener("mouseup", up);
        });
    }
    $("#scroller").addEventListener("scroll", () => drawRuler());
    addEventListener("resize", () => { drawRuler(); placeImgBox(); });
}

// ======================================================================
//  Seleção: salvar/restaurar (por posição de texto) e blocos selecionados
// ======================================================================
let savedRange = null;
function saveRange() {
    const s = getSelection();
    if (s.rangeCount && doc.contains(s.anchorNode)) savedRange = s.getRangeAt(0).cloneRange();
}
function restoreRange() {
    if (!savedRange) return;
    doc.focus({ preventScroll: true });
    const s = getSelection();
    s.removeAllRanges();
    s.addRange(savedRange);
}
function inDoc() {
    const s = getSelection();
    return s.rangeCount && doc.contains(s.anchorNode);
}

// Posições de texto: cada caractere, <br> e <img> conta 1, e o começo de cada
// bloco (parágrafo, item, célula) também conta 1 — assim o fim de um parágrafo e
// o começo do próximo não se confundem.
const BOUNDARY = BLOCKS + ", td, th";
function leafWalker() {
    return document.createTreeWalker(doc, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT, {
        acceptNode: n => n.nodeType === 3 || n.nodeName === "BR" || n.nodeName === "IMG" || n.matches(BOUNDARY)
            ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP,
    });
}
function offsetOf(container, offset) {
    const r = document.createRange();
    r.setStart(doc, 0);
    try { r.setEnd(container, offset); } catch (e) { return 0; }
    const w = leafWalker();
    let n = 0;
    while (w.nextNode()) {
        const x = w.currentNode;
        if (x === container && x.nodeType === 3) { n += offset; break; }
        if (!r.intersectsNode(x)) {
            if (r.comparePoint(x, 0) > 0) break;
            continue;
        }
        n += x.nodeType === 3 ? x.length : 1;
    }
    return n;
}
function pointAt(n) {
    const w = leafWalker();
    let acc = 0, last = null;
    while (w.nextNode()) {
        const x = w.currentNode;
        last = x;
        if (x.nodeType === 1 && x.matches(BOUNDARY)) {
            acc += 1;
            if (n === acc && !x.firstChild) return [x, 0];
            continue;
        }
        const len = x.nodeType === 3 ? x.length : 1;
        if (x.nodeType === 3 && n <= acc + len) return [x, n - acc];
        if (x.nodeType !== 3 && n === acc) return [x.parentNode, [...x.parentNode.childNodes].indexOf(x)];
        acc += len;
    }
    if (last) return last.nodeType === 3 ? [last, last.length] : [last.parentNode, [...last.parentNode.childNodes].indexOf(last) + 1];
    return [doc, 0];
}
function getSelOffsets() {
    const s = getSelection();
    if (!s.rangeCount || !doc.contains(s.anchorNode)) return null;
    const r = s.getRangeAt(0);
    return [offsetOf(r.startContainer, r.startOffset), offsetOf(r.endContainer, r.endOffset)];
}
function setSelOffsets(o) {
    if (!o) return;
    const r = document.createRange();
    const [a, ao] = pointAt(o[0]), [b, bo] = pointAt(o[1]);
    try { r.setStart(a, ao); r.setEnd(b, bo); } catch (e) { return; }
    const s = getSelection();
    s.removeAllRanges();
    s.addRange(r);
}

// Blocos (parágrafos, títulos, itens) tocados pela seleção
function selectedBlocks() {
    const s = getSelection();
    if (!s.rangeCount) return [];
    const r = s.getRangeAt(0);
    const start = blockOf(r.startContainer);
    if (r.collapsed) return start ? [start] : [];
    const out = $$(BLOCKS, doc).filter(b => r.intersectsNode(b) && !$(BLOCKS, b));
    if (start && !out.includes(start)) out.unshift(start);
    return out.length ? out : (start ? [start] : []);
}
function blockOf(node) {
    let n = node && (node.nodeType === 3 ? node.parentElement : node);
    while (n && n !== doc) {
        if (n.matches && n.matches(BLOCKS)) return n;
        if (n.parentElement === doc) return n;
        n = n.parentElement;
    }
    return null;
}
function topBlockOf(node) {
    let n = node && (node.nodeType === 3 ? node.parentElement : node);
    while (n && n.parentElement !== doc) n = n.parentElement;
    return n && n.parentElement === doc ? n : null;
}

// ======================================================================
//  Desfazer/refazer (cobre também as mudanças feitas por código)
// ======================================================================
const history = {
    stack: [], i: -1, timer: null, bytes: 0,
    snap() { return { html: doc.innerHTML, sel: getSelOffsets() }; },
    reset() { this.stack = [this.snap()]; this.i = 0; this.bytes = this.stack[0].html.length; },
    commit() {
        clearTimeout(this.timer);
        this.timer = null;
        const s = this.snap();
        if (this.stack[this.i] && this.stack[this.i].html === s.html) { this.stack[this.i].sel = s.sel; return false; }
        this.stack.splice(this.i + 1);
        this.stack.push(s);
        this.bytes += s.html.length;
        while (this.stack.length > 2 && (this.stack.length > 120 || this.bytes > 80e6)) {
            this.bytes -= this.stack.shift().html.length;
        }
        this.i = this.stack.length - 1;
        return true;
    },
    later() { clearTimeout(this.timer); this.timer = setTimeout(() => this.commit(), 450); },
    flush() { if (this.timer) this.commit(); },
    go(d) {
        this.flush();
        const j = this.i + d;
        if (j < 0 || j >= this.stack.length) return;
        this.i = j;
        const s = this.stack[j];
        doc.innerHTML = s.html;
        doc.focus({ preventScroll: true });
        setSelOffsets(s.sel);
        markDirty(false);
        afterChange();
        caretIntoView();
    },
};

// Envolve uma alteração feita por código: registra antes e depois
function change(fn) {
    history.flush();
    if (inDoc()) history.stack[history.i].sel = getSelOffsets();
    const r = fn();
    history.commit();
    markDirty();
    afterChange();
    return r;
}

function afterChange() {
    normalizeDoc();
    schedulePaginate();
    updateToolbar();
    scheduleNav();
}

function normalizeDoc() {
    if (!doc.firstChild) { doc.innerHTML = "<p><br></p>"; return; }
    // Texto solto direto no documento vira parágrafo
    let run = null;
    for (const n of [...doc.childNodes]) {
        const inline = n.nodeType === 3 ? n.nodeValue.trim() !== "" :
            (n.nodeType === 1 && /^(B|I|U|S|SPAN|A|STRONG|EM|SUB|SUP|IMG|BR|FONT)$/.test(n.nodeName));
        if (inline) {
            if (!run) { run = document.createElement("p"); doc.insertBefore(run, n); }
            run.appendChild(n);
        } else {
            if (n.nodeType === 3) n.remove();
            run = null;
        }
    }
    // div solto (vindo de colagem) vira p
    for (const d of $$(":scope > div:not(.page-break):not(.toc)", doc)) {
        if (!$(BLOCKS + ", table, ul, ol, div", d)) {
            const p = document.createElement("p");
            p.innerHTML = d.innerHTML || "<br>";
            if (d.getAttribute("style")) p.setAttribute("style", d.getAttribute("style"));
            d.replaceWith(p);
        }
    }
    // O documento sempre termina com um parágrafo (dá para clicar depois de tabelas)
    const last = doc.lastElementChild;
    if (!last || !last.matches("p, h1, h2, h3, blockquote")) doc.appendChild(Object.assign(document.createElement("p"), { innerHTML: "<br>" }));
}

// ======================================================================
//  Comandos de formatação
// ======================================================================
function exec(cmd, val = null) {
    if (!inDoc()) restoreRange();
    change(() => document.execCommand(cmd, false, val));
}

function applyFontSize(pt) {
    pt = Math.max(1, Math.min(1638, Math.round(pt * 2) / 2));
    if (!inDoc()) restoreRange();
    S.pendingSize = pt;
    change(() => {
        document.execCommand("fontSize", false, "7");
        fixFontSizeSpans();
    });
    $("#fontSize").value = pt;
}
function fixFontSizeSpans() {
    if (!S.pendingSize) return;
    for (const el of $$('span[style*="xxx-large"], font[size="7"]', doc)) {
        if (el.nodeName === "FONT") {
            const sp = document.createElement("span");
            sp.style.fontSize = S.pendingSize + "pt";
            sp.innerHTML = el.innerHTML;
            el.replaceWith(sp);
        } else el.style.fontSize = S.pendingSize + "pt";
    }
}
function applyFont(name) {
    if (!inDoc()) restoreRange();
    change(() => document.execCommand("fontName", false, name));
    $("#fontName").value = name;
}

function currentSize() {
    const s = getSelection();
    if (!s.rangeCount) return S.settings.fontSize;
    let n = s.anchorNode;
    if (n && n.nodeType === 3) n = n.parentElement;
    if (!n || !doc.contains(n)) return S.settings.fontSize;
    return Math.round(parseFloat(getComputedStyle(n).fontSize) * 0.75 * 2) / 2;
}
function currentFont() {
    const s = getSelection();
    let n = s.rangeCount ? s.anchorNode : null;
    if (n && n.nodeType === 3) n = n.parentElement;
    if (!n || !doc.contains(n)) return S.settings.font;
    return getComputedStyle(n).fontFamily.split(",")[0].replace(/['"]/g, "").trim();
}
function stepSize(dir) {
    const cur = currentSize();
    const next = dir > 0 ? FONT_SIZES.find(s => s > cur) || cur + 10 : [...FONT_SIZES].reverse().find(s => s < cur) || Math.max(1, cur - 1);
    applyFontSize(next);
}

// Estilo do parágrafo (Normal, Título 1…)
const STYLES = [
    { id: "normal", label: "Normal", tag: "p", cls: "", css: "" },
    { id: "nospace", label: "Sem Espaçamento", tag: "p", cls: "nospace", css: "" },
    { id: "h1", label: "Título 1", tag: "h1", cls: "", css: "color:#0f4761;font-size:15px" },
    { id: "h2", label: "Título 2", tag: "h2", cls: "", css: "color:#0f4761;font-size:13.5px" },
    { id: "h3", label: "Título 3", tag: "h3", cls: "", css: "color:#0f4761;font-size:12.5px" },
    { id: "title", label: "Título", tag: "p", cls: "title", css: "font-size:17px" },
    { id: "subtitle", label: "Subtítulo", tag: "p", cls: "subtitle", css: "color:#595959" },
    { id: "quote", label: "Citação", tag: "blockquote", cls: "", css: "font-style:italic;color:#404040" },
];
function buildStyles() {
    const box = $("#styles");
    for (const st of STYLES) {
        const b = document.createElement("button");
        b.textContent = T(st.label);
        b.dataset.style = st.id;
        b.style.cssText = st.css;
        b.addEventListener("mousedown", e => e.preventDefault());
        b.addEventListener("click", () => setBlockStyle(st.id));
        box.appendChild(b);
    }
}
function styleOf(b) {
    if (!b) return "normal";
    const t = b.nodeName.toLowerCase();
    if (t === "h1" || t === "h2" || t === "h3") return t;
    if (t === "blockquote") return "quote";
    for (const c of ["title", "subtitle", "nospace"]) if (b.classList.contains(c)) return c;
    return "normal";
}
function setBlockStyle(id) {
    if (!inDoc()) restoreRange();
    const st = STYLES.find(s => s.id === id);
    const sel = getSelOffsets();
    change(() => {
        for (const b of selectedBlocks()) {
            if (b.nodeName === "LI" || b.closest("td")) {
                if (b.closest("td") && b.nodeName !== "LI") replaceBlock(b, st);
                continue;
            }
            replaceBlock(b, st);
        }
        setSelOffsets(sel);
    });
}
function replaceBlock(b, st) {
    const n = document.createElement(st.tag);
    n.innerHTML = b.innerHTML || "<br>";
    const style = b.getAttribute("style");
    if (style) n.setAttribute("style", style);
    n.classList.remove("pg-push");
    n.style.removeProperty("--push");
    if (st.cls) n.className = st.cls;
    if (!n.getAttribute("style")) n.removeAttribute("style");
    b.replaceWith(n);
    return n;
}

function setLineHeight(v) {
    if (!inDoc()) restoreRange();
    change(() => selectedBlocks().forEach(b => { b.style.lineHeight = v; }));
}
function blockStyle(prop, val) {
    if (!inDoc()) restoreRange();
    change(() => selectedBlocks().forEach(b => {
        if (val === null || val === "") b.style.removeProperty(prop); else b.style.setProperty(prop, val);
        if (!b.getAttribute("style")) b.removeAttribute("style");
    }));
}
function indent(dir) {
    if (!inDoc()) restoreRange();
    const blocks = selectedBlocks();
    if (blocks.some(b => b.nodeName === "LI")) { exec(dir > 0 ? "indent" : "outdent"); return; }
    change(() => blocks.forEach(b => {
        const cur = parseFloat(b.style.marginLeft) || 0;
        const curCm = b.style.marginLeft.endsWith("cm") ? cur : cur / CM;
        const next = Math.max(0, Math.round((curCm + dir * 1.25) * 100) / 100);
        if (next) b.style.marginLeft = next + "cm"; else b.style.removeProperty("margin-left");
        if (!b.getAttribute("style")) b.removeAttribute("style");
    }));
}

function changeCase(kind) {
    if (!inDoc()) restoreRange();
    const s = getSelection();
    const text = s.toString();
    if (!text) return;
    let out = text;
    const loc = Office.pt ? "pt-BR" : "en-US";
    if (kind === "upper") out = text.toLocaleUpperCase(loc);
    else if (kind === "lower") out = text.toLocaleLowerCase(loc);
    else if (kind === "title") out = text.toLocaleLowerCase(loc).replace(/(^|[\s(“"'-])(\p{L})/gu, (m, a, b) => a + b.toLocaleUpperCase(loc));
    else if (kind === "sentence") out = text.toLocaleLowerCase(loc).replace(/(^\s*|[.!?]\s+)(\p{L})/gu, (m, a, b) => a + b.toLocaleUpperCase(loc));
    else if (kind === "toggle") out = [...text].map(c => c === c.toLocaleUpperCase(loc) ? c.toLocaleLowerCase(loc) : c.toLocaleUpperCase(loc)).join("");
    change(() => document.execCommand("insertText", false, out));
}

function clearFormatting() {
    if (!inDoc()) restoreRange();
    change(() => {
        document.execCommand("removeFormat");
        document.execCommand("unlink");
        for (const b of selectedBlocks()) {
            if (b.nodeName === "LI") { b.removeAttribute("style"); continue; }
            const n = replaceBlock(b, STYLES[0]);
            n.removeAttribute("style");
        }
    });
}

// Pincel de formatação
const painter = { fmt: null, sticky: false };
function capturePainter(sticky) {
    const s = getSelection();
    let n = s.rangeCount ? s.anchorNode : null;
    if (n && n.nodeType === 3) n = n.parentElement;
    if (!n || !doc.contains(n)) return;
    const cs = getComputedStyle(n);
    painter.fmt = {
        bold: parseInt(cs.fontWeight) >= 600, italic: cs.fontStyle === "italic",
        underline: cs.textDecorationLine.includes("underline"), strike: cs.textDecorationLine.includes("line-through"),
        font: cs.fontFamily.split(",")[0].replace(/['"]/g, ""), size: Math.round(parseFloat(cs.fontSize) * 0.75 * 2) / 2,
        color: cs.color, bg: findBg(n),
    };
    painter.sticky = sticky;
    $('[data-act="painter"]').classList.add("on");
    doc.style.cursor = "copy";
}
function findBg(n) {
    while (n && n !== doc) {
        const b = getComputedStyle(n).backgroundColor;
        if (b && b !== "rgba(0, 0, 0, 0)" && b !== "transparent" && !n.matches(BLOCKS + ", td")) return b;
        n = n.parentElement;
    }
    return null;
}
function applyPainter() {
    const f = painter.fmt;
    if (!f || getSelection().isCollapsed) return;
    change(() => {
        document.execCommand("removeFormat");
        const set = (cmd, on) => { if (document.queryCommandState(cmd) !== on) document.execCommand(cmd); };
        set("bold", f.bold); set("italic", f.italic); set("underline", f.underline); set("strikeThrough", f.strike);
        document.execCommand("fontName", false, f.font);
        document.execCommand("foreColor", false, f.color);
        if (f.bg) document.execCommand("hiliteColor", false, f.bg);
        S.pendingSize = f.size;
        document.execCommand("fontSize", false, "7");
        fixFontSizeSpans();
    });
    if (!painter.sticky) stopPainter();
}
function stopPainter() {
    painter.fmt = null;
    $('[data-act="painter"]').classList.remove("on");
    doc.style.cursor = "";
}

// ======================================================================
//  Inserir
// ======================================================================
function insertHTML(html) {
    if (!inDoc()) restoreRange();
    if (!inDoc()) { doc.focus(); placeCaretEnd(); }
    change(() => document.execCommand("insertHTML", false, html));
}
function placeCaretEnd() {
    const r = document.createRange();
    r.selectNodeContents(doc.lastElementChild || doc);
    r.collapse(false);
    getSelection().removeAllRanges();
    getSelection().addRange(r);
}
// Bloco inteiro (tabela, quebra…) depois do parágrafo atual
function insertBlockAfterCaret(html, caretInside = true) {
    if (!inDoc()) restoreRange();
    if (!inDoc()) { doc.focus(); placeCaretEnd(); }
    change(() => {
        const s = getSelection();
        const r = s.getRangeAt(0);
        let top = topBlockOf(r.startContainer);
        const tmp = document.createElement("div");
        tmp.innerHTML = html;
        const nodes = [...tmp.childNodes];
        // Parágrafo vazio: troca por o conteúdo; senão, divide no cursor
        if (top && top.matches("p") && top.textContent === "" && !$("img", top)) {
            top.replaceWith(...nodes);
        } else if (top && top.matches("p, h1, h2, h3, blockquote") && r.collapsed) {
            const after = document.createRange();
            after.setStart(r.startContainer, r.startOffset);
            after.setEndAfter(top.lastChild || top);
            const rest = after.extractContents();
            const tail = top.cloneNode(false);
            tail.appendChild(rest);
            top.after(...nodes);
            const lastNode = nodes[nodes.length - 1];
            if (tail.textContent.trim() !== "" || $("img", tail)) lastNode.after(tail);
            if (top.textContent === "" && !$("img", top)) top.innerHTML = "<br>";
        } else if (top) {
            top.after(...nodes);
        } else doc.append(...nodes);
        const last = nodes[nodes.length - 1];
        let next = last && last.nextElementSibling;
        if (!next || !next.matches("p, h1, h2, h3")) {
            next = Object.assign(document.createElement("p"), { innerHTML: "<br>" });
            last.after(next);
        }
        const target = caretInside ? (nodes.find(n => n.nodeType === 1 && $("td", n)) ? $("td", nodes.find(n => n.nodeType === 1 && $("td", n))) : next) : next;
        const rr = document.createRange();
        rr.selectNodeContents(target);
        rr.collapse(true);
        s.removeAllRanges();
        s.addRange(rr);
    });
}

function pageBreak() { insertBlockAfterCaret('<div class="page-break" contenteditable="false"></div>'); }

function tableHTML(rows, cols) {
    const row = "<tr>" + "<td><br></td>".repeat(cols) + "</tr>";
    return `<table class="grid"><tbody>${row.repeat(rows)}</tbody></table>`;
}

async function insertImageData(url) {
    if (!url) return;
    const img = new Image();
    img.src = url;
    await img.decode().catch(() => {});
    const { W, m } = pageDims();
    const maxW = W - m.left - m.right;
    const w = Math.round(Math.min(img.naturalWidth || 300, maxW));
    insertHTML(`<img src="${url}" style="width: ${w}px">`);
}

async function linkDialog() {
    saveRange();
    const s = getSelection();
    let a = s.rangeCount ? (s.anchorNode.nodeType === 3 ? s.anchorNode.parentElement : s.anchorNode).closest("a") : null;
    if (a && !doc.contains(a)) a = null;
    const text = a ? a.textContent : s.toString();
    const [v, box] = await Office.dialog({
        title: T(a ? "Editar Link" : "Inserir Link"),
        body: `<div class="grid2"><label>${T("Texto para exibição")}</label><input class="field" id="lkText">
               <label>${T("Endereço")}</label><input class="field" id="lkUrl" placeholder="https://"></div>`,
        actions: [...(a ? [{ label: T("Remover Link"), value: "remove", danger: true }] : []),
            { label: T("Cancelar"), value: null }, { label: "OK", value: "ok", primary: true }],
        onOpen: b => { $("#lkText", b).value = text; $("#lkUrl", b).value = a ? a.getAttribute("href") : ""; if (text) setTimeout(() => $("#lkUrl", b).focus(), 40); },
    });
    if (!v) return;
    restoreRange();
    if (v === "remove") {
        change(() => { const r = document.createRange(); r.selectNodeContents(a); getSelection().removeAllRanges(); getSelection().addRange(r); document.execCommand("unlink"); });
        return;
    }
    let url = $("#lkUrl", box).value.trim();
    const label = $("#lkText", box).value || url;
    if (!url) return;
    if (!/^[a-z]+:/i.test(url)) url = (url.includes("@") && !url.includes("/") ? "mailto:" : "https://") + url;
    if (a) change(() => { a.href = url; a.textContent = label; });
    else insertHTML(`<a href="${Office.esc(url)}">${Office.esc(label)}</a>`);
}

async function headerFooterDialog(focus = "header") {
    const st = S.settings;
    const [v, box] = await Office.dialog({
        title: T("Cabeçalho e Rodapé"),
        body: `<div class="grid2" style="grid-template-columns:auto 1fr">
            <label>${T("Cabeçalho")}</label><textarea class="field" id="hfH" rows="2"></textarea>
            <label>${T("Rodapé")}</label><textarea class="field" id="hfF" rows="2"></textarea>
            <label>${T("Número de página")}</label><select class="field" id="hfN">
              <option value="none">${T("Nenhum")}</option><option value="footer-right">${T("Rodapé, à direita")}</option>
              <option value="footer-center">${T("Rodapé, no centro")}</option><option value="header-right">${T("Cabeçalho, à direita")}</option></select></div>`,
        actions: [{ label: T("Cancelar"), value: null }, { label: "OK", value: true, primary: true }],
        onOpen: b => { $("#hfH", b).value = st.header; $("#hfF", b).value = st.footer; $("#hfN", b).value = st.pageNumbers;
            setTimeout(() => $(focus === "footer" ? "#hfF" : "#hfH", b).focus(), 40); },
    });
    if (!v) return;
    st.header = $("#hfH", box).value;
    st.footer = $("#hfF", box).value;
    st.pageNumbers = $("#hfN", box).value;
    markDirty();
    renderSheets();
    updatePrintStyle();
}

function insertTOC() {
    paginate();
    const { H } = pageDims();
    const heads = $$("h1, h2, h3", doc);
    if (!heads.length) { Office.toast(T("Use os estilos Título 1, 2 e 3 para montar o sumário")); return; }
    const rows = heads.map(h => {
        const page = Math.floor(h.offsetTop / (H + GAP)) + 1;
        const lvl = h.nodeName[1];
        return `<p class="t${lvl}" contenteditable="false"><span>${Office.esc(h.textContent.trim())}</span><span class="dots"></span><span>${page}</span></p>`;
    }).join("");
    const html = `<div class="toc" contenteditable="false"><p class="toc-title">${T("Sumário")}</p>${rows}</div>`;
    const old = $(".toc", doc);
    if (old) change(() => { old.outerHTML = html; });
    else insertBlockAfterCaret(html);
}

// ======================================================================
//  Tabelas
// ======================================================================
function curCell() {
    const s = getSelection();
    if (!s.rangeCount) return null;
    let n = s.anchorNode;
    n = n && (n.nodeType === 3 ? n.parentElement : n);
    const td = n && n.closest("td, th");
    return td && doc.contains(td) ? td : null;
}
function tableOp(op) {
    const td = curCell() || (savedRange && (() => { restoreRange(); return curCell(); })());
    if (!td) return;
    const tr = td.parentElement, table = td.closest("table");
    const ci = td.cellIndex;
    const emptyCell = () => Object.assign(document.createElement("td"), { innerHTML: "<br>" });
    change(() => {
        switch (op) {
            case "rowAbove": case "rowBelow": {
                const n = document.createElement("tr");
                const count = [...tr.cells].reduce((a, c) => a + c.colSpan, 0);
                for (let i = 0; i < count; i++) n.appendChild(emptyCell());
                op === "rowAbove" ? tr.before(n) : tr.after(n);
                break;
            }
            case "colLeft": case "colRight":
                for (const row of table.rows) {
                    const c = row.cells[Math.min(ci, row.cells.length - 1)];
                    const n = emptyCell();
                    if (c) (op === "colLeft" ? c.before(n) : c.after(n)); else row.appendChild(n);
                }
                break;
            case "delRow":
                tr.remove();
                if (!table.rows.length) table.remove();
                break;
            case "delCol":
                for (const row of table.rows) { const c = row.cells[Math.min(ci, row.cells.length - 1)]; c && c.remove(); }
                if (!table.rows[0] || !table.rows[0].cells.length) table.remove();
                break;
            case "delTable": {
                const p = Object.assign(document.createElement("p"), { innerHTML: "<br>" });
                table.replaceWith(p);
                const r = document.createRange(); r.selectNodeContents(p); r.collapse(true);
                getSelection().removeAllRanges(); getSelection().addRange(r);
                break;
            }
            case "mergeRight": {
                const nx = td.nextElementSibling;
                if (!nx) break;
                if (nx.textContent.trim() || $("img", nx)) td.insertAdjacentHTML("beforeend", (td.textContent.trim() ? " " : "") + nx.innerHTML);
                td.colSpan += nx.colSpan;
                nx.remove();
                break;
            }
            case "split":
                if (td.colSpan > 1) { td.colSpan -= 1; td.after(emptyCell()); }
                else for (const row of table.rows) {
                    if (row === tr) td.after(emptyCell());
                    else { const c = row.cells[Math.min(ci, row.cells.length - 1)]; if (c) c.colSpan += 1; }
                }
                break;
            case "headerRow": {
                const first = table.rows[0];
                const on = first.dataset.head === "1";
                for (const c of first.cells) {
                    if (on) { c.style.removeProperty("background-color"); c.innerHTML = c.innerHTML.replace(/^<b>([\s\S]*)<\/b>$/, "$1"); }
                    else { c.style.backgroundColor = "#dbe5f1"; if (!/^<b>/.test(c.innerHTML)) c.innerHTML = `<b>${c.innerHTML}</b>`; }
                    if (!c.getAttribute("style")) c.removeAttribute("style");
                }
                if (on) delete first.dataset.head; else first.dataset.head = "1";
                break;
            }
            case "fit": table.style.width = "100%"; table.querySelectorAll("td").forEach(c => c.style.removeProperty("width")); break;
        }
    });
}
function tableStyle(kind) {
    const td = curCell();
    if (!td) return;
    const table = td.closest("table");
    change(() => {
        table.classList.remove("nogrid");
        const rows = [...table.rows];
        rows.forEach((r, i) => [...r.cells].forEach(c => {
            c.style.removeProperty("background-color");
            if (kind === "header" && i === 0) c.style.backgroundColor = "#dbe5f1";
            if (kind === "zebra" && i % 2 === 1) c.style.backgroundColor = "#f2f2f2";
            if (kind === "zebra" && i === 0) c.style.backgroundColor = "#d9d9d9";
            if (!c.getAttribute("style")) c.removeAttribute("style");
        }));
        if (kind === "none") table.classList.add("nogrid");
    });
}
function shadeCells(color) {
    const cells = $$("td.sel", doc);
    const list = cells.length ? cells : [curCell()].filter(Boolean);
    change(() => list.forEach(c => { if (color) c.style.backgroundColor = color; else c.style.removeProperty("background-color"); if (!c.getAttribute("style")) c.removeAttribute("style"); }));
}

// Seleção de várias células com o mouse
let cellDrag = null;
doc.addEventListener("mousedown", e => {
    $$("td.sel", doc).forEach(c => c.classList.remove("sel"));
    const td = e.target.closest && e.target.closest("td");
    cellDrag = td ? td : null;
});
doc.addEventListener("mousemove", e => {
    if (!cellDrag || !(e.buttons & 1)) return;
    const td = e.target.closest && e.target.closest("td");
    if (!td || td === cellDrag || td.closest("table") !== cellDrag.closest("table")) return;
    const t = td.closest("table");
    const a = [cellDrag.parentElement.rowIndex, cellDrag.cellIndex], b = [td.parentElement.rowIndex, td.cellIndex];
    $$("td.sel", t).forEach(c => c.classList.remove("sel"));
    for (let r = Math.min(a[0], b[0]); r <= Math.max(a[0], b[0]); r++)
        for (let c = Math.min(a[1], b[1]); c <= Math.max(a[1], b[1]); c++) t.rows[r] && t.rows[r].cells[c] && t.rows[r].cells[c].classList.add("sel");
});

// ======================================================================
//  Imagens: seleção, alças de tamanho e aba Imagem
// ======================================================================
let selImg = null;
function selectImage(img) {
    if (selImg) selImg.classList.remove("sel");
    selImg = img;
    if (img) {
        img.classList.add("sel");
        const r = document.createRange();
        r.selectNode(img);
        getSelection().removeAllRanges();
        getSelection().addRange(r);
    }
    placeImgBox();
    const tab = $('#tabs [data-tab="image"]');
    tab.hidden = !img;
    if (img) { Office.showTab("image"); syncImageFields(); }
    else if (tab.classList.contains("on")) Office.showTab("home");
}
function placeImgBox() {
    const box = $("#imgbox");
    if (!selImg || !doc.contains(selImg)) { box.hidden = true; return; }
    box.hidden = false;
    const z = S.zoom;
    const cr = $("#canvas").getBoundingClientRect(), ir = selImg.getBoundingClientRect();
    box.style.left = (ir.left - cr.left) / z + "px";
    box.style.top = (ir.top - cr.top) / z + "px";
    box.style.width = ir.width / z + "px";
    box.style.height = ir.height / z + "px";
    $(".sz", box).textContent = Math.round(ir.width / z) + " × " + Math.round(ir.height / z);
}
function syncImageFields() {
    if (!selImg) return;
    const { W, m } = pageDims();
    const w = Math.round(selImg.getBoundingClientRect().width / S.zoom);
    $("#imgW").value = w;
    const pct = Math.round(w / (W - m.left - m.right) * 100);
    $("#imgRange").value = pct;
    $("#imgPct").textContent = pct + "%";
}
function setImgWidth(px, commit = true) {
    if (!selImg) return;
    const { W, m } = pageDims();
    px = Math.max(16, Math.min(W - m.left - m.right, Math.round(px)));
    const f = () => { selImg.style.width = px + "px"; selImg.style.removeProperty("height"); };
    commit ? change(f) : f();
    placeImgBox();
    syncImageFields();
    schedulePaginate();
}
$$("#imgbox .h").forEach(h => h.addEventListener("mousedown", e => {
    e.preventDefault();
    e.stopPropagation();
    if (!selImg) return;
    const startX = e.clientX, startW = selImg.getBoundingClientRect().width / S.zoom;
    const dir = h.classList.contains("ne") || h.classList.contains("se") ? 1 : -1;
    history.flush();
    $("#imgbox").classList.add("drag");
    const move = ev => setImgWidth(startW + dir * (ev.clientX - startX) / S.zoom, false);
    const up = () => {
        removeEventListener("mousemove", move); removeEventListener("mouseup", up);
        $("#imgbox").classList.remove("drag");
        history.commit(); markDirty(); paginate();
    };
    addEventListener("mousemove", move);
    addEventListener("mouseup", up);
}));

// ======================================================================
//  Localizar e substituir
// ======================================================================
const find = { matches: [], cur: -1 };
function runFind(q, keepCur) {
    find.matches = [];
    if (CSS.highlights) { CSS.highlights.delete("find"); CSS.highlights.delete("findcur"); }
    if (!q) { find.cur = -1; updateFindUI(); return; }
    const nodes = [];
    const w = document.createTreeWalker(doc, NodeFilter.SHOW_TEXT);
    let text = "";
    while (w.nextNode()) { nodes.push([w.currentNode, text.length]); text += w.currentNode.nodeValue; }
    const flags = $("#findCase").checked ? "g" : "gi";
    let pat = q.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    if ($("#findWord").checked) pat = `(?<![\\p{L}\\p{N}])${pat}(?![\\p{L}\\p{N}])`;
    let re;
    try { re = new RegExp(pat, flags + "u"); } catch (e) { return; }
    const locate = pos => {
        let lo = 0, hi = nodes.length - 1;
        while (lo < hi) { const mid = (lo + hi + 1) >> 1; if (nodes[mid][1] <= pos) lo = mid; else hi = mid - 1; }
        return [nodes[lo][0], pos - nodes[lo][1]];
    };
    let m;
    while ((m = re.exec(text)) && find.matches.length < 5000) {
        if (!m[0].length) { re.lastIndex++; continue; }
        const r = document.createRange();
        const [a, ao] = locate(m.index), [b, bo] = locate(m.index + m[0].length - 1);
        r.setStart(a, ao);
        r.setEnd(b, bo + 1);
        find.matches.push(r);
    }
    if (!keepCur || find.cur >= find.matches.length) {
        // primeiro resultado depois do cursor
        const s = getSelection();
        find.cur = 0;
        if (s.rangeCount && doc.contains(s.anchorNode)) {
            const i = find.matches.findIndex(r => r.compareBoundaryPoints(Range.START_TO_START, s.getRangeAt(0)) >= 0);
            find.cur = i < 0 ? 0 : i;
        }
    }
    if (!find.matches.length) find.cur = -1;
    if (CSS.highlights && find.matches.length) CSS.highlights.set("find", new Highlight(...find.matches));
    showCur();
    updateFindUI();
}
function showCur(select) {
    if (!CSS.highlights) return;
    CSS.highlights.delete("findcur");
    const r = find.matches[find.cur];
    if (!r) return;
    CSS.highlights.set("findcur", new Highlight(r));
    const rect = r.getBoundingClientRect(), sc = $("#scroller").getBoundingClientRect();
    if (rect.top < sc.top + 40 || rect.bottom > sc.bottom - 40)
        $("#scroller").scrollTop += rect.top - sc.top - sc.height / 3;
    if (select) { getSelection().removeAllRanges(); getSelection().addRange(r.cloneRange()); }
}
function stepFind(d) {
    if (!find.matches.length) return;
    find.cur = (find.cur + d + find.matches.length) % find.matches.length;
    showCur();
    updateFindUI();
}
function updateFindUI() {
    const n = find.matches.length;
    $("#findCount").textContent = $("#navFind").value ? (n ? `${find.cur + 1} ${T("de")} ${n}` : T("Nenhum resultado")) : "";
    if ($(".navtabs .on").dataset.nt === "results") renderResults();
}
function replaceOne() {
    const r = find.matches[find.cur];
    if (!r) return;
    const rep = $("#navReplace").value;
    change(() => { r.deleteContents(); r.insertNode(document.createTextNode(rep)); doc.normalize(); });
    runFind($("#navFind").value, true);
}
function replaceAll() {
    const rep = $("#navReplace").value;
    const n = find.matches.length;
    if (!n) return;
    change(() => { for (const r of [...find.matches].reverse()) { r.deleteContents(); r.insertNode(document.createTextNode(rep)); } doc.normalize(); });
    runFind($("#navFind").value);
    Office.toast(`${n} ${T(n === 1 ? "substituição feita" : "substituições feitas")}`);
}

// ======================================================================
//  Painel de navegação (títulos e resultados)
// ======================================================================
function bindNav() {
    $$(".navtabs button").forEach(b => b.addEventListener("click", () => {
        $$(".navtabs button").forEach(x => x.classList.toggle("on", x === b));
        renderNav();
    }));
    const nf = $("#navFind");
    nf.addEventListener("input", () => { runFind(nf.value); if (nf.value) switchNavTab("results"); });
    nf.addEventListener("keydown", e => {
        if (e.key === "Enter") { e.preventDefault(); stepFind(e.shiftKey ? -1 : 1); }
        if (e.key === "Escape") { closeNav(); doc.focus(); }
    });
    $("#findCase").addEventListener("change", () => runFind(nf.value));
    $("#findWord").addEventListener("change", () => runFind(nf.value));
    $("#navReplace").addEventListener("keydown", e => { if (e.key === "Enter") { e.preventDefault(); replaceOne(); } });
    const qf = $("#quickfind");
    qf.addEventListener("keydown", e => {
        if (e.key === "Enter") { e.preventDefault(); openNav(false, qf.value); qf.value = ""; }
        if (e.key === "Escape") { qf.value = ""; doc.focus(); }
    });
}
function switchNavTab(id) {
    $$(".navtabs button").forEach(x => x.classList.toggle("on", x.dataset.nt === id));
    renderNav();
}
function openNav(replace, query) {
    $("#nav").hidden = false;
    $("#optNav").checked = true;
    $(".replace", $("#nav")).hidden = !replace;
    const nf = $("#navFind");
    const sel = getSelection().toString();
    if (query !== undefined) nf.value = query;
    else if (sel && sel.length < 80 && !sel.includes("\n")) nf.value = sel;
    nf.focus();
    nf.select();
    if (nf.value) { runFind(nf.value); switchNavTab("results"); } else renderNav();
    setTimeout(() => { drawRuler(); placeImgBox(); }, 320);
}
function closeNav() {
    $("#nav").hidden = true;
    $("#optNav").checked = false;
    runFind("");
    setTimeout(() => { drawRuler(); placeImgBox(); }, 30);
}
let navTimer = null;
function scheduleNav() {
    if ($("#nav").hidden) return;
    clearTimeout(navTimer);
    navTimer = setTimeout(() => {
        if ($("#navFind").value) runFind($("#navFind").value, true);
        renderNav();
    }, 400);
}
function renderNav() {
    if ($("#nav").hidden) return;
    if ($(".navtabs .on").dataset.nt === "results") { renderResults(); return; }
    const list = $("#navList");
    const heads = $$("h1, h2, h3, p.title", doc).filter(h => !h.closest(".toc"));
    if (!heads.length) { list.innerHTML = `<div class="empty">${T("Use os estilos de Título para que eles apareçam aqui.")}</div>`; return; }
    list.innerHTML = "";
    for (const h of heads) {
        const b = document.createElement("button");
        const lvl = h.nodeName === "P" ? 1 : +h.nodeName[1];
        b.className = "h l" + lvl;
        b.textContent = h.textContent.trim() || T("(título vazio)");
        b.addEventListener("click", () => {
            const r = document.createRange();
            r.selectNodeContents(h);
            r.collapse(true);
            getSelection().removeAllRanges();
            getSelection().addRange(r);
            doc.focus({ preventScroll: true });
            $("#scroller").scrollTop = h.offsetTop * S.zoom - 30;
        });
        list.appendChild(b);
    }
}
function renderResults() {
    const list = $("#navList");
    if (!$("#navFind").value) { list.innerHTML = `<div class="empty">${T("Digite algo na caixa acima para procurar.")}</div>`; return; }
    if (!find.matches.length) { list.innerHTML = `<div class="empty">${T("Nenhum resultado.")}</div>`; return; }
    list.innerHTML = "";
    find.matches.slice(0, 300).forEach((r, i) => {
        const node = r.startContainer.nodeValue || "";
        const a = Math.max(0, r.startOffset - 30);
        const before = node.slice(a, r.startOffset), word = r.toString(), after = (r.endContainer.nodeValue || "").slice(r.endOffset, r.endOffset + 40);
        const b = document.createElement("button");
        b.className = "r" + (i === find.cur ? " cur" : "");
        b.innerHTML = `${a > 0 ? "…" : ""}${Office.esc(before)}<mark>${Office.esc(word)}</mark>${Office.esc(after)}…`;
        b.addEventListener("click", () => { find.cur = i; showCur(true); updateFindUI(); });
        list.appendChild(b);
    });
}

// ======================================================================
//  Barra de ferramentas: estado conforme o cursor
// ======================================================================
let tbTimer = null;
function updateToolbar() {
    clearTimeout(tbTimer);
    tbTimer = setTimeout(() => {
        if (!inDoc()) return;
        for (const b of $$("[data-cmd]")) {
            try { b.classList.toggle("on", document.queryCommandState(b.dataset.cmd)); } catch (e) {}
        }
        for (const b of $$("[data-state]")) {
            try { b.classList.toggle("on", document.queryCommandState(b.dataset.state)); } catch (e) {}
        }
        if (document.activeElement !== $("#fontName")) $("#fontName").value = displayFont(currentFont());
        if (document.activeElement !== $("#fontSize")) $("#fontSize").value = currentSize();
        const blk = blockOf(getSelection().anchorNode);
        const st = styleOf(blk);
        $$("#styles button").forEach(b => b.classList.toggle("on", b.dataset.style === st));
        // Recuo/espaçamento (aba Layout)
        if (blk) {
            const cs = getComputedStyle(blk);
            if (document.activeElement !== $("#indLeft")) $("#indLeft").value = round2(parseFloat(cs.marginLeft) / CM);
            if (document.activeElement !== $("#indFirst")) $("#indFirst").value = round2(parseFloat(cs.textIndent) / CM);
            if (document.activeElement !== $("#spBefore")) $("#spBefore").value = Math.round(parseFloat(cs.marginTop) * 0.75);
            if (document.activeElement !== $("#spAfter")) $("#spAfter").value = Math.round(parseFloat(cs.marginBottom) * 0.75);
        }
        // Abas de contexto
        const inTable = !!curCell();
        const tt = $('#tabs [data-tab="table"]');
        if (tt.hidden === inTable) {
            tt.hidden = !inTable;
            if (!inTable && tt.classList.contains("on")) Office.showTab("home");
        }
        updateStatus();
    }, 60);
}
const round2 = n => Math.round(n * 100) / 100;
const FONT_ALIAS = { carlito: "Calibri", caladea: "Cambria", "liberation sans": "Arial", "liberation serif": "Times New Roman", "liberation mono": "Courier New" };
function displayFont(f) { return FONT_ALIAS[f.toLowerCase()] || f; }

let statusTimer = null;
function updateStatus() {
    clearTimeout(statusTimer);
    statusTimer = setTimeout(() => {
        const text = doc.innerText || "";
        const words = (text.match(/[\p{L}\p{N}][\p{L}\p{N}'’\-]*/gu) || []).length;
        let page = 1;
        const s = getSelection();
        if (s.rangeCount && doc.contains(s.anchorNode)) {
            const r = s.getRangeAt(0).getBoundingClientRect();
            const cr = $("#canvas").getBoundingClientRect();
            const { H } = pageDims();
            if (r.top || r.bottom) page = Math.min(S.pages, Math.max(1, Math.floor((r.top - cr.top) / S.zoom / (H + GAP)) + 1));
        }
        $("#stPage").textContent = `${T("Página")} ${page} ${T("de")} ${S.pages}`;
        $("#stWords").textContent = `${words.toLocaleString(Office.pt ? "pt-BR" : "en-US")} ${T(words === 1 ? "palavra" : "palavras")}`;
    }, 150);
}

function caretIntoView() {
    const s = getSelection();
    if (!s.rangeCount) return;
    let r = s.getRangeAt(0).getBoundingClientRect();
    if (!r.top && !r.bottom) {
        const n = s.anchorNode && (s.anchorNode.nodeType === 3 ? s.anchorNode.parentElement : s.anchorNode);
        if (!n || !n.getBoundingClientRect) return;
        r = n.getBoundingClientRect();
    }
    const sc = $("#scroller").getBoundingClientRect();
    if (r.bottom > sc.bottom - 30) $("#scroller").scrollTop += r.bottom - sc.bottom + 80;
    else if (r.top < sc.top + 10) $("#scroller").scrollTop -= sc.top - r.top + 80;
}

// ======================================================================
//  Editor: eventos
// ======================================================================
function bindEditor() {
    doc.addEventListener("input", e => {
        fixFontSizeSpans();
        markDirty();
        history.later();
        if (e.inputType === "insertParagraph" || e.inputType === "deleteContentBackward" || e.inputType === "insertFromPaste") normalizeDoc();
        schedulePaginate();
        updateToolbar();
        scheduleNav();
        if (selImg && !doc.contains(selImg)) selectImage(null);
    });
    doc.addEventListener("beforeinput", e => {
        if (e.inputType === "historyUndo") { e.preventDefault(); history.go(-1); }
        if (e.inputType === "historyRedo") { e.preventDefault(); history.go(1); }
    });
    document.addEventListener("selectionchange", () => {
        if (inDoc()) { saveRange(); updateToolbar(); }
    });
    doc.addEventListener("mouseup", () => { if (painter.fmt) applyPainter(); });
    doc.addEventListener("click", e => {
        const img = e.target.closest("img");
        selectImage(img && doc.contains(img) ? img : null);
        const a = e.target.closest("a");
        if (a && (e.ctrlKey || e.metaKey)) { e.preventDefault(); Office.B.openExternal(a.href); }
    });
    doc.addEventListener("dblclick", e => {
        if (e.target.closest(".toc")) insertTOC();
    });
    doc.addEventListener("keydown", e => {
        if (selImg && (e.key === "Delete" || e.key === "Backspace")) {
            e.preventDefault();
            const img = selImg;
            selectImage(null);
            change(() => img.remove());
            return;
        }
        if (e.key === "Tab" && !e.ctrlKey && !e.altKey) {
            const td = curCell();
            if (td) {
                e.preventDefault();
                const cells = $$("td, th", td.closest("table"));
                let i = cells.indexOf(td) + (e.shiftKey ? -1 : 1);
                if (i >= cells.length) { tableOp("rowBelow"); return focusCell($$("td, th", td.closest("table"))[i]); }
                return focusCell(cells[Math.max(0, i)]);
            }
            const blk = blockOf(getSelection().anchorNode);
            if (blk && blk.nodeName === "LI") { e.preventDefault(); exec(e.shiftKey ? "outdent" : "indent"); return; }
            e.preventDefault();
            exec("insertText", "\t");
        }
    });
    doc.addEventListener("paste", onPaste);
    doc.addEventListener("drop", onDrop);
    doc.addEventListener("dragover", e => { if ([...e.dataTransfer.types].includes("Files")) e.preventDefault(); });

    // Imagens que carregam depois mudam a altura das páginas
    new MutationObserver(muts => {
        for (const m of muts) for (const n of m.addedNodes)
            if (n.nodeType === 1) (n.nodeName === "IMG" ? [n] : $$("img", n)).forEach(i => i.complete || i.addEventListener("load", schedulePaginate, { once: true }));
    }).observe(doc, { childList: true, subtree: true });

    document.addEventListener("keydown", onShortcut, true);
    $("#scroller").addEventListener("wheel", e => {
        if (!e.ctrlKey) return;
        e.preventDefault();
        applyZoom(S.zoom * (e.deltaY < 0 ? 1.1 : 1 / 1.1));
    }, { passive: false });
    $("#scroller").addEventListener("scroll", () => placeImgBox());
    // Clique na área cinza abaixo do texto: cursor no fim
    $("#scroller").addEventListener("mousedown", e => {
        if (e.target === $("#scroller") || e.target === $("#canvas")) { e.preventDefault(); doc.focus(); placeCaretEnd(); }
    });
}
function focusCell(td) {
    if (!td) return;
    const r = document.createRange();
    r.selectNodeContents(td);
    getSelection().removeAllRanges();
    getSelection().addRange(r);
}

// ---------- Colar ----------
const ALLOWED = new Set(["P", "H1", "H2", "H3", "H4", "H5", "H6", "B", "STRONG", "I", "EM", "U", "S", "STRIKE", "DEL", "SUB", "SUP",
    "A", "UL", "OL", "LI", "TABLE", "TBODY", "THEAD", "TR", "TD", "TH", "BR", "IMG", "SPAN", "BLOCKQUOTE", "DIV", "HR", "FONT"]);
const KEEP_CSS = ["font-weight", "font-style", "text-decoration", "text-decoration-line", "color", "background-color",
    "font-size", "font-family", "text-align", "margin-left", "text-indent", "vertical-align", "width"];
function sanitize(html) {
    const tpl = document.createElement("template");
    tpl.innerHTML = html.replace(/<!--[\s\S]*?-->/g, "");
    const walk = el => {
        for (const n of [...el.childNodes]) {
            if (n.nodeType === 3) continue;
            if (n.nodeType !== 1) { n.remove(); continue; }
            if (/^(SCRIPT|STYLE|META|LINK|TITLE|HEAD|O:P|XML|svg|SVG|BUTTON|INPUT|SELECT|TEXTAREA|IFRAME|OBJECT)$/i.test(n.nodeName)) { n.remove(); continue; }
            walk(n);
            if (!ALLOWED.has(n.nodeName)) { n.replaceWith(...n.childNodes); continue; }
            const keep = {};
            for (const p of KEEP_CSS) {
                const v = n.style && n.style.getPropertyValue(p);
                if (v && !(p === "color" && /^(rgb\(0, 0, 0\)|#000000|windowtext)$/i.test(v)) &&
                    !(p === "background-color" && /transparent|rgba\(0, 0, 0, 0\)/.test(v)) &&
                    !(p === "width" && n.nodeName !== "IMG")) keep[p] = v;
            }
            const href = n.getAttribute("href"), src = n.getAttribute("src"), colspan = n.getAttribute("colspan");
            for (const a of [...n.attributes]) n.removeAttribute(a.name);
            for (const [k, v] of Object.entries(keep)) n.style.setProperty(k, v);
            if (href && n.nodeName === "A" && !/^javascript:/i.test(href)) n.setAttribute("href", href);
            if (src && n.nodeName === "IMG") n.setAttribute("src", src);
            if (colspan && n.nodeName === "TD") n.setAttribute("colspan", colspan);
            if (n.nodeName === "TABLE") n.className = "grid";
            if (n.nodeName === "SPAN" && !n.getAttribute("style")) n.replaceWith(...n.childNodes);
        }
    };
    walk(tpl.content);
    const div = document.createElement("div");
    div.appendChild(tpl.content);
    return div.innerHTML;
}
async function onPaste(e) {
    const cd = e.clipboardData;
    const files = [...cd.files].filter(f => f.type.startsWith("image/"));
    if (files.length) {
        e.preventDefault();
        for (const f of files) await insertImageData(await fileToData(f));
        return;
    }
    const html = cd.getData("text/html");
    e.preventDefault();
    if (html && !S.pastePlain) {
        let clean = sanitize(html);
        insertHTML(clean);
        embedRemoteImages();
    } else {
        const text = cd.getData("text/plain");
        if (!text) return;
        const parts = text.replace(/\r\n/g, "\n").split("\n");
        if (parts.length === 1) exec("insertText", text);
        else insertHTML(parts.map(p => `<p>${Office.esc(p) || "<br>"}</p>`).join(""));
    }
    S.pastePlain = false;
}
function fileToData(f) {
    return new Promise(res => { const r = new FileReader(); r.onload = () => res(r.result); r.readAsDataURL(f); });
}
// Imagens coladas da internet ficam guardadas no documento
async function embedRemoteImages() {
    for (const img of $$('img:not([src^="data:"])', doc)) {
        try {
            const blob = await (await fetch(img.src)).blob();
            img.src = await fileToData(blob);
        } catch (e) { img.remove(); }
    }
}
async function onDrop(e) {
    const files = [...e.dataTransfer.files].filter(f => f.type.startsWith("image/"));
    if (!files.length) return;
    e.preventDefault();
    const pos = document.caretPositionFromPoint ? document.caretPositionFromPoint(e.clientX, e.clientY) : null;
    if (pos) { const r = document.createRange(); r.setStart(pos.offsetNode, pos.offset); getSelection().removeAllRanges(); getSelection().addRange(r); }
    for (const f of files) await insertImageData(await fileToData(f));
}

// ---------- Atalhos do Word ----------
function onShortcut(e) {
    const k = e.key.toLowerCase();
    const ctrl = e.ctrlKey || e.metaKey;
    if ($(".scrim")) return;
    if ($("#backstage").classList.contains("on")) {
        if (e.key === "Escape") { e.preventDefault(); closeBackstage(); }
        if (ctrl && k === "o") { e.preventDefault(); openDialog(); }
        if (ctrl && k === "n") { e.preventDefault(); Office.B.newWindow(""); }
        return;
    }
    const run = (fn) => { e.preventDefault(); e.stopPropagation(); fn(); };
    if (e.key === "F12") return run(saveAs);
    if (e.key === "F7") return run(toggleSpell);
    if (e.key === "Escape") {
        if (document.body.classList.contains("reading")) return run(() => setView("print"));
        if (document.body.classList.contains("focus")) return run(() => document.body.classList.remove("focus"));
        if (painter.fmt) return run(stopPainter);
        if (!$("#nav").hidden && document.activeElement && $("#nav").contains(document.activeElement)) return run(closeNav);
    }
    if (!ctrl) return;
    if (e.key === "F1") return run(() => $("#ribbon").classList.toggle("hidden"));
    if (e.altKey) {
        if (k === "1") return run(() => setBlockStyle("h1"));
        if (k === "2") return run(() => setBlockStyle("h2"));
        if (k === "3") return run(() => setBlockStyle("h3"));
        return;
    }
    if (e.shiftKey) {
        if (k === "s") return run(saveAs);
        if (k === "n") return run(() => setBlockStyle("normal"));
        if (k === "v") return run(() => { S.pastePlain = true; document.execCommand("paste"); });
        if (e.key === ">" || k === "." ) return run(() => stepSize(1));
        if (e.key === "<" || k === ",") return run(() => stepSize(-1));
        if (e.key === "+" || k === "=") return run(() => exec("superscript"));
        if (e.key === "*" || k === "8") return run(toggleMarks);
        if (k === "z") return run(() => history.go(1));
        if (k === "c") return run(() => capturePainter(false));
        return;
    }
    switch (k) {
        case "s": return run(save);
        case "o": return run(openDialog);
        case "n": return run(() => Office.B.newWindow(""));
        case "p": return run(printDoc);
        case "f": return run(() => openNav(false));
        case "h": return run(() => openNav(true));
        case "k": return run(linkDialog);
        case "z": return run(() => history.go(-1));
        case "y": return run(() => history.go(1));
        case "e": return run(() => exec("justifyCenter"));
        case "l": return run(() => exec("justifyLeft"));
        case "r": return run(() => exec("justifyRight"));
        case "j": return run(() => exec("justifyFull"));
        case "]": return run(() => stepSize(1));
        case "[": return run(() => stepSize(-1));
        case "=": return run(() => exec("subscript"));
        case "1": return run(() => setLineHeight("1"));
        case "2": return run(() => setLineHeight("2"));
        case "5": return run(() => setLineHeight("1.5"));
        case " ": return run(() => exec("removeFormat"));
        case "enter": return run(pageBreak);
        case "0": return run(() => applyZoom(1));
        case "+": return run(() => applyZoom(S.zoom * 1.1));
        case "-": return run(() => applyZoom(S.zoom / 1.1));
        case "w": return run(closeDoc);
        case "b": case "i": case "u":
            if (!inDoc()) return;
            return run(() => exec({ b: "bold", i: "italic", u: "underline" }[k]));
    }
}

function toggleMarks() {
    document.body.classList.toggle("marks");
    $('[data-act="marks"]').classList.toggle("on", document.body.classList.contains("marks"));
}
function toggleSpell() {
    doc.spellcheck = !doc.spellcheck;
    // força o navegador a revisar de novo
    const html = doc.innerHTML; doc.innerHTML = html;
    $('[data-act="spell"]').classList.toggle("on", doc.spellcheck);
    Office.toast(T(doc.spellcheck ? "Verificação ortográfica ligada" : "Verificação ortográfica desligada"));
}

// ======================================================================
//  Modos de exibição
// ======================================================================
function setView(v) {
    const body = document.body;
    body.classList.remove("reading", "web");
    doc.contentEditable = "true";
    if (v === "read") {
        body.classList.add("reading");
        doc.contentEditable = "false";
        ensureExitButton();
    } else if (v === "web") body.classList.add("web");
    S.view = v === "web" ? "web" : "print";
    $$("[data-view]").forEach(b => b.classList.toggle("on", b.dataset.view === (v === "read" ? "print" : v)));
    setTimeout(() => { paginate(); drawRuler(); placeImgBox(); }, 10);
}
function ensureExitButton() {
    if ($(".exitmode")) return;
    const b = document.createElement("button");
    b.className = "exitmode";
    b.innerHTML = `<i style="font-size:18px">close_fullscreen</i>${T("Sair")} (Esc)`;
    b.addEventListener("click", () => { document.body.classList.remove("focus"); setView("print"); });
    document.body.appendChild(b);
}

// ======================================================================
//  Arquivos: novo, abrir, salvar, PDF, imprimir
// ======================================================================
function markDirty(on = true) {
    if (S.dirty === on) return;
    S.dirty = on;
    updateTitle();
}
function updateTitle() {
    $("#docname .name").textContent = S.name.replace(/\.(docx|txt|md|html?)$/i, "");
    $("#docname .state").textContent = S.dirty ? T("Não salvo") : (S.path ? T("Salvo") : "");
    Office.B.setTitle(S.name, S.dirty);
}

function serialize() {
    const c = doc.cloneNode(true);
    $$(".pg-push", c).forEach(unpush);
    $$(".sel", c).forEach(n => { n.classList.remove("sel"); if (!n.getAttribute("class")) n.removeAttribute("class"); });
    $$("[data-head]", c).forEach(n => n.removeAttribute("data-head"));
    return c.innerHTML;
}

function loadHTML(html, settings) {
    S.settings = Object.assign(structuredClone(DEFAULT_SETTINGS), settings || {});
    S.settings.margins = Object.assign({}, DEFAULT_SETTINGS.margins, (settings || {}).margins || {});
    doc.innerHTML = html || "<p><br></p>";
    $$("table", doc).forEach(t => t.classList.contains("textbox") || t.classList.contains("nogrid") || t.classList.add("grid"));
    normalizeDoc();
    selectImage(null);
    applyPage();
    history.reset();
    $("#scroller").scrollTop = 0;
    const r = document.createRange();
    r.selectNodeContents(doc.firstElementChild || doc);
    r.collapse(true);
    getSelection().removeAllRanges();
    getSelection().addRange(r);
    doc.focus({ preventScroll: true });
    updateToolbar();
    renderNav();
}

let docCount = 1;
function newDocument(id) {
    const t = TEMPLATES.find(x => x.id === id) || TEMPLATES[0];
    loadHTML(fillTemplate(t.html, S.user), t.settings);
    S.path = "";
    S.name = id === "blank" ? `Documento${docCount}` : T(t.name);
    S.docxOnly = true;
    markDirty(id !== "blank");
    updateTitle();
}

async function openPath(path) {
    const r = await Office.json("load", path);
    if (r.error) {
        Office.alert(T("Não foi possível abrir"), r.error === "doc"
            ? T("Arquivos .doc antigos não são suportados. Abra no Word ou no LibreOffice e salve como .docx.")
            : r.error);
        return false;
    }
    loadHTML(r.html, r.settings);
    S.path = r.path;
    S.name = r.name;
    S.docxOnly = r.editable;
    markDirty(false);
    updateTitle();
    Office.B.autosaveDrop(S.key);
    return true;
}

async function openDialog() {
    const p = await Office.call("openDialogDoc");
    if (!p) return;
    // Documento atual vazio e não modificado: abre aqui; senão, em outra janela
    if (!S.dirty && !S.path) { if (await openPath(p)) closeBackstage(); }
    else Office.B.newWindow(p);
}

async function save() {
    if (!S.path) return saveAs();
    if (!S.docxOnly && !S.path.toLowerCase().endsWith(".docx")) {
        const [v] = await Office.dialog({
            title: T("Salvar formatação?"),
            text: T("Este arquivo não é do Word. Para manter negrito, cores, tabelas e imagens, salve como .docx."),
            actions: [{ label: T("Cancelar"), value: null }, { label: T("Manter formato"), value: "keep" },
                { label: T("Salvar como .docx"), value: "docx", primary: true }],
        });
        if (!v) return false;
        if (v === "docx") return saveAs(S.path.replace(/\.[^.\/]+$/, "") + ".docx");
    }
    return writeTo(S.path);
}
async function saveAs(suggest) {
    const base = suggest || (S.path ? S.path.replace(/\.[^.\/]+$/, "") + ".docx" : S.name.replace(/\.(docx|txt|md|html?)$/i, "") + ".docx");
    const p = await Office.call("saveAsDialog", base);
    if (!p) return false;
    if (p.toLowerCase().endsWith(".pdf")) return exportPdf(p);
    return writeTo(p);
}
async function writeTo(path) {
    $("#docname .state").textContent = T("Salvando…");
    history.flush();
    const r = await Office.json("saveTo", path, serialize(), JSON.stringify(S.settings));
    if (r.error) {
        updateTitle();
        Office.alert(T("Não foi possível salvar"), r.error);
        return false;
    }
    const isDocx = path.toLowerCase().endsWith(".docx");
    if (isDocx || path === S.path) {
        S.path = r.path;
        S.name = r.name;
        if (isDocx) S.docxOnly = true;
        markDirty(false);
        updateTitle();
        Office.B.autosaveDrop(S.key);
    }
    Office.toast(T("Salvo") + " · " + r.name);
    return true;
}
async function exportPdf(path) {
    if (!path) {
        const base = (S.path ? S.path.replace(/\.[^.\/]+$/, "") : S.name.replace(/\.(docx|txt|md|html?)$/i, "")) + ".pdf";
        path = await Office.call("pdfDialog", base);
        if (!path) return false;
    }
    closeBackstage();
    Office.toast(T("Gerando PDF…"), 6000);
    const [p, ok] = await withPrintLayout(() => new Promise(res => {
        const done = (p, ok) => { Office.B.pdfDone.disconnect(done); res([p, ok]); };
        Office.B.pdfDone.connect(done);
        Office.B.printPdf(path, S.settings.size, S.settings.orientation);
    }));
    if (ok) {
        Office.toast(T("PDF salvo") + " · " + p.split("/").pop(), 3000);
        Office.B.openFile(p);
    } else Office.alert(T("Não foi possível gerar o PDF"), p);
    return ok;
}
async function printDoc() {
    closeBackstage();
    await withPrintLayout(() => Office.call("printDocument", S.settings.size, S.settings.orientation));
}

function autosave() {
    if (!S.dirty) return;
    history.flush();
    Office.B.autosave(S.key, JSON.stringify({ name: S.name, path: S.path, html: serialize(), settings: S.settings }));
}

async function onCloseRequested() {
    const [v] = await Office.dialog({
        title: T("Salvar as alterações?"),
        text: `${T("Deseja salvar as alterações em")} “${S.name}”?`,
        actions: [{ label: T("Cancelar"), value: null }, { label: T("Não Salvar"), value: "discard", danger: true },
            { label: T("Salvar"), value: "save", primary: true }],
    });
    if (v === "discard") { Office.B.autosaveDrop(S.key); Office.B.closeWindow(); }
    if (v === "save" && await save()) Office.B.closeWindow();
}
function closeDoc() {
    if (S.dirty) onCloseRequested(); else Office.B.closeWindow();
}

// Renomear pelo nome na barra de título
(function bindRename() {
    const el = $("#docname .name");
    el.addEventListener("click", () => {
        el.contentEditable = "plaintext-only";
        el.focus();
        const r = document.createRange(); r.selectNodeContents(el); getSelection().removeAllRanges(); getSelection().addRange(r);
    });
    const finish = async ok => {
        el.contentEditable = "false";
        const v = el.textContent.trim().replace(/[\/\\]/g, "-");
        if (!ok || !v) { updateTitle(); return; }
        const ext = (S.name.match(/\.[^.]+$/) || [".docx"])[0];
        if (S.path) {
            // renomear um arquivo já salvo = salvar com o nome novo
            const np = S.path.replace(/[^/]+$/, v + ext);
            if (np !== S.path) { const old = S.path; if (await writeTo(np)) Office.toast(T("Salvo com o novo nome; o arquivo antigo continua lá")); else S.path = old; }
        } else { S.name = v + ext; updateTitle(); }
        doc.focus();
    };
    el.addEventListener("keydown", e => {
        if (e.key === "Enter") { e.preventDefault(); finish(true); }
        if (e.key === "Escape") { e.preventDefault(); finish(false); }
    });
    el.addEventListener("blur", () => el.isContentEditable && finish(true));
})();

// ======================================================================
//  Tela Arquivo (backstage)
// ======================================================================
async function openBackstage(page) {
    saveRange();
    $("#backstage").classList.add("on");
    $$("#backstage [data-bs]").forEach(b => b.classList.toggle("on", b.dataset.bs === page));
    const main = $("#bsMain");
    const recent = JSON.parse(await Office.call("recent"));
    const hour = new Date().getHours();
    const hello = T(hour < 12 ? "Bom dia" : hour < 18 ? "Boa tarde" : "Boa noite") + (S.user ? ", " + S.user : "");
    const tplCard = t => `<div class="tpl" data-tpl="${t.id}"><div class="thumb"><div class="mini">${fillTemplate(t.html, S.user).replace(/contenteditable="false"/g, "")}</div></div>${T(t.name)}</div>`;
    const recentList = (items, limit) => items.length ? `<div class="list">${items.slice(0, limit).map(r => `
        <div class="li" data-path="${Office.esc(r.path)}"><i class="fill">description</i><div><div class="t">${Office.esc(r.name)}</div><div class="d">${Office.esc(r.dir)}</div></div>
        <span class="when">${Office.when(r.time)}</span><button class="x" title="${T("Remover da lista")}"><i style="font-size:18px">close</i></button></div>`).join("")}</div>`
        : `<div class="empty">${T("Os documentos que você abrir aparecem aqui.")}</div>`;

    if (page === "home") {
        main.innerHTML = `<h1>${Office.esc(hello)}</h1><h3>${T("Novo")}</h3><div class="templates">${TEMPLATES.slice(0, 5).map(tplCard).join("")}</div>
            <h3>${T("Recentes")}</h3>${recentList(recent, 12)}`;
    } else if (page === "new") {
        main.innerHTML = `<h1>${T("Novo")}</h1><div class="templates">${TEMPLATES.map(tplCard).join("")}</div>`;
    } else if (page === "open") {
        const rec = JSON.parse(await Office.call("recovered"));
        main.innerHTML = `<h1>${T("Abrir")}</h1><div class="bigbtns">
            <button class="bigbtn" data-bsact="browse"><i>folder_open</i><b>${T("Procurar")}</b><span>${T("Escolher um arquivo no computador")}</span></button></div>
            ${rec.length ? `<h3>${T("Documentos recuperados")}</h3><div class="list">${rec.map(r => `<div class="li" data-rec="${r.key}"><i class="fill" style="color:var(--yellow)">history</i><div><div class="t">${Office.esc(r.name)}</div><div class="d">${T("Não foi salvo antes de fechar")}</div></div><span class="when">${Office.when(r.time)}</span></div>`).join("")}</div>` : ""}
            <h3>${T("Recentes")}</h3>${recentList(recent, 30)}`;
    } else if (page === "info") {
        const text = doc.innerText || "";
        const words = (text.match(/[\p{L}\p{N}][\p{L}\p{N}'’\-]*/gu) || []).length;
        main.innerHTML = `<h1>${T("Informações")}</h1>
            <div class="list" style="max-width:560px">
              <div class="li" style="cursor:default"><i>badge</i><div><div class="t">${Office.esc(S.name)}</div><div class="d">${Office.esc(S.path || T("Ainda não foi salvo"))}</div></div></div>
              <div class="li" style="cursor:default"><i>description</i><div><div class="t">${S.pages} ${T(S.pages === 1 ? "página" : "páginas")} · ${words} ${T("palavras")}</div><div class="d">${S.settings.size} · ${T(S.settings.orientation === "landscape" ? "Paisagem" : "Retrato")}</div></div></div>
            </div>
            <div class="bigbtns" style="margin-top:18px">${S.path ? `<button class="bigbtn" data-bsact="folder"><i>folder</i><b>${T("Abrir local do arquivo")}</b><span>${T("Mostra a pasta onde ele está")}</span></button>` : ""}
            <button class="bigbtn" data-bsact="pdf"><i>picture_as_pdf</i><b>${T("Exportar PDF")}</b><span>${T("Para enviar ou imprimir em outro lugar")}</span></button></div>`;
    }
    Office.translate(main);
    $$(".tpl", main).forEach(el => el.addEventListener("click", () => {
        if (!S.dirty && !S.path) { newDocument(el.dataset.tpl); closeBackstage(); }
        else { Office.B.newWindow("template:" + el.dataset.tpl); Office.toast(T("Abrindo numa nova janela…")); }
    }));
    $$(".li[data-path]", main).forEach(el => {
        el.addEventListener("click", async e => {
            if (e.target.closest(".x")) { Office.B.recentRemove(el.dataset.path); el.remove(); return; }
            if (!S.dirty && !S.path) { if (await openPath(el.dataset.path)) closeBackstage(); }
            else Office.B.newWindow(el.dataset.path);
        });
    });
    $$(".li[data-rec]", main).forEach(el => el.addEventListener("click", async () => {
        const data = JSON.parse(await Office.call("recoveredLoad", el.dataset.rec));
        loadHTML(data.html, data.settings);
        S.path = data.path || "";
        S.name = data.name;
        Office.B.autosaveDrop(el.dataset.rec);
        markDirty(true);
        updateTitle();
        closeBackstage();
        Office.toast(T("Documento recuperado. Salve para não perder."));
    }));
    const act = $$("[data-bsact]", main);
    act.forEach(b => b.addEventListener("click", () => {
        if (b.dataset.bsact === "browse") openDialog();
        if (b.dataset.bsact === "folder") Office.B.showInFolder(S.path);
        if (b.dataset.bsact === "pdf") exportPdf();
    }));
}
function closeBackstage() {
    if (!$("#backstage").classList.contains("on")) return;
    $("#backstage").classList.remove("on");
    restoreRange();
    setTimeout(() => { drawRuler(); paginate(); }, 20);
}

// ======================================================================
//  Diálogos de layout
// ======================================================================
async function marginsDialog() {
    const m = S.settings.margins;
    const [v, box] = await Office.dialog({
        title: T("Margens Personalizadas"),
        body: `<div class="grid2">${["top", "bottom", "left", "right"].map(k =>
            `<label>${T({ top: "Superior", bottom: "Inferior", left: "Esquerda", right: "Direita" }[k])}</label><input type="number" class="field" step="0.1" min="0" id="mg_${k}" value="${m[k]}"> `).join("")}</div><p>${T("Em centímetros.")}</p>`,
        actions: [{ label: T("Cancelar"), value: null }, { label: "OK", value: true, primary: true }],
    });
    if (!v) return;
    for (const k of ["top", "bottom", "left", "right"]) {
        const n = parseFloat($("#mg_" + k, box).value);
        if (!isNaN(n) && n >= 0) m[k] = n;
    }
    markDirty();
    applyPage();
}
async function wordCountDialog() {
    const text = doc.innerText || "";
    const words = (text.match(/[\p{L}\p{N}][\p{L}\p{N}'’\-]*/gu) || []).length;
    const chars = text.replace(/\n/g, "").length;
    const nospace = text.replace(/\s/g, "").length;
    const paras = $$(BLOCKS, doc).filter(b => b.textContent.trim()).length;
    const sentences = (text.match(/[^.!?…]+[.!?…]+/g) || []).length || (words ? 1 : 0);
    const mins = Math.max(1, Math.round(words / 200));
    const fmt = n => n.toLocaleString(Office.pt ? "pt-BR" : "en-US");
    const row = (a, b) => `<label>${T(a)}</label><b style="text-align:right">${b}</b>`;
    await Office.dialog({
        title: T("Contar Palavras"),
        body: `<div class="grid2">${row("Páginas", fmt(S.pages))}${row("Palavras", fmt(words))}${row("Caracteres (sem espaços)", fmt(nospace))}
            ${row("Caracteres (com espaços)", fmt(chars))}${row("Parágrafos", fmt(paras))}${row("Frases", fmt(sentences))}
            ${row("Palavras por frase", sentences ? (words / sentences).toFixed(1).replace(".", Office.pt ? "," : ".") : "0")}
            ${row("Tempo de leitura", "~" + mins + " min")}</div>`,
    });
}
async function defaultFontDialog() {
    const fonts = fontChoices();
    const [v, box] = await Office.dialog({
        title: T("Fonte Padrão do Documento"),
        body: `<div class="grid2"><label>${T("Fonte")}</label><select class="field" id="dfFont">${fonts.map(f => `<option${f === S.settings.font ? " selected" : ""}>${Office.esc(f)}</option>`).join("")}</select>
            <label>${T("Tamanho")}</label><select class="field" id="dfSize">${FONT_SIZES.map(s => `<option${s === +S.settings.fontSize ? " selected" : ""}>${s}</option>`).join("")}</select></div>
            <p>${T("Vale para todo o texto que não tem uma fonte própria.")}</p>`,
        actions: [{ label: T("Cancelar"), value: null }, { label: "OK", value: true, primary: true }],
    });
    if (!v) return;
    S.settings.font = $("#dfFont", box).value;
    S.settings.fontSize = parseFloat($("#dfSize", box).value);
    markDirty();
    applyPage();
}
async function answerLinesDialog() {
    const [v, box] = await Office.dialog({
        title: T("Linhas para Resposta"),
        body: `<div class="grid2"><label>${T("Quantas linhas")}</label><input type="number" class="field" id="alN" min="1" max="60" value="5"></div>`,
        actions: [{ label: T("Cancelar"), value: null }, { label: T("Inserir"), value: true, primary: true }],
    });
    if (!v) return;
    const n = Math.max(1, Math.min(60, parseInt($("#alN", box).value) || 5));
    insertBlockAfterCaret('<p class="line"><br></p>'.repeat(n), false);
}
async function zoomDialog() {
    const [v, box] = await Office.dialog({
        title: "Zoom",
        body: `<div class="grid2"><label>${T("Porcentagem")}</label><input type="number" class="field" id="zmV" min="30" max="300" value="${Math.round(S.zoom * 100)}"></div>
               <div class="row" style="gap:6px;flex-wrap:wrap">${[50, 75, 100, 125, 150, 200].map(p => `<button class="btn" data-z="${p}">${p}%</button>`).join("")}</div>`,
        actions: [{ label: T("Cancelar"), value: null }, { label: "OK", value: true, primary: true }],
        onOpen: b => $$("[data-z]", b).forEach(x => x.addEventListener("click", () => { $("#zmV", b).value = x.dataset.z; })),
    });
    if (v) applyZoom((parseFloat($("#zmV", box).value) || 100) / 100);
}

// ======================================================================
//  Menus da faixa
// ======================================================================
function fontChoices() {
    const fav = ["Calibri", "Cambria", "Arial", "Times New Roman", "Courier New", "Inter", "Noto Sans", "Noto Serif"];
    const aliasTargets = new Set(["Carlito", "Caladea", "Liberation Sans", "Liberation Serif", "Liberation Mono"]);
    const rest = (S.fonts || []).filter(f => !fav.includes(f) && !aliasTargets.has(f));
    return [...fav, ...rest];
}
function fontMenu(anchor) {
    const items = [{ head: T("Fontes do tema") }];
    const fonts = fontChoices();
    fonts.forEach((f, i) => {
        if (i === 5) items.push({ head: T("Todas as fontes") });
        items.push({ label: Office.esc(f), style: `font-family:'${f}';font-size:15px`, action: () => applyFont(f) });
    });
    const m = Office.menu(anchor, items, { noIcons: true });
    m.classList.add("fontlist");
    const cur = $(".mi", m) && [...m.querySelectorAll(".mi")].find(b => b.textContent === $("#fontName").value);
    if (cur) { cur.classList.add("on"); cur.scrollIntoView({ block: "center" }); }
}
function sizeMenu(anchor) {
    Office.menu(anchor, FONT_SIZES.map(s => ({ label: String(s), on: s === currentSize(), action: () => applyFontSize(s) })), { noIcons: true });
}
const SYMBOLS = "© ® ™ € £ ¥ ¢ § ¶ ° ± × ÷ ≠ ≈ ≤ ≥ ∞ √ ∑ π µ Ω α β γ δ θ λ σ φ ½ ¼ ¾ ¹ ² ³ → ← ↑ ↓ ↔ ⇒ ✓ ✗ ★ ☆ • ◦ … – — « » “ ” ‘ ’ ¿ ¡ ‰ ∆ ∂ ∫ ∈ ∉ ∩ ∪ ⊂ ⊃ ∀ ∃ ¬ ∧ ∨ ♪ ♥ ☺ ☐ ☑ ☒".split(" ");
const EMOJIS = "😀 😃 😄 😁 😊 🙂 😉 😍 🤩 😎 🤓 🧐 🤔 😅 😂 🥳 😴 😮 😢 😡 👍 👎 👏 🙌 👋 ✋ ✌️ 🤞 💪 🙏 ✍️ 📚 📖 📝 ✏️ 🖊️ 📌 📎 📅 ⏰ 💡 🔔 ⭐ 🌟 ✨ 🔥 ✅ ❌ ⚠️ ❗ ❓ 💬 🎯 🏆 🎉 🎓 🏫 🧠 🌍 ❤️ 💙 💚 💛 🧡 💜 🍎 ☀️ 🌈 ⚽ 🎵 🎨 🔬 🧮 💻 📊 📈 🗂️ 🔒".split(" ");
function gridMenu(anchor, chars, cls) {
    const wrap = document.createElement("div");
    wrap.className = cls;
    for (const c of chars) {
        const b = document.createElement("button");
        b.textContent = c;
        b.addEventListener("mousedown", e => e.preventDefault());
        b.addEventListener("click", () => { Office.closeMenu(); restoreRange(); exec("insertText", c); });
        wrap.appendChild(b);
    }
    Office.menu(anchor, [wrap]);
}
function tableGridMenu(anchor) {
    const wrap = document.createElement("div");
    wrap.className = "tgrid";
    wrap.innerHTML = `<div class="cap">${T("Inserir Tabela")}</div><div class="cells">${"<span></span>".repeat(80)}</div>`;
    const cells = $$("span", wrap);
    const cap = $(".cap", wrap);
    let rc = [0, 0];
    cells.forEach((c, i) => {
        c.addEventListener("mouseenter", () => {
            rc = [Math.floor(i / 10) + 1, i % 10 + 1];
            cells.forEach((x, j) => x.classList.toggle("on", Math.floor(j / 10) < rc[0] && j % 10 < rc[1]));
            cap.textContent = `${T("Tabela")} ${rc[1]}×${rc[0]}`;
        });
        c.addEventListener("mousedown", e => e.preventDefault());
        c.addEventListener("click", () => { Office.closeMenu(); insertBlockAfterCaret(tableHTML(rc[0], rc[1])); });
    });
    const more = document.createElement("button");
    more.className = "mi";
    more.innerHTML = `<i>table</i><span>${T("Inserir Tabela…")}</span>`;
    more.addEventListener("mousedown", e => e.preventDefault());
    more.addEventListener("click", async () => {
        Office.closeMenu();
        const [v, box] = await Office.dialog({
            title: T("Inserir Tabela"),
            body: `<div class="grid2"><label>${T("Colunas")}</label><input type="number" class="field" id="tbC" min="1" max="30" value="3">
                   <label>${T("Linhas")}</label><input type="number" class="field" id="tbR" min="1" max="200" value="3"></div>`,
            actions: [{ label: T("Cancelar"), value: null }, { label: "OK", value: true, primary: true }],
        });
        if (v) insertBlockAfterCaret(tableHTML(Math.max(1, +$("#tbR", box).value || 3), Math.max(1, Math.min(30, +$("#tbC", box).value || 3))));
    });
    const tb = document.createElement("button");
    tb.className = "mi";
    tb.innerHTML = `<i>text_fields</i><span>${T("Caixa de Texto")}</span>`;
    tb.addEventListener("mousedown", e => e.preventDefault());
    tb.addEventListener("click", () => { Office.closeMenu(); insertTextbox(); });
    Office.menu(anchor, [wrap, "-", more, tb]);
}
function insertTextbox() {
    insertBlockAfterCaret(`<table class="textbox"><tbody><tr><td><p class="nospace">${T("Digite aqui")}</p></td></tr></tbody></table>`);
}
function dateMenu(anchor) {
    const d = new Date();
    const loc = Office.pt ? "pt-BR" : "en-US";
    const opts = [
        d.toLocaleDateString(loc),
        d.toLocaleDateString(loc, { day: "numeric", month: "long", year: "numeric" }),
        d.toLocaleDateString(loc, { weekday: "long", day: "numeric", month: "long", year: "numeric" }),
        d.toLocaleDateString(loc, { month: "long", year: "numeric" }),
        d.toLocaleTimeString(loc, { hour: "2-digit", minute: "2-digit" }),
        d.toLocaleDateString(loc) + " " + d.toLocaleTimeString(loc, { hour: "2-digit", minute: "2-digit" }),
    ];
    Office.menu(anchor, opts.map(o => ({ label: o, action: () => { restoreRange(); exec("insertText", o); } })), { noIcons: true });
}

// ======================================================================
//  Ligação dos botões
// ======================================================================
function bindActions() {
    // Botões da faixa não roubam o foco do documento
    document.addEventListener("mousedown", e => {
        const b = e.target.closest("#ribbon button, #titlebar .qa button, #tabs button");
        if (b) e.preventDefault();
    }, true);

    for (const b of $$("[data-cmd]")) b.addEventListener("click", () => exec(b.dataset.cmd));

    const A = {
        save, saveAs: () => saveAs(), exportPdf: () => exportPdf(), print: printDoc, closeDoc,
        undo: () => history.go(-1), redo: () => history.go(1),
        ribbon: () => $("#ribbon").classList.toggle("hidden"),
        closeBackstage,
        paste: () => { restoreRange(); if (!document.execCommand("paste")) Office.toast(T("Use Ctrl+V para colar")); },
        pasteMenu: b => Office.menu(b, [
            { icon: "content_paste", label: T("Manter Formatação"), action: () => { restoreRange(); document.execCommand("paste"); } },
            { icon: "content_paste_go", label: T("Manter Somente Texto"), key: "Ctrl+Shift+V", action: () => { restoreRange(); S.pastePlain = true; document.execCommand("paste"); } },
        ]),
        cut: () => { restoreRange(); change(() => document.execCommand("cut")); },
        copy: () => { restoreRange(); document.execCommand("copy"); },
        painter: (b, e) => { if (painter.fmt) stopPainter(); else { restoreRange(); capturePainter(e && e.detail > 1); } },
        fontMenu: b => fontMenu($("#fontName")),
        sizeMenu: b => sizeMenu($("#fontSize")),
        grow: () => stepSize(1), shrink: () => stepSize(-1),
        caseMenu: b => Office.menu(b, [
            { label: T("Primeira letra da frase em maiúscula."), action: () => changeCase("sentence") },
            { label: T("minúsculas"), action: () => changeCase("lower") },
            { label: T("MAIÚSCULAS"), action: () => changeCase("upper") },
            { label: T("Colocar Cada Palavra em Maiúscula"), action: () => changeCase("title") },
            { label: T("aLTERNAR mAIÚSC./mINÚSC."), action: () => changeCase("toggle") },
        ], { noIcons: true }),
        clearFormat: clearFormatting,
        highlight: () => exec("hiliteColor", $("#hlBar").style.background),
        highlightMenu: b => Office.colorMenu(b, c => {
            restoreRange();
            if (c) $("#hlBar").style.background = c;
            exec("hiliteColor", c || "transparent");
        }, { auto: { label: T("Sem Cor"), icon: "format_color_reset" },
            palette: ["#ffff00", "#00ff00", "#00ffff", "#ff00ff", "#0000ff", "#ff0000", "#000080", "#008080", "#008000", "#800080",
                      "#800000", "#808000", "#808080", "#c0c0c0", "#000000", "#fff2cc", "#d9ead3", "#cfe2f3", "#f4cccc", "#ead1dc"] }),
        color: () => exec("foreColor", $("#colorBar").style.background),
        colorMenu: b => Office.colorMenu(b, c => {
            restoreRange();
            if (c) $("#colorBar").style.background = c;
            exec("foreColor", c || "#000000");
        }, { auto: { label: T("Automático"), icon: "format_color_text" } }),
        bullets: () => exec("insertUnorderedList"),
        numbering: () => exec("insertOrderedList"),
        listMenu: b => {
            const set = (tag, type) => {
                restoreRange();
                let blk = blockOf(getSelection().anchorNode);
                let list = blk && blk.closest("ul, ol");
                if (!list || list.nodeName.toLowerCase() !== tag) { exec(tag === "ul" ? "insertUnorderedList" : "insertOrderedList"); blk = blockOf(getSelection().anchorNode); list = blk && blk.closest("ul, ol"); }
                if (list) change(() => { list.style.listStyleType = type; });
            };
            Office.menu(b, [
                { head: T("Marcadores") },
                { label: "●  " + T("Círculo cheio"), action: () => set("ul", "disc") },
                { label: "○  " + T("Círculo vazio"), action: () => set("ul", "circle") },
                { label: "■  " + T("Quadrado"), action: () => set("ul", "square") },
                { label: "–  " + T("Traço"), action: () => set("ul", "'–  '") },
                { label: "✓  " + T("Visto"), action: () => set("ul", "'✓  '") },
                { head: T("Numeração") },
                { label: "1.  2.  3.", action: () => set("ol", "decimal") },
                { label: "a.  b.  c.", action: () => set("ol", "lower-alpha") },
                { label: "A.  B.  C.", action: () => set("ol", "upper-alpha") },
                { label: "i.  ii.  iii.", action: () => set("ol", "lower-roman") },
                { label: "I.  II.  III.", action: () => set("ol", "upper-roman") },
            ], { noIcons: true });
        },
        outdent: () => indent(-1), indent: () => indent(1),
        marks: toggleMarks,
        spacingMenu: b => Office.menu(b, [
            ...["1.0", "1.15", "1.5", "2.0", "2.5", "3.0"].map(v => ({ label: v.replace(".", Office.pt ? "," : "."), action: () => setLineHeight(String(parseFloat(v))) })),
            "-",
            { icon: "vertical_align_top", label: T("Adicionar Espaço Antes do Parágrafo"), action: () => blockStyle("margin-top", "12pt") },
            { icon: "vertical_align_bottom", label: T("Remover Espaço Depois do Parágrafo"), action: () => blockStyle("margin-bottom", "0pt") },
            { icon: "restart_alt", label: T("Espaçamento Padrão"), action: () => { blockStyle("margin-top", null); blockStyle("margin-bottom", null); blockStyle("line-height", null); } },
        ]),
        shading: () => blockStyle("background-color", $("#shadeBar").style.background),
        shadingMenu: b => Office.colorMenu(b, c => { if (c) $("#shadeBar").style.background = c; blockStyle("background-color", c); },
            { auto: { label: T("Sem Cor"), icon: "format_color_reset" } }),
        bordersMenu: b => Office.menu(b, [
            { icon: "border_bottom", label: T("Borda Inferior"), action: () => { blockStyle("border", null); blockStyle("border-bottom", "1px solid #000"); } },
            { icon: "border_top", label: T("Borda Superior"), action: () => { blockStyle("border", null); blockStyle("border-top", "1px solid #000"); } },
            { icon: "border_outer", label: T("Bordas Externas"), action: () => { blockStyle("border-top", null); blockStyle("border-bottom", null); blockStyle("border", "1px solid #000"); blockStyle("padding", "4pt 6pt"); } },
            { icon: "border_clear", label: T("Sem Borda"), action: () => { for (const p of ["border", "border-top", "border-bottom", "padding"]) blockStyle(p, null); } },
            "-",
            { icon: "horizontal_rule", label: T("Linha Horizontal"), action: () => insertBlockAfterCaret("<hr>") },
        ]),
        find: () => openNav(false), replace: () => openNav(true),
        selectAll: () => { doc.focus(); document.execCommand("selectAll"); },
        findPrev: () => stepFind(-1), findNext: () => stepFind(1), replaceOne, replaceAll,
        closeNav,

        coverMenu: b => Office.menu(b, COVERS.map(c => ({ icon: "auto_stories", label: T(c.name), action: () => change(() => {
            doc.insertAdjacentHTML("afterbegin", fillTemplate(c.html, S.user));
            $("#scroller").scrollTop = 0;
        }) }))),
        blankPage: () => insertBlockAfterCaret('<div class="page-break" contenteditable="false"></div><p><br></p><div class="page-break" contenteditable="false"></div>'),
        pageBreak,
        tableMenu: b => tableGridMenu(b),
        image: async () => { saveRange(); const d = await Office.call("pickImage"); if (d) await insertImageData(d); },
        emojiMenu: b => gridMenu(b, EMOJIS, "emojis"),
        link: linkDialog,
        bookmarkToc: insertTOC,
        headerFooter: b => headerFooterDialog(b.dataset.which),
        pageNumMenu: b => Office.menu(b, [
            { label: T("Nenhum"), on: S.settings.pageNumbers === "none", action: () => setPN("none") },
            { label: T("Rodapé, à direita"), on: S.settings.pageNumbers === "footer-right", action: () => setPN("footer-right") },
            { label: T("Rodapé, no centro"), on: S.settings.pageNumbers === "footer-center", action: () => setPN("footer-center") },
            { label: T("Cabeçalho, à direita"), on: S.settings.pageNumbers === "header-right", action: () => setPN("header-right") },
        ], { noIcons: true }),
        textbox: insertTextbox,
        dateTime: b => dateMenu(b),
        hr: () => insertBlockAfterCaret("<hr>"),
        answerLines: answerLinesDialog,
        symbolMenu: b => gridMenu(b, SYMBOLS, "symbols"),

        marginsMenu: b => {
            const set = (t, bt, l, r) => { Object.assign(S.settings.margins, { top: t, bottom: bt, left: l, right: r }); markDirty(); applyPage(); };
            const m = S.settings.margins;
            const is = (t, bt, l, r) => m.top === t && m.bottom === bt && m.left === l && m.right === r;
            Office.menu(b, [
                { icon: "margin", label: T("ABNT") + "  ·  3 / 2 / 3 / 2 cm", on: is(3, 2, 3, 2), action: () => set(3, 2, 3, 2) },
                { icon: "margin", label: T("Normal") + "  ·  2,5 / 2,5 / 3 / 2 cm", on: is(2.5, 2.5, 3, 2), action: () => set(2.5, 2.5, 3, 2) },
                { icon: "margin", label: T("Estreita") + "  ·  1,27 cm", on: is(1.27, 1.27, 1.27, 1.27), action: () => set(1.27, 1.27, 1.27, 1.27) },
                { icon: "margin", label: T("Moderada") + "  ·  2,54 / 1,91 cm", on: is(2.54, 2.54, 1.91, 1.91), action: () => set(2.54, 2.54, 1.91, 1.91) },
                { icon: "margin", label: T("Larga") + "  ·  2,54 / 5,08 cm", on: is(2.54, 2.54, 5.08, 5.08), action: () => set(2.54, 2.54, 5.08, 5.08) },
                { icon: "margin", label: T("Prova (compacta)") + "  ·  1,5 / 2 cm", on: is(1.5, 1.5, 2, 2), action: () => set(1.5, 1.5, 2, 2) },
                "-",
                { icon: "tune", label: T("Margens Personalizadas…"), action: marginsDialog },
            ]);
        },
        orientMenu: b => Office.menu(b, [
            { icon: "crop_portrait", label: T("Retrato"), on: S.settings.orientation === "portrait", action: () => { S.settings.orientation = "portrait"; markDirty(); applyPage(); } },
            { icon: "crop_landscape", label: T("Paisagem"), on: S.settings.orientation === "landscape", action: () => { S.settings.orientation = "landscape"; markDirty(); applyPage(); } },
        ]),
        sizeMenuPage: b => Office.menu(b, [
            { icon: "description", label: "A4  ·  21 × 29,7 cm", on: S.settings.size === "A4", action: () => { S.settings.size = "A4"; markDirty(); applyPage(); } },
            { icon: "description", label: T("Carta") + "  ·  21,59 × 27,94 cm", on: S.settings.size === "Letter", action: () => { S.settings.size = "Letter"; markDirty(); applyPage(); } },
            { icon: "description", label: T("Ofício") + "  ·  21,59 × 35,56 cm", on: S.settings.size === "Legal", action: () => { S.settings.size = "Legal"; markDirty(); applyPage(); } },
        ]),
        wrapMenu: b => {
            const img = selImg;
            if (!img) { Office.toast(T("Selecione uma imagem primeiro")); return; }
            const set = cls => change(() => { img.classList.remove("float-left", "float-right"); if (cls) img.classList.add(cls); if (!img.getAttribute("class") || img.className === "sel") { } });
            Office.menu(b, [
                { icon: "format_image_left", label: T("Alinhado com o Texto"), action: () => set(null) },
                { icon: "format_image_left", label: T("Quadrado à Esquerda"), action: () => set("float-left") },
                { icon: "format_image_right", label: T("Quadrado à Direita"), action: () => set("float-right") },
            ]);
        },
        defaultFont: defaultFontDialog,

        spell: toggleSpell,
        wordCount: wordCountDialog,

        viewRead: () => setView("read"), viewPrint: () => setView("print"), viewWeb: () => setView("web"),
        focusMode: () => { document.body.classList.add("focus"); ensureExitButton(); setTimeout(() => { paginate(); drawRuler(); }, 10); },
        zoomDialog, zoom100: () => applyZoom(1), zoomPage: zoomFitPage, zoomWidth: zoomFitWidth,
        zoomIn: () => applyZoom(S.zoom + 0.1), zoomOut: () => applyZoom(S.zoom - 0.1),
        newWindow: () => Office.B.newWindow(""),
        goto: async () => {
            const [v, box] = await Office.dialog({ title: T("Ir para a página"), body: `<div class="grid2"><label>${T("Página")}</label><input type="number" class="field" id="gtP" min="1" max="${S.pages}" value="1"></div>`,
                actions: [{ label: T("Cancelar"), value: null }, { label: T("Ir"), value: true, primary: true }] });
            if (!v) return;
            const { H } = pageDims();
            const p = Math.max(1, Math.min(S.pages, +$("#gtP", box).value || 1));
            $("#scroller").scrollTop = (p - 1) * (H + GAP) * S.zoom;
        },

        selTable: () => { const td = curCell(); if (td) { const r = document.createRange(); r.selectNode(td.closest("table")); getSelection().removeAllRanges(); getSelection().addRange(r); } },
        tblGrid: b => { document.body.classList.toggle("showgrid"); b.classList.toggle("on"); },
        tblDelMenu: b => Office.menu(b, [
            { icon: "delete_sweep", label: T("Excluir Linha"), action: () => tableOp("delRow") },
            { icon: "view_column", label: T("Excluir Coluna"), action: () => tableOp("delCol") },
            { icon: "delete", label: T("Excluir Tabela"), action: () => tableOp("delTable") },
        ]),
        rowAbove: () => tableOp("rowAbove"), rowBelow: () => tableOp("rowBelow"),
        colLeft: () => tableOp("colLeft"), colRight: () => tableOp("colRight"),
        mergeRight: () => tableOp("mergeRight"), splitCell: () => tableOp("split"),
        cellShade: b => Office.colorMenu(b, c => shadeCells(c), { auto: { label: T("Sem Cor"), icon: "format_color_reset" } }),
        tblStyleMenu: b => Office.menu(b, [
            { icon: "grid_on", label: T("Grade Simples"), action: () => tableStyle("grid") },
            { icon: "table_rows", label: T("Cabeçalho Destacado"), action: () => tableStyle("header") },
            { icon: "table_view", label: T("Linhas Alternadas"), action: () => tableStyle("zebra") },
            { icon: "border_clear", label: T("Sem Bordas"), action: () => tableStyle("none") },
        ]),
        headerRow: () => tableOp("headerRow"),
        tblWidth: () => tableOp("fit"),

        imgAlign: b => {
            if (!selImg) return;
            const p = selImg.closest(BLOCKS) || selImg.parentElement;
            change(() => { selImg.classList.remove("float-left", "float-right"); if (p && p !== doc) p.style.textAlign = b.dataset.align; });
            placeImgBox();
        },
        imgBorder: () => selImg && change(() => { selImg.style.border = selImg.style.border ? "" : "1px solid #000"; }),
        imgRound: () => selImg && change(() => { selImg.style.borderRadius = selImg.style.borderRadius ? "" : "12px"; }),
        imgShadow: () => selImg && change(() => { selImg.style.boxShadow = selImg.style.boxShadow ? "" : "0 4px 14px rgba(0,0,0,.35)"; }),
        imgReset: () => {
            if (!selImg) return;
            const { W, m } = pageDims();
            setImgWidth(Math.min(selImg.naturalWidth, W - m.left - m.right));
            change(() => { for (const p of ["border", "border-radius", "box-shadow"]) selImg.style.removeProperty(p); });
        },
        imgReplace: async () => { if (!selImg) return; const img = selImg; const d = await Office.call("pickImage"); if (d) change(() => { img.src = d; }); placeImgBox(); },
        imgDelete: () => { if (!selImg) return; const img = selImg; selectImage(null); change(() => img.remove()); },
    };
    function setPN(v) { S.settings.pageNumbers = v; markDirty(); renderSheets(); updatePrintStyle(); }

    for (const b of $$("[data-act]")) {
        b.addEventListener("click", e => {
            const fn = A[b.dataset.act];
            if (!fn) { console.warn("sem ação", b.dataset.act); return; }
            if (b.closest("#ribbon")) saveRange();
            fn(b, e);
        });
    }
    $$("#backstage [data-bs]").forEach(b => b.addEventListener("click", () => openBackstage(b.dataset.bs)));

    // Campos de fonte e tamanho
    const fn = $("#fontName"), fs = $("#fontSize");
    fn.addEventListener("keydown", e => {
        if (e.key === "Enter") { e.preventDefault(); applyFont(fn.value.trim() || S.settings.font); restoreRange(); }
        if (e.key === "Escape") { e.preventDefault(); restoreRange(); updateToolbar(); }
    });
    fn.addEventListener("focus", () => fn.select());
    fs.addEventListener("keydown", e => {
        if (e.key === "Enter") { e.preventDefault(); const v = parseFloat(fs.value.replace(",", ".")); if (v > 0) applyFontSize(v); restoreRange(); }
        if (e.key === "Escape") { e.preventDefault(); restoreRange(); updateToolbar(); }
    });
    fs.addEventListener("focus", () => fs.select());

    // Recuo e espaçamento (aba Layout)
    const num = (id, fnc) => $(id).addEventListener("change", () => { restoreRange(); fnc(parseFloat($(id).value.replace(",", ".")) || 0); });
    num("#indLeft", v => blockStyle("margin-left", v ? v + "cm" : null));
    num("#indFirst", v => blockStyle("text-indent", v ? v + "cm" : null));
    num("#spBefore", v => blockStyle("margin-top", v + "pt"));
    num("#spAfter", v => blockStyle("margin-bottom", v + "pt"));

    // Imagem: largura
    $("#imgW").addEventListener("change", () => setImgWidth(+$("#imgW").value));
    $("#imgRange").addEventListener("input", () => {
        const { W, m } = pageDims();
        if (selImg) { selImg.style.width = Math.round(+$("#imgRange").value / 100 * (W - m.left - m.right)) + "px"; placeImgBox(); syncImageFields(); }
    });
    $("#imgRange").addEventListener("change", () => { history.commit(); markDirty(); paginate(); });

    // Exibir
    $("#optRuler").addEventListener("change", e => { $("#ruler").hidden = !e.target.checked; drawRuler(); });
    $("#optNav").addEventListener("change", e => e.target.checked ? openNav(false) : closeNav());
    $("#optDarkPage").addEventListener("change", e => document.body.classList.toggle("darkpage", e.target.checked));
    $("#zoom").addEventListener("input", e => applyZoom(e.target.value / 100));
}

// ======================================================================
//  Inglês
// ======================================================================
const EN = {
    "Arquivo": "File", "Página Inicial": "Home", "Inserir": "Insert", "Layout": "Layout", "Revisão": "Review", "Exibir": "View",
    "Tabela": "Table", "Imagem": "Picture", "Colar": "Paste", "Área de Transferência": "Clipboard", "Fonte": "Font",
    "Parágrafo": "Paragraph", "Estilos": "Styles", "Edição": "Editing", "Localizar": "Find", "Substituir": "Replace",
    "Selecionar": "Select", "Folha de Rosto": "Cover Page", "Página em Branco": "Blank Page", "Quebra de Página": "Page Break",
    "Páginas": "Pages", "Tabelas": "Tables", "Imagens": "Pictures", "Emoji": "Emoji", "Ilustrações": "Illustrations",
    "Link": "Link", "Sumário": "Table of Contents", "Links": "Links", "Cabeçalho": "Header", "Rodapé": "Footer",
    "Número de Página": "Page Number", "Cabeçalho e Rodapé": "Header & Footer", "Caixa de Texto": "Text Box",
    "Data e Hora": "Date & Time", "Linha": "Line", "Linhas para Resposta": "Answer Lines", "Texto": "Text", "Símbolo": "Symbol",
    "Símbolos": "Symbols", "Margens": "Margins", "Orientação": "Orientation", "Tamanho": "Size", "Quebras": "Breaks",
    "Configurar Página": "Page Setup", "Recuo": "Indent", "Esquerda": "Left", "Primeira linha": "First line",
    "Espaçamento": "Spacing", "Antes": "Before", "Depois": "After", "Quebra de Texto": "Wrap Text", "Fonte Padrão": "Default Font",
    "Organizar": "Arrange", "Ortografia": "Spelling", "Contar Palavras": "Word Count", "Revisão de Texto": "Proofing",
    "Modo de Leitura": "Read Mode", "Layout de Impressão": "Print Layout", "Layout da Web": "Web Layout", "Foco": "Focus",
    "Modos de Exibição": "Views", "Régua": "Ruler", "Painel de Navegação": "Navigation Pane", "Página escura": "Dark page",
    "Mostrar": "Show", "Uma Página": "One Page", "Largura da Página": "Page Width", "Nova Janela": "New Window", "Janela": "Window",
    "Exibir Linhas de Grade": "View Gridlines", "Excluir": "Delete", "Inserir Acima": "Insert Above", "Inserir Abaixo": "Insert Below",
    "Inserir à Esquerda": "Insert Left", "Inserir à Direita": "Insert Right", "Linhas e Colunas": "Rows & Columns",
    "Mesclar com a Direita": "Merge Right", "Dividir Célula": "Split Cell", "Mesclar": "Merge", "Sombreamento": "Shading",
    "Estilos de Tabela": "Table Styles", "Linha de Cabeçalho": "Header Row", "Ajustar à Janela": "AutoFit Window", "Design": "Design",
    "Centro": "Center", "Direita": "Right", "Largura": "Width", "Borda": "Border", "Cantos Arredondados": "Rounded Corners",
    "Sombra": "Shadow", "Redefinir": "Reset", "Alterar Imagem": "Change Picture", "Estilos de Imagem": "Picture Styles",
    "Navegação": "Navigation", "Títulos": "Headings", "Resultados": "Results", "Substituir Tudo": "Replace All",
    "Maiúsc./minúsc.": "Match case", "Palavra inteira": "Whole word", "Início": "Home", "Novo": "New", "Abrir": "Open",
    "Informações": "Info", "Salvar": "Save", "Salvar como": "Save As", "Exportar PDF": "Export PDF", "Imprimir": "Print",
    "Fechar": "Close", "Recentes": "Recent", "Procurar": "Browse", "Normal": "Normal", "Sem Espaçamento": "No Spacing",
    "Título 1": "Heading 1", "Título 2": "Heading 2", "Título 3": "Heading 3", "Título": "Title", "Subtítulo": "Subtitle",
    "Citação": "Quote", "Bom dia": "Good morning", "Boa tarde": "Good afternoon", "Boa noite": "Good evening",
    "Documento em branco": "Blank document", "Prova": "Test", "Lista de atividades": "Worksheet", "Apostila": "Workbook",
    "Plano de aula": "Lesson plan", "Carta": "Letter", "Relatório": "Report", "Hoje": "Today", "Ontem": "Yesterday",
    "Cancelar": "Cancel", "Página": "Page", "de": "of", "palavras": "words", "palavra": "word", "Salvo": "Saved", "Não salvo": "Not saved",
    "Salvando…": "Saving…", "Não Salvar": "Don't Save", "Salvar as alterações?": "Save changes?",
    "Deseja salvar as alterações em": "Do you want to save the changes to", "Pesquisar no documento (Ctrl+F)": "Search document (Ctrl+F)",
    "Pesquisar no documento": "Search document", "Substituir por": "Replace with", "Nenhum resultado": "No results",
    "Nenhum": "None", "Rodapé, à direita": "Footer, right", "Rodapé, no centro": "Footer, center", "Cabeçalho, à direita": "Header, right",
    "Retrato": "Portrait", "Paisagem": "Landscape", "Ofício": "Legal", "Gerando PDF…": "Creating PDF…", "PDF salvo": "PDF saved",
    "Português (Brasil)": "Portuguese (Brazil)", "Mais cores…": "More colors…", "Sem Cor": "No Color", "Automático": "Automatic",
    "Inserir Tabela": "Insert Table", "Inserir Tabela…": "Insert Table…", "Colunas": "Columns", "Linhas": "Rows",
    "Os documentos que você abrir aparecem aqui.": "Documents you open will show up here.",
    "Documentos recuperados": "Recovered documents", "Não foi salvo antes de fechar": "Wasn't saved before closing",
    "Escolher um arquivo no computador": "Pick a file on this computer", "Ainda não foi salvo": "Not saved yet",
    "Abrir local do arquivo": "Open file location", "Mostra a pasta onde ele está": "Shows the folder it's in",
    "Para enviar ou imprimir em outro lugar": "To send or print elsewhere", "página": "page", "páginas": "pages",
    "Remover da lista": "Remove from list", "Abrindo numa nova janela…": "Opening in a new window…",
    "Documento recuperado. Salve para não perder.": "Document recovered. Save it so you don't lose it.",
    "Cabeçalho (clique duas vezes para editar)": "Header (double-click to edit)", "Rodapé (clique duas vezes para editar)": "Footer (double-click to edit)",
    "Recortar (Ctrl+X)": "Cut (Ctrl+X)", "Copiar (Ctrl+C)": "Copy (Ctrl+C)", "Colar (Ctrl+V)": "Paste (Ctrl+V)",
    "Negrito (Ctrl+B)": "Bold (Ctrl+B)", "Itálico (Ctrl+I)": "Italic (Ctrl+I)", "Sublinhado (Ctrl+U)": "Underline (Ctrl+U)",
    "Tachado": "Strikethrough", "Marcadores": "Bullets", "Numeração": "Numbering", "Diminuir Recuo": "Decrease Indent",
    "Aumentar Recuo": "Increase Indent", "Centralizar (Ctrl+E)": "Center (Ctrl+E)", "Justificar (Ctrl+J)": "Justify (Ctrl+J)",
    "Alinhar à Esquerda (Ctrl+L)": "Align Left (Ctrl+L)", "Alinhar à Direita (Ctrl+R)": "Align Right (Ctrl+R)",
    "Cor da Fonte": "Font Color", "Cor do Realce do Texto": "Text Highlight Color", "Bordas": "Borders",
    "Limpar Toda a Formatação": "Clear All Formatting", "Maiúsculas e Minúsculas": "Change Case",
    "Aumentar Fonte (Ctrl+])": "Increase Font Size (Ctrl+])", "Diminuir Fonte (Ctrl+[)": "Decrease Font Size (Ctrl+[)",
    "Salvar (Ctrl+S)": "Save (Ctrl+S)", "Desfazer (Ctrl+Z)": "Undo (Ctrl+Z)", "Refazer (Ctrl+Y)": "Redo (Ctrl+Y)",
    "Renomear o documento": "Rename document", "Verificação ortográfica ligada": "Spell check on",
    "Verificação ortográfica desligada": "Spell check off", "Não foi possível salvar": "Couldn't save",
    "Não foi possível abrir": "Couldn't open", "Contar Palavras": "Word Count", "Palavras": "Words",
    "Caracteres (sem espaços)": "Characters (no spaces)", "Caracteres (com espaços)": "Characters (with spaces)",
    "Parágrafos": "Paragraphs", "Frases": "Sentences", "Palavras por frase": "Words per sentence", "Tempo de leitura": "Reading time",
    "Margens Personalizadas": "Custom Margins", "Margens Personalizadas…": "Custom Margins…", "Superior": "Top", "Inferior": "Bottom",
    "Em centímetros.": "In centimeters.", "Estreita": "Narrow", "Moderada": "Moderate", "Larga": "Wide", "Prova (compacta)": "Test (compact)",
    "Carta": "Letter", "Quantas linhas": "How many lines", "Porcentagem": "Percent", "Ir para a página": "Go to page", "Ir": "Go",
    "Sair": "Exit", "Digite aqui": "Type here", "Fonte Padrão do Documento": "Document Default Font",
    "Vale para todo o texto que não tem uma fonte própria.": "Applies to all text without its own font.",
    "Inserir Link": "Insert Link", "Editar Link": "Edit Link", "Remover Link": "Remove Link", "Texto para exibição": "Text to display",
    "Endereço": "Address", "Número de página": "Page number", "Selecione uma imagem primeiro": "Select a picture first",
    "Alinhado com o Texto": "In Line with Text", "Quadrado à Esquerda": "Square Left", "Quadrado à Direita": "Square Right",
    "Excluir Linha": "Delete Row", "Excluir Coluna": "Delete Column", "Excluir Tabela": "Delete Table", "Grade Simples": "Simple Grid",
    "Cabeçalho Destacado": "Highlighted Header", "Linhas Alternadas": "Banded Rows", "Sem Bordas": "No Borders",
    "Manter Formatação": "Keep Formatting", "Manter Somente Texto": "Keep Text Only", "Use Ctrl+V para colar": "Use Ctrl+V to paste",
    "Borda Inferior": "Bottom Border", "Borda Superior": "Top Border", "Bordas Externas": "Outside Borders", "Sem Borda": "No Border",
    "Linha Horizontal": "Horizontal Line", "Espaçamento Padrão": "Default Spacing",
    "Adicionar Espaço Antes do Parágrafo": "Add Space Before Paragraph", "Remover Espaço Depois do Parágrafo": "Remove Space After Paragraph",
    "Use os estilos de Título para que eles apareçam aqui.": "Use Heading styles so they show up here.",
    "Digite algo na caixa acima para procurar.": "Type something above to search.", "Nenhum resultado.": "No results.",
    "Use os estilos Título 1, 2 e 3 para montar o sumário": "Use Heading 1, 2 and 3 styles to build the table of contents",
    "Fontes do tema": "Theme fonts", "Todas as fontes": "All fonts", "Trabalho escolar (ABNT)": "School paper (ABNT)", "Moderna": "Modern",
    "Salvar formatação?": "Keep formatting?", "Manter formato": "Keep format", "Salvar como .docx": "Save as .docx",
    "Este arquivo não é do Word. Para manter negrito, cores, tabelas e imagens, salve como .docx.": "This isn't a Word file. To keep bold, colors, tables and pictures, save it as .docx.",
    "Não foi possível gerar o PDF": "Couldn't create the PDF", "Inserir": "Insert",
    "Salvo com o novo nome; o arquivo antigo continua lá": "Saved with the new name; the old file is still there",
    "Primeira letra da frase em maiúscula.": "Sentence case.", "minúsculas": "lowercase", "MAIÚSCULAS": "UPPERCASE",
    "Colocar Cada Palavra em Maiúscula": "Capitalize Each Word", "aLTERNAR mAIÚSC./mINÚSC.": "tOGGLE cASE",
    "substituição feita": "replacement made", "substituições feitas": "replacements made", "(título vazio)": "(empty heading)",
    "Círculo cheio": "Filled circle", "Círculo vazio": "Hollow circle", "Quadrado": "Square", "Traço": "Dash", "Visto": "Check",
    "Arquivos .doc antigos não são suportados. Abra no Word ou no LibreOffice e salve como .docx.": "Old .doc files aren't supported. Open it in Word or LibreOffice and save as .docx.",
};
