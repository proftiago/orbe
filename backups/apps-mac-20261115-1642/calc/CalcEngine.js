// Motor da Orbe Calculadora: lê a expressão e calcula, sem executar código
// (analisador próprio, com precedência). Entende:
//   + − × ÷ ^ ( )   2(3+4) e 2π (multiplicação implícita)   −x
//   x!  x%  (200 + 10% = 220, como no celular)   √x
//   sin cos tan asin acos atan log ln abs   π  e   ans (último resultado)
// Ângulos em graus ou radianos. Erro → null.
.pragma library

function tokenize(s) {
    s = s.replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/,/g, ".").replace(/\s+/g, "").toLowerCase()
    var out = [], i = 0
    while (i < s.length) {
        var c = s[i], m
        if ((m = s.slice(i).match(/^\d*\.?\d+(?:e[+-]?\d+)?/)) && /[\d.]/.test(c)) { out.push({ t: "num", v: parseFloat(m[0]) }); i += m[0].length; continue }
        if (c === "π") { out.push({ t: "num", v: Math.PI }); i++; continue }
        if ((m = s.slice(i).match(/^(asin|acos|atan|sin|cos|tan|log|ln|abs|sqrt|ans|pi|e)/))) {
            var w = m[1]
            if (w === "pi") out.push({ t: "num", v: Math.PI })
            else if (w === "e") out.push({ t: "num", v: Math.E })
            else if (w === "ans") out.push({ t: "ans" })
            else out.push({ t: "fn", v: w })
            i += w.length; continue
        }
        if (c === "√") { out.push({ t: "fn", v: "sqrt" }); i++; continue }
        if ("+-*/^()!%".indexOf(c) >= 0) { out.push({ t: "op", v: c }); i++; continue }
        return null
    }
    // Multiplicação implícita: 2(…), 2π, )(, )2, 3√4, 2sin…
    var res = []
    for (var k = 0; k < out.length; k++) {
        var a = res[res.length - 1], b = out[k]
        var aEnd = a && (a.t === "num" || a.t === "ans" || (a.t === "op" && (a.v === ")" || a.v === "!" || a.v === "%")))
        var bStart = b.t === "num" || b.t === "ans" || b.t === "fn" || (b.t === "op" && b.v === "(")
        if (aEnd && bStart) res.push({ t: "op", v: "*" })
        res.push(b)
    }
    return res
}

// Analisador recursivo:  expr := term (('+'|'-') term)*
//                        term := unary (('*'|'/') unary)*
//                        unary := '-' unary | power
//                        power := postfix ('^' unary)?
//                        postfix := primary ('!' | '%')*
function evaluate(src, opts) {
    opts = opts || {}
    var toks = tokenize(src)
    if (!toks || !toks.length) return null
    var p = 0, deg = opts.degrees !== false, ans = opts.ans || 0
    function peek() { return toks[p] }
    function eat(v) { if (toks[p] && toks[p].t === "op" && toks[p].v === v) { p++; return true } return false }
    function fact(n) { if (n < 0 || n !== Math.floor(n) || n > 170) return NaN; var r = 1; for (var i = 2; i <= n; i++) r *= i; return r }
    function call(f, x) {
        var toRad = deg ? Math.PI / 180 : 1
        switch (f) {
        case "sin": return Math.sin(x * toRad)
        case "cos": return Math.cos(x * toRad)
        case "tan": return Math.tan(x * toRad)
        case "asin": return Math.asin(x) / toRad
        case "acos": return Math.acos(x) / toRad
        case "atan": return Math.atan(x) / toRad
        case "log": return Math.log10(x)
        case "ln": return Math.log(x)
        case "abs": return Math.abs(x)
        case "sqrt": return Math.sqrt(x)
        }
        return NaN
    }
    function primary() {
        var t = peek()
        if (!t) throw "fim"
        if (t.t === "num") { p++; return { v: t.v } }
        if (t.t === "ans") { p++; return { v: ans } }
        if (t.t === "fn") {
            p++
            var arg = eat("(") ? (function () { var r = expr(); eat(")"); return r.v })() : unary().v
            return { v: call(t.v, arg) }
        }
        if (eat("(")) { var r = expr(); eat(")"); return { v: r.v } }     // ")" que falta no fim é aceito
        throw "inesperado"
    }
    function postfix() {
        var r = primary()
        while (true) {
            if (eat("!")) r = { v: fact(r.v) }
            else if (eat("%")) r = { v: r.v / 100, pct: true }
            else break
        }
        return r
    }
    function unary() {
        if (eat("-")) { var r = unary(); return { v: -r.v, pct: r.pct } }      // −3^2 = −9
        if (eat("+")) return unary()
        return power()
    }
    function power() {
        var b = postfix()
        if (eat("^")) { var e = unary(); return { v: Math.pow(b.v, e.v) } }   // 2^3^2 = 2^9, 2^−1
        return b
    }
    function term() {
        var r = unary()
        while (true) {
            if (eat("*")) r = { v: r.v * unary().v }
            else if (eat("/")) r = { v: r.v / unary().v }
            else break
        }
        return r
    }
    function expr() {
        var r = term()
        while (true) {
            if (eat("+")) { var a = term(); r = { v: a.pct ? r.v * (1 + a.v) : r.v + a.v } }       // 200 + 10% = 220
            else if (eat("-")) { var b = term(); r = { v: b.pct ? r.v * (1 - b.v) : r.v - b.v } }
            else break
        }
        return r
    }
    try {
        var r = expr()
        if (p < toks.length) return null
        return isFinite(r.v) ? r.v : null
    } catch (e) {
        return null
    }
}

// Mostra o número sem "lixo" de ponto flutuante (0.1+0.2 = 0.3)
function format(n, locale) {
    if (n === null || n === undefined || !isFinite(n)) return ""
    if (Math.abs(n) >= 1e15 || (Math.abs(n) < 1e-9 && n !== 0)) return n.toExponential(8).replace(/\.?0+e/, "e")
    var r = parseFloat(n.toPrecision(12))
    var dec = (String(r).split(".")[1] || "").length
    return r.toLocaleString(locale, "f", Math.min(dec, 10))
}
