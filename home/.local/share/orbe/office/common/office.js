// Base comum dos apps de escritório do Orbe: ponte com o Python, tema, abas da
// faixa de ferramentas, menus, diálogos, avisos e dicas.
"use strict";

const Office = {
    B: null,            // backend (QWebChannel)
    pt: true,
    en: {},             // tradução PT -> EN (cada app acrescenta a sua)

    connect() {
        return new Promise(resolve => {
            new QWebChannel(qt.webChannelTransport, ch => {
                Office.B = ch.objects.backend;
                Office.B.themeChanged.connect(t => Office.applyTheme(JSON.parse(t)));
                resolve(Office.B);
            });
        });
    },

    // Chamada ao Python que devolve uma Promise
    call(method, ...args) {
        return new Promise(resolve => Office.B[method](...args, resolve));
    },
    async json(method, ...args) {
        const r = await Office.call(method, ...args);
        try { return JSON.parse(r); } catch (e) { return r; }
    },

    T(s) { return Office.pt ? s : (Office.en[s] || s); },

    // Traduz textos marcados no HTML (data-t ou nós de texto de .t / title)
    translate(root = document) {
        if (Office.pt) return;
        root.querySelectorAll("[title]").forEach(el => { el.title = Office.T(el.title); });
        root.querySelectorAll("[data-tip]").forEach(el => { el.dataset.tip = Office.T(el.dataset.tip); });
        root.querySelectorAll("[placeholder]").forEach(el => { el.placeholder = Office.T(el.placeholder); });
        const walker = document.createTreeWalker(root.body || root, NodeFilter.SHOW_TEXT);
        const nodes = [];
        while (walker.nextNode()) nodes.push(walker.currentNode);
        for (const n of nodes) {
            const p = n.parentElement;
            if (!p || p.closest("i, .ic, [contenteditable], script, style, .mini")) continue;
            const s = n.nodeValue.trim();
            if (s && Office.en[s]) n.nodeValue = n.nodeValue.replace(s, Office.en[s]);
        }
    },

    // ---------- Tema ----------
    mix(a, b, t) {
        const p = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
        const A = p(a), C = p(b);
        return "#" + A.map((x, i) => Math.round(x + (C[i] - x) * t).toString(16).padStart(2, "0")).join("");
    },
    theme: null,
    applyTheme(t) {
        Office.theme = t;
        const r = document.documentElement.style;
        for (const k of ["bg", "s0", "s1", "s2", "s3", "s4", "s5", "fg", "fgSoft", "fgDim", "fgFaint", "acc", "onAcc",
                         "red", "green", "yellow", "blue", "orange", "magenta", "cyan"])
            if (t[k]) r.setProperty("--" + k, t[k]);
        r.setProperty("--canvas", t.light ? Office.mix(t.s2, t.s3, .5) : Office.mix(t.bg, t.s1, .55));
        document.documentElement.classList.toggle("light", !!t.light);
        document.dispatchEvent(new CustomEvent("orbe-theme", { detail: t }));
    },

    // ---------- Abas da faixa ----------
    setupTabs(onFile) {
        const tabs = document.querySelectorAll("#tabs button[data-tab]");
        const ribbon = document.getElementById("ribbon");
        tabs.forEach(b => {
            b.addEventListener("mousedown", e => e.preventDefault());
            b.addEventListener("click", () => {
                if (b.dataset.tab === "file") { onFile && onFile(); return; }
                if (ribbon.classList.contains("hidden")) ribbon.classList.remove("hidden");
                Office.showTab(b.dataset.tab);
            });
            b.addEventListener("dblclick", () => {
                if (b.dataset.tab !== "file") ribbon.classList.toggle("hidden");
            });
        });
        // Rolagem do mouse troca de aba (como no Word)
        ribbon.addEventListener("wheel", e => {
            if (Math.abs(e.deltaY) < Math.abs(e.deltaX)) return;
            const vis = [...tabs].filter(b => b.dataset.tab !== "file" && b.offsetParent);
            const i = vis.findIndex(b => b.classList.contains("on"));
            const n = vis[Math.max(0, Math.min(vis.length - 1, i + Math.sign(e.deltaY)))];
            if (n) Office.showTab(n.dataset.tab);
            e.preventDefault();
        }, { passive: false });
    },
    showTab(id) {
        document.querySelectorAll("#tabs button[data-tab]").forEach(b => b.classList.toggle("on", b.dataset.tab === id));
        document.querySelectorAll("#ribbon .panel").forEach(p => p.classList.toggle("on", p.dataset.panel === id));
    },

    // ---------- Menus ----------
    _menu: null,
    closeMenu() {
        if (Office._menu) { Office._menu.remove(); Office._menu = null; }
    },
    // items: [{icon, label, key, on, action}] | "-" | {head} | elemento DOM
    menu(anchor, items, opts = {}) {
        Office.closeMenu();
        const m = document.createElement("div");
        m.className = "menu";
        for (const it of items) {
            if (it === "-") { m.appendChild(Object.assign(document.createElement("div"), { className: "sep" })); continue; }
            if (it instanceof Element) { m.appendChild(it); continue; }
            if (it.head) { m.appendChild(Object.assign(document.createElement("div"), { className: "head", textContent: it.head })); continue; }
            const b = document.createElement("button");
            b.className = "mi" + (it.on ? " on" : "");
            b.innerHTML = (it.icon ? `<i>${it.icon}</i>` : (opts.noIcons ? "" : `<i></i>`)) +
                `<span style="${it.style || ""}">${it.label}</span>` + (it.key ? `<span class="key">${it.key}</span>` : "");
            b.addEventListener("mousedown", e => e.preventDefault());
            b.addEventListener("click", () => { Office.closeMenu(); it.action && it.action(); });
            m.appendChild(b);
        }
        document.body.appendChild(m);
        const r = anchor.getBoundingClientRect ? anchor.getBoundingClientRect() : anchor;
        let x = r.left, y = r.bottom + 4;
        const mw = m.offsetWidth, mh = m.offsetHeight;
        if (x + mw > innerWidth - 8) x = innerWidth - mw - 8;
        if (y + mh > innerHeight - 8) y = Math.max(8, r.top - mh - 4);
        m.style.left = x + "px"; m.style.top = y + "px";
        Office._menu = m;
        setTimeout(() => {
            const close = e => {
                if (Office._menu && !Office._menu.contains(e.target)) {
                    Office.closeMenu(); document.removeEventListener("mousedown", close, true);
                }
            };
            document.addEventListener("mousedown", close, true);
        });
        return m;
    },

    PALETTE: [
        "#000000", "#434343", "#666666", "#999999", "#b7b7b7", "#cccccc", "#d9d9d9", "#efefef", "#f3f3f3", "#ffffff",
        "#980000", "#ff0000", "#ff9900", "#ffff00", "#00ff00", "#00ffff", "#4a86e8", "#0000ff", "#9900ff", "#ff00ff",
        "#e6b8af", "#f4cccc", "#fce5cd", "#fff2cc", "#d9ead3", "#d0e0e3", "#c9daf8", "#cfe2f3", "#d9d2e9", "#ead1dc",
        "#cc4125", "#e06666", "#f6b26b", "#ffd966", "#93c47d", "#76a5af", "#6d9eeb", "#6fa8dc", "#8e7cc3", "#c27ba0",
        "#85200c", "#990000", "#b45f06", "#bf9000", "#38761d", "#134f5c", "#1155cc", "#0b5394", "#351c75", "#741b47",
    ],
    colorMenu(anchor, onPick, { auto = null, palette = null } = {}) {
        const wrap = document.createElement("div");
        if (auto) {
            const b = document.createElement("button");
            b.className = "mi";
            b.innerHTML = `<i>${auto.icon || "format_color_reset"}</i><span>${auto.label}</span>`;
            b.addEventListener("mousedown", e => e.preventDefault());
            b.addEventListener("click", () => { Office.closeMenu(); onPick(null); });
            wrap.appendChild(b);
            wrap.appendChild(Object.assign(document.createElement("div"), { className: "sep" }));
        }
        const g = document.createElement("div");
        g.className = "colors";
        for (const c of (palette || Office.PALETTE)) {
            const b = document.createElement("button");
            b.style.background = c;
            b.title = c;
            b.addEventListener("mousedown", e => e.preventDefault());
            b.addEventListener("click", () => { Office.closeMenu(); onPick(c); });
            g.appendChild(b);
        }
        wrap.appendChild(g);
        const more = document.createElement("button");
        more.className = "mi";
        more.innerHTML = `<i>palette</i><span>${Office.T("Mais cores…")}</span>`;
        more.addEventListener("mousedown", e => e.preventDefault());
        more.addEventListener("click", () => {
            const inp = document.createElement("input");
            inp.type = "color";
            inp.style.position = "fixed"; inp.style.opacity = 0;
            document.body.appendChild(inp);
            inp.addEventListener("change", () => { onPick(inp.value); inp.remove(); });
            inp.click();
            Office.closeMenu();
        });
        wrap.appendChild(more);
        return Office.menu(anchor, [wrap]);
    },

    // ---------- Diálogos ----------
    // body: HTML; actions: [{label, value, primary, danger}] -> Promise(valor, elemento)
    dialog({ title, text = "", body = "", actions = [{ label: "OK", value: true, primary: true }], onOpen }) {
        return new Promise(resolve => {
            const s = document.createElement("div");
            s.className = "scrim";
            s.innerHTML = `<div class="dialog"><h2></h2>${text ? "<p></p>" : ""}<div class="body">${body}</div><div class="actions"></div></div>`;
            s.querySelector("h2").textContent = title;
            if (text) s.querySelector("p").textContent = text;
            const box = s.querySelector(".dialog");
            const done = v => { s.remove(); document.removeEventListener("keydown", key, true); resolve([v, box]); };
            const acts = s.querySelector(".actions");
            for (const a of actions) {
                const b = document.createElement("button");
                b.className = "btn" + (a.primary ? " primary" : "") + (a.danger ? " danger" : "");
                b.textContent = a.label;
                b.addEventListener("click", () => done(a.value));
                acts.appendChild(b);
            }
            const key = e => {
                if (e.key === "Escape") { e.preventDefault(); e.stopPropagation(); done(null); }
                if (e.key === "Enter" && !(e.target instanceof HTMLTextAreaElement)) {
                    const p = actions.find(a => a.primary);
                    if (p) { e.preventDefault(); e.stopPropagation(); done(p.value); }
                }
            };
            document.addEventListener("keydown", key, true);
            s.addEventListener("mousedown", e => { if (e.target === s) done(null); });
            document.body.appendChild(s);
            Office.translate(s);
            const first = s.querySelector("input, textarea, select");
            if (first) setTimeout(() => { first.focus(); first.select && first.select(); }, 30);
            onOpen && onOpen(box);
        });
    },
    alert(title, text) {
        return Office.dialog({ title, text, actions: [{ label: "OK", value: true, primary: true }] });
    },
    async confirm(title, text, yes = "OK", danger = false) {
        const [v] = await Office.dialog({ title, text, actions: [
            { label: Office.T("Cancelar"), value: false }, { label: yes, value: true, primary: !danger, danger }] });
        return !!v;
    },

    // ---------- Avisos ----------
    toast(msg, ms = 2200) {
        let t = document.getElementById("toast");
        if (!t) { t = document.createElement("div"); t.id = "toast"; document.body.appendChild(t); }
        t.textContent = msg;
        t.classList.add("on");
        clearTimeout(Office._toastT);
        Office._toastT = setTimeout(() => t.classList.remove("on"), ms);
    },

    // ---------- Dicas (no lugar do title nativo) ----------
    setupTips() {
        let tip = null, timer = null;
        const hide = () => { clearTimeout(timer); if (tip) { tip.remove(); tip = null; } };
        document.addEventListener("mouseover", e => {
            const el = e.target.closest("[title], [data-tip]");
            if (!el || el.closest(".menu .colors") || el.closest("#doc")) return;
            if (el.title) { el.dataset.tip = el.title; el.removeAttribute("title"); }
            hide();
            timer = setTimeout(() => {
                if (!el.isConnected) return;
                const [head, ...rest] = el.dataset.tip.split("\n");
                tip = document.createElement("div");
                tip.className = "tip";
                tip.innerHTML = rest.length ? `<b></b><span></span>` : `<span></span>`;
                if (rest.length) { tip.querySelector("b").textContent = head; tip.querySelector("span").textContent = rest.join(" "); }
                else tip.querySelector("span").textContent = head;
                document.body.appendChild(tip);
                const r = el.getBoundingClientRect();
                let x = r.left + r.width / 2 - tip.offsetWidth / 2, y = r.bottom + 8;
                x = Math.max(6, Math.min(innerWidth - tip.offsetWidth - 6, x));
                if (y + tip.offsetHeight > innerHeight - 4) y = r.top - tip.offsetHeight - 8;
                tip.style.left = x + "px"; tip.style.top = y + "px";
            }, 550);
        });
        document.addEventListener("mouseout", e => { if (e.target.closest("[data-tip]")) hide(); });
        document.addEventListener("mousedown", hide, true);
    },

    when(ts) {
        const d = new Date(ts * 1000), now = new Date();
        const same = d.toDateString() === now.toDateString();
        const y = new Date(now); y.setDate(now.getDate() - 1);
        const hm = d.toLocaleTimeString(Office.pt ? "pt-BR" : "en-US", { hour: "2-digit", minute: "2-digit" });
        if (same) return Office.T("Hoje") + ", " + hm;
        if (d.toDateString() === y.toDateString()) return Office.T("Ontem") + ", " + hm;
        return d.toLocaleDateString(Office.pt ? "pt-BR" : "en-US", { day: "numeric", month: "short", year: "numeric" });
    },

    esc(s) { return String(s).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c])); },
};
