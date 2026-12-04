// Funções da busca (Launcher.qml) que só fazem contas, sem tocar no sistema:
// unidades, calculadora, fusos horários, datas, atalhos da web, emojis em
// português e a ajuda ("?"). Recebem tudo o que precisam por parâmetro.
.pragma library

var T = function (s) { return s }
var PT = true
function setTranslator(fn, portuguese) { T = fn; PT = portuguese }

function plain(s) { return (s || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().trim() }

// ===================================================================== Unidades
// [grupo, fator para a unidade base]; temperatura é tratada à parte
var UNITS = {
    // comprimento (metro)
    km: ["len", 1000], m: ["len", 1], cm: ["len", 0.01], mm: ["len", 0.001],
    mi: ["len", 1609.344], milha: ["len", 1609.344], milhas: ["len", 1609.344], mile: ["len", 1609.344], miles: ["len", 1609.344],
    ft: ["len", 0.3048], pe: ["len", 0.3048], pes: ["len", 0.3048], feet: ["len", 0.3048], foot: ["len", 0.3048],
    "in": ["len", 0.0254], pol: ["len", 0.0254], polegada: ["len", 0.0254], polegadas: ["len", 0.0254], inch: ["len", 0.0254], inches: ["len", 0.0254],
    yd: ["len", 0.9144], jarda: ["len", 0.9144], nmi: ["len", 1852],
    // massa (grama)
    t: ["mass", 1e6], kg: ["mass", 1000], g: ["mass", 1], mg: ["mass", 0.001],
    lb: ["mass", 453.59237], lbs: ["mass", 453.59237], libra: ["mass", 453.59237], oz: ["mass", 28.349523125], onca: ["mass", 28.349523125],
    // volume (litro)
    l: ["vol", 1], litro: ["vol", 1], litros: ["vol", 1], ml: ["vol", 0.001], dl: ["vol", 0.1],
    gal: ["vol", 3.785411784], galao: ["vol", 3.785411784], floz: ["vol", 0.0295735], pint: ["vol", 0.473176],
    cup: ["vol", 0.24], cups: ["vol", 0.24], xicara: ["vol", 0.24], xicaras: ["vol", 0.24],
    tbsp: ["vol", 0.015], colher: ["vol", 0.015], colheres: ["vol", 0.015], tsp: ["vol", 0.005], colherchá: ["vol", 0.005],
    // área (m²)
    m2: ["area", 1], km2: ["area", 1e6], cm2: ["area", 1e-4], ha: ["area", 1e4], hectare: ["area", 1e4], hectares: ["area", 1e4],
    acre: ["area", 4046.8564224], acres: ["area", 4046.8564224], ft2: ["area", 0.09290304],
    // velocidade (m/s)
    "km/h": ["speed", 1 / 3.6], kmh: ["speed", 1 / 3.6], "m/s": ["speed", 1], mph: ["speed", 0.44704], kn: ["speed", 0.514444], nos: ["speed", 0.514444],
    // dados (byte)
    b: ["data", 1], kb: ["data", 1e3], mb: ["data", 1e6], gb: ["data", 1e9], tb: ["data", 1e12],
    kib: ["data", 1024], mib: ["data", 1048576], gib: ["data", 1073741824],
    // tempo (segundo)
    s: ["time", 1], seg: ["time", 1], segundos: ["time", 1], min: ["time", 60], minutos: ["time", 60], h: ["time", 3600], hora: ["time", 3600], horas: ["time", 3600],
    dia: ["time", 86400], dias: ["time", 86400], day: ["time", 86400], days: ["time", 86400], semana: ["time", 604800], semanas: ["time", 604800], week: ["time", 604800], weeks: ["time", 604800],
    // temperatura
    c: ["temp"], f: ["temp"], k: ["temp"]
}
var LABEL = { c: "°C", f: "°F", k: "K", m2: "m²", km2: "km²", cm2: "cm²", ft2: "ft²", floz: "fl oz", "km/h": "km/h", kmh: "km/h" }

function unitKey(u) {
    u = plain(u).replace(/^°/, "").replace(/²/g, "2").replace(/\.$/, "")
    var alias = { "celsius": "c", "fahrenheit": "f", "kelvin": "k", "metros": "m", "metro": "m", "quilometros": "km", "quilometro": "km",
                  "gramas": "g", "grama": "g", "quilos": "kg", "quilo": "kg", "km/hora": "km/h", "por hora": "km/h", "\"": "in", "'": "ft",
                  "fl oz": "floz", "m²": "m2", "metros quadrados": "m2" }
    u = alias[u] || u
    return UNITS[u] ? u : null
}
function convert(v, a, b) {
    var ua = UNITS[a], ub = UNITS[b]
    if (!ua || !ub || ua[0] !== ub[0]) return NaN
    if (ua[0] !== "temp") return v * ua[1] / ub[1]
    var c = a === "c" ? v : a === "f" ? (v - 32) * 5 / 9 : v - 273.15
    return b === "c" ? c : b === "f" ? c * 9 / 5 + 32 : c + 273.15
}
// "5 km em mi", "72f", "5 ft 11 in em cm", "5'11\" em cm", "2 xícaras em ml", "100 km/h em mph"
function units(q, fmt) {
    q = plain(q).replace(",", ".")
    var m, to, total = NaN, from = null
    // 5'11" ou 5 ft 11 in
    m = q.match(/^(\d+(?:\.\d+)?)\s*(?:'|ft|pes|pe)\s*(\d+(?:\.\d+)?)\s*(?:"|in|pol)?\s*(?:em|para|to|in)\s+([a-z/²"']+)$/)
    if (m) { from = "in"; total = parseFloat(m[1]) * 12 + parseFloat(m[2]); to = unitKey(m[3]) }
    if (!from) {
        m = q.match(/^(-?\d+(?:\.\d+)?)\s*°?\s*([a-z/²"']+(?:\s(?:oz|hora))?)\s+(?:em|para|to|in)\s+°?\s*([a-z/²"']+(?:\s(?:oz|hora))?)$/)
        if (m) { from = unitKey(m[2]); total = parseFloat(m[1]); to = unitKey(m[3]) }
    }
    // Só temperatura sem destino: "72f" → °C, "30c" → °F
    if (!from) {
        m = q.match(/^(-?\d+(?:\.\d+)?)\s*°\s*([cf])$|^(-?\d+(?:\.\d+)?)([cf])$/)
        if (m) { total = parseFloat(m[1] || m[3]); from = m[2] || m[4]; to = from === "c" ? "f" : "c" }
    }
    if (!from || !to) return null
    var r = convert(total, from, to)
    if (!isFinite(r)) return null
    return { value: fmt(r), text: fmt(r) + " " + (LABEL[to] || to), sub: fmt(total) + " " + (LABEL[from] || from) + " → " + (LABEL[to] || to) }
}

// ===================================================================== Calculadora
// Aceita: + - * / ^ ( ) %, √ e raiz, sqrt, sin cos tan log ln abs, π/pi, e, fatorial (5!)
function calc(q, fmt) {
    var s = plain(q)
    if (!/\d|pi|π/.test(s)) return null
    // "15% de 200" / "15% of 200"
    var m = s.match(/^(-?\d+(?:[.,]\d+)?)\s*%\s*(?:de|of)\s*(-?\d+(?:[.,]\d+)?)$/)
    if (m) { var r0 = parseFloat(m[1].replace(",", ".")) / 100 * parseFloat(m[2].replace(",", ".")); return { value: fmt(r0), text: fmt(r0) } }
    var e = s.replace(/×|x(?=\s*[\d(])/g, "*").replace(/÷/g, "/").replace(/(\d),(\d)/g, "$1.$2")
             .replace(/raiz\s+(?:quadrada\s+)?de\s+/g, "√").replace(/\bsqrt\s*/g, "√")
             .replace(/π|\bpi\b/g, "(pi)").replace(/\^/g, "**")
    if (!/^[\d\s+\-*/().%!√a-z]*$/.test(e)) return null
    // Só funções conhecidas
    var words = e.match(/[a-z]+/gi) || []
    var ok = { pi: 1, sin: 1, cos: 1, tan: 1, log: 1, ln: 1, abs: 1, e: 1 }
    for (var i = 0; i < words.length; i++) if (!ok[words[i]]) return null
    var hasOp = /\d\s*[+\-*/%]|\*\*|!|√|sin|cos|tan|log|ln|abs|pi/.test(e)
    if (!hasOp) return null
    e = e.replace(/(\d+(?:\.\d+)?)\s*!/g, "fact($1)")
         .replace(/√\s*(\d+(?:\.\d+)?|\([^()]*\))/g, "Math.sqrt($1)")
         .replace(/\bsin\b/g, "Math.sin").replace(/\bcos\b/g, "Math.cos").replace(/\btan\b/g, "Math.tan")
         .replace(/\blog\b/g, "Math.log10").replace(/\bln\b/g, "Math.log").replace(/\babs\b/g, "Math.abs")
         .replace(/\(pi\)/g, "(Math.PI)").replace(/\be\b/g, "Math.E")
    try {
        var r = Function("fact", '"use strict"; return (' + e + ")")(function (n) { var p = 1; for (var k = 2; k <= n; k++) p *= k; return p })
        if (typeof r === "number" && isFinite(r)) return { value: fmt(r), text: fmt(r) }
    } catch (err) {}
    return null
}

// ===================================================================== Fusos horários
var CITIES = {
    "brasil": "America/Sao_Paulo", "brazil": "America/Sao_Paulo", "sao paulo": "America/Sao_Paulo", "rio": "America/Sao_Paulo", "rio de janeiro": "America/Sao_Paulo",
    "brasilia": "America/Sao_Paulo", "manaus": "America/Manaus", "recife": "America/Recife", "noronha": "America/Noronha", "acre": "America/Rio_Branco",
    "nova york": "America/New_York", "nova iorque": "America/New_York", "new york": "America/New_York", "ny": "America/New_York", "miami": "America/New_York",
    "boston": "America/New_York", "washington": "America/New_York", "orlando": "America/New_York", "chicago": "America/Chicago", "texas": "America/Chicago",
    "dallas": "America/Chicago", "houston": "America/Chicago", "denver": "America/Denver", "los angeles": "America/Los_Angeles", "la": "America/Los_Angeles",
    "california": "America/Los_Angeles", "san francisco": "America/Los_Angeles", "seattle": "America/Los_Angeles", "las vegas": "America/Los_Angeles",
    "alasca": "America/Anchorage", "toronto": "America/Toronto", "canada": "America/Toronto", "vancouver": "America/Vancouver",
    "mexico": "America/Mexico_City", "cidade do mexico": "America/Mexico_City", "bogota": "America/Bogota", "colombia": "America/Bogota",
    "lima": "America/Lima", "peru": "America/Lima", "santiago": "America/Santiago", "chile": "America/Santiago",
    "buenos aires": "America/Argentina/Buenos_Aires", "argentina": "America/Argentina/Buenos_Aires", "montevideu": "America/Montevideo",
    "montevideo": "America/Montevideo", "uruguai": "America/Montevideo", "caracas": "America/Caracas",
    "lisboa": "Europe/Lisbon", "lisbon": "Europe/Lisbon", "portugal": "Europe/Lisbon", "porto": "Europe/Lisbon",
    "londres": "Europe/London", "london": "Europe/London", "inglaterra": "Europe/London", "england": "Europe/London", "uk": "Europe/London", "reino unido": "Europe/London",
    "dublin": "Europe/Dublin", "irlanda": "Europe/Dublin", "madri": "Europe/Madrid", "madrid": "Europe/Madrid", "espanha": "Europe/Madrid", "barcelona": "Europe/Madrid",
    "paris": "Europe/Paris", "franca": "Europe/Paris", "france": "Europe/Paris", "berlim": "Europe/Berlin", "berlin": "Europe/Berlin", "alemanha": "Europe/Berlin",
    "germany": "Europe/Berlin", "roma": "Europe/Rome", "rome": "Europe/Rome", "italia": "Europe/Rome", "italy": "Europe/Rome", "milao": "Europe/Rome",
    "amsterda": "Europe/Amsterdam", "amsterdam": "Europe/Amsterdam", "holanda": "Europe/Amsterdam", "bruxelas": "Europe/Brussels", "belgica": "Europe/Brussels",
    "zurique": "Europe/Zurich", "suica": "Europe/Zurich", "viena": "Europe/Vienna", "austria": "Europe/Vienna", "varsovia": "Europe/Warsaw", "polonia": "Europe/Warsaw",
    "estocolmo": "Europe/Stockholm", "suecia": "Europe/Stockholm", "oslo": "Europe/Oslo", "noruega": "Europe/Oslo", "helsinque": "Europe/Helsinki", "finlandia": "Europe/Helsinki",
    "atenas": "Europe/Athens", "grecia": "Europe/Athens", "istambul": "Europe/Istanbul", "istanbul": "Europe/Istanbul", "turquia": "Europe/Istanbul",
    "moscou": "Europe/Moscow", "moscow": "Europe/Moscow", "russia": "Europe/Moscow", "kiev": "Europe/Kyiv", "ucrania": "Europe/Kyiv",
    "luanda": "Africa/Luanda", "angola": "Africa/Luanda", "maputo": "Africa/Maputo", "mocambique": "Africa/Maputo", "joanesburgo": "Africa/Johannesburg",
    "africa do sul": "Africa/Johannesburg", "cairo": "Africa/Cairo", "egito": "Africa/Cairo", "lagos": "Africa/Lagos", "nigeria": "Africa/Lagos",
    "dubai": "Asia/Dubai", "emirados": "Asia/Dubai", "india": "Asia/Kolkata", "mumbai": "Asia/Kolkata", "nova delhi": "Asia/Kolkata", "bangkok": "Asia/Bangkok",
    "tailandia": "Asia/Bangkok", "singapura": "Asia/Singapore", "singapore": "Asia/Singapore", "pequim": "Asia/Shanghai", "beijing": "Asia/Shanghai",
    "xangai": "Asia/Shanghai", "shanghai": "Asia/Shanghai", "china": "Asia/Shanghai", "hong kong": "Asia/Hong_Kong", "toquio": "Asia/Tokyo", "tokyo": "Asia/Tokyo",
    "japao": "Asia/Tokyo", "japan": "Asia/Tokyo", "seul": "Asia/Seoul", "seoul": "Asia/Seoul", "coreia": "Asia/Seoul", "jacarta": "Asia/Jakarta",
    "manila": "Asia/Manila", "israel": "Asia/Jerusalem", "jerusalem": "Asia/Jerusalem", "tel aviv": "Asia/Jerusalem",
    "sydney": "Australia/Sydney", "australia": "Australia/Sydney", "melbourne": "Australia/Melbourne", "perth": "Australia/Perth",
    "auckland": "Pacific/Auckland", "nova zelandia": "Pacific/Auckland", "havai": "Pacific/Honolulu", "hawaii": "Pacific/Honolulu",
    "utc": "UTC", "gmt": "UTC"
}
// Siglas: horário fixo (a sigla já diz se é de verão)
var ABBR = { utc: 0, gmt: 0, wet: 0, west: 60, bst: 60, cet: 60, cest: 120, eet: 120, eest: 180, msk: 180, ist: 330, jst: 540, kst: 540,
             est: -300, edt: -240, cst: -360, cdt: -300, mst: -420, mdt: -360, pst: -480, pdt: -420, brt: -180, art: -180, aest: 600, aedt: 660 }
var NAMES = { "America/Sao_Paulo": "Brasília", "America/Manaus": "Manaus", "America/Recife": "Recife", "America/Noronha": "Noronha", "America/Rio_Branco": "Acre",
              "America/New_York": "Nova York", "America/Chicago": "Chicago", "America/Denver": "Denver", "America/Los_Angeles": "Los Angeles",
              "America/Anchorage": "Alasca", "America/Toronto": "Toronto", "America/Vancouver": "Vancouver", "America/Mexico_City": "Cidade do México",
              "America/Bogota": "Bogotá", "America/Lima": "Lima", "America/Santiago": "Santiago", "America/Argentina/Buenos_Aires": "Buenos Aires",
              "America/Montevideo": "Montevidéu", "America/Caracas": "Caracas", "Europe/Lisbon": "Lisboa", "Europe/London": "Londres", "Europe/Dublin": "Dublin",
              "Europe/Madrid": "Madri", "Europe/Paris": "Paris", "Europe/Berlin": "Berlim", "Europe/Rome": "Roma", "Europe/Amsterdam": "Amsterdã",
              "Europe/Brussels": "Bruxelas", "Europe/Zurich": "Zurique", "Europe/Vienna": "Viena", "Europe/Warsaw": "Varsóvia", "Europe/Stockholm": "Estocolmo",
              "Europe/Oslo": "Oslo", "Europe/Helsinki": "Helsinque", "Europe/Athens": "Atenas", "Europe/Istanbul": "Istambul", "Europe/Moscow": "Moscou",
              "Europe/Kyiv": "Kiev", "Africa/Luanda": "Luanda", "Africa/Maputo": "Maputo", "Africa/Johannesburg": "Joanesburgo", "Africa/Cairo": "Cairo",
              "Africa/Lagos": "Lagos", "Asia/Dubai": "Dubai", "Asia/Kolkata": "Índia", "Asia/Bangkok": "Bangkok", "Asia/Singapore": "Singapura",
              "Asia/Shanghai": "China", "Asia/Hong_Kong": "Hong Kong", "Asia/Tokyo": "Tóquio", "Asia/Seoul": "Seul", "Asia/Jakarta": "Jacarta",
              "Asia/Manila": "Manila", "Asia/Jerusalem": "Israel", "Australia/Sydney": "Sydney", "Australia/Melbourne": "Melbourne",
              "Australia/Perth": "Perth", "Pacific/Auckland": "Nova Zelândia", "Pacific/Honolulu": "Havaí", "UTC": "UTC" }

function zoneName(z) { return NAMES[z] || z.split("/").pop().replace(/_/g, " ") }
function findZone(w, tz) {
    w = plain(w).replace(/^(de|do|da|em|no|na|in|at)\s+/, "")
    if (ABBR[w] !== undefined) return { name: w.toUpperCase(), off: ABBR[w] }
    var z = CITIES[w]
    if (!z || tz.offsets[z] === undefined) return null
    return { name: zoneName(z), zone: z, off: tz.offsets[z] }
}
function hhmm(minutes, clock24) {
    minutes = ((minutes % 1440) + 1440) % 1440
    var h = Math.floor(minutes / 60), m = minutes % 60
    var mm = (m < 10 ? "0" : "") + m
    if (clock24) return (h < 10 ? "0" : "") + h + ":" + mm
    return ((h % 12) || 12) + ":" + mm + (h < 12 ? " AM" : " PM")
}
function dayShift(utcMin, off, localOff) {
    var a = Math.floor((utcMin + off) / 1440), b = Math.floor((utcMin + localOff) / 1440)
    return a > b ? " (+1 " + T("dia") + ")" : a < b ? " (−1 " + T("dia") + ")" : ""
}
// "hora em lisboa", "time in tokyo", "15h de londres no brasil", "3pm cet to pst", "hora"
function time(q, tz, nowMs, clock24) {
    if (!tz) return []
    var s = plain(q)
    var utcMin = Math.floor(nowMs / 60000)
    var localOff = tz.offsets[tz.local] || 0
    var m = s.match(/^(?:que\s+)?(?:hora|horas|time)(?:\s+(?:e|sao|é))?(?:\s+(?:em|no|na|in|at)\s+(.+))?$/)
    if (m) {
        var list = []
        var targets = m[1] ? [m[1]] : ["lisboa", "londres", "nova york", "toquio"]
        for (var i = 0; i < targets.length; i++) {
            var z = findZone(targets[i], tz)
            if (!z) continue
            var d = (z.off - localOff) / 60
            list.push({ kind: "time", title: hhmm(utcMin + z.off, clock24) + "  ·  " + z.name, glyph: "󰥔",
                        sub: (d === 0 ? T("mesmo horário daqui") : (d > 0 ? "+" : "") + d + " h " + T("em relação a") + " " + zoneName(tz.local)) + dayShift(utcMin, z.off, localOff),
                        value: hhmm(utcMin + z.off, clock24) })
        }
        return list
    }
    // Conversão: "15h de londres no brasil", "15:30 lisboa em tokyo", "3pm cet to pst"
    m = s.match(/^(\d{1,2})(?:[:h](\d{2}))?\s*(h|am|pm)?\s+(?:de|em|in|from)?\s*(.+?)\s+(?:no|na|em|para|to|in)\s+(.+)$/)
    if (!m) return []
    var hr = parseInt(m[1]), mi = parseInt(m[2] || "0")
    if (m[3] === "pm" && hr < 12) hr += 12
    if (m[3] === "am" && hr === 12) hr = 0
    if (hr > 23 || mi > 59) return []
    var from = findZone(m[4], tz), to = findZone(m[5], tz)
    if (!from || !to) return []
    var t = hr * 60 + mi - from.off + to.off
    var shift = t >= 1440 ? " (+1 " + T("dia") + ")" : t < 0 ? " (−1 " + T("dia") + ")" : ""
    return [{ kind: "time", title: hhmm(t, clock24) + "  ·  " + to.name + shift, glyph: "󰥔",
              sub: hhmm(hr * 60 + mi, clock24) + " " + from.name + " → " + to.name, value: hhmm(t, clock24) }]
}

// ===================================================================== Datas
var MONTHS = { jan: 0, janeiro: 0, january: 0, fev: 1, fevereiro: 1, feb: 1, february: 1, mar: 2, marco: 2, march: 2, abr: 3, abril: 3, apr: 3, april: 3,
               mai: 4, maio: 4, may: 4, jun: 5, junho: 5, june: 5, jul: 6, julho: 6, july: 6, ago: 7, agosto: 7, aug: 7, august: 7,
               set: 8, setembro: 8, sep: 8, sept: 8, september: 8, out: 9, outubro: 9, oct: 9, october: 9, nov: 10, novembro: 10, november: 10,
               dez: 11, dezembro: 11, dec: 11, december: 11 }
var WEEKDAYS = { domingo: 0, sunday: 0, segunda: 1, monday: 1, terca: 2, tuesday: 2, quarta: 3, wednesday: 3, quinta: 4, thursday: 4,
                 sexta: 5, friday: 5, sabado: 6, saturday: 6 }
var SPECIAL = { natal: [11, 25], christmas: [11, 25], "ano novo": [0, 1], "new year": [0, 1], reveillon: [0, 1] }

function startOfDay(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
function parseDate(w, now) {
    w = plain(w).replace(/^(o |a |the )/, "")
    var today = startOfDay(now), m, d = null
    if (w === "hoje" || w === "today") return today
    if (w === "amanha" || w === "tomorrow") return new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1)
    if ((m = w.match(/^(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?$/))) d = new Date(m[3] ? (m[3].length === 2 ? 2000 + parseInt(m[3]) : parseInt(m[3])) : today.getFullYear(), parseInt(m[2]) - 1, parseInt(m[1]))
    else if ((m = w.match(/^(\d{1,2})\s*(?:de\s+)?([a-z]+)(?:\s+(?:de\s+)?(\d{4}))?$/)) && MONTHS[m[2]] !== undefined) d = new Date(m[3] ? parseInt(m[3]) : today.getFullYear(), MONTHS[m[2]], parseInt(m[1]))
    else if ((m = w.match(/^([a-z]+)\s+(\d{1,2})(?:,?\s+(\d{4}))?$/)) && MONTHS[m[1]] !== undefined) d = new Date(m[3] ? parseInt(m[3]) : today.getFullYear(), MONTHS[m[1]], parseInt(m[2]))
    else if (SPECIAL[w]) d = new Date(today.getFullYear(), SPECIAL[w][0], SPECIAL[w][1])
    if (!d || isNaN(d)) return null
    // Sem ano e já passou: o próximo
    if (!(m && m[3]) && d < today && !/\/\d{2,4}$/.test(w)) d.setFullYear(d.getFullYear() + 1)
    return d
}
function nextWeekday(name, now, strictNext) {
    var wd = WEEKDAYS[plain(name)]
    if (wd === undefined) return null
    var today = startOfDay(now)
    var diff = (wd - today.getDay() + 7) % 7
    if (diff === 0 || strictNext) diff = diff || 7
    return new Date(today.getFullYear(), today.getMonth(), today.getDate() + diff)
}
function daysBetween(a, b) { return Math.round((startOfDay(b) - startOfDay(a)) / 86400000) }
// "dias até 28/11", "days until dec 25", "hoje + 45 dias", "daqui a 3 semanas", "próxima sexta", "dias entre 01/10 e 28/11"
function dates(q, nowMs, locale) {
    var s = plain(q), now = new Date(nowMs), m, d
    var fmt = function (x) { var t = x.toLocaleDateString(locale, PT ? "dddd, d 'de' MMMM 'de' yyyy" : "dddd, MMMM d, yyyy"); return t.charAt(0).toUpperCase() + t.slice(1) }
    var plural = function (n, a, b) { return T(Math.abs(n) === 1 ? a : b) }
    if ((m = s.match(/^(?:quantos\s+)?(?:dias\s+(?:ate|para|falta(?:m)?\s+para)|quanto\s+falta\s+(?:para|pra)|days\s+(?:until|till|to))\s+(.+)$/))) {
        d = parseDate(m[1], now) || nextWeekday(m[1], now)
        if (!d) return []
        var n = daysBetween(now, d)
        var wk = Math.floor(n / 7), rest = n % 7
        return [{ kind: "date", title: n + " " + plural(n, "dia", "dias"), glyph: "󰃭",
                  sub: fmt(d) + (n >= 7 ? "  ·  " + wk + " " + plural(wk, "semana", "semanas") + (rest ? " " + T("e") + " " + rest + " " + plural(rest, "dia", "dias") : "") : ""), value: String(n) }]
    }
    if ((m = s.match(/^(?:dias\s+entre|days\s+between)\s+(.+?)\s+(?:e|and)\s+(.+)$/))) {
        var a = parseDate(m[1], now), b = parseDate(m[2], now)
        if (!a || !b) return []
        if (!/\d{4}/.test(m[2]) && b < a) b.setFullYear(b.getFullYear() + 1)
        var k = daysBetween(a, b)
        return [{ kind: "date", title: k + " " + plural(k, "dia", "dias"), glyph: "󰃭", sub: fmt(a) + " → " + fmt(b), value: String(k) }]
    }
    if ((m = s.match(/^(?:(hoje|today|amanha|tomorrow|[\d\/]+)\s*([+-])\s*|daqui\s+a\s+|in\s+)(\d+)\s*(dias?|days?|semanas?|weeks?|mes(?:es)?|months?|anos?|years?)$/))) {
        var base = m[1] ? parseDate(m[1], now) : startOfDay(now)
        if (!base) return []
        var n2 = parseInt(m[3]) * (m[2] === "-" ? -1 : 1), u = m[4]
        d = new Date(base)
        if (/^(dia|day)/.test(u)) d.setDate(d.getDate() + n2)
        else if (/^(semana|week)/.test(u)) d.setDate(d.getDate() + 7 * n2)
        else if (/^(mes|month)/.test(u)) d.setMonth(d.getMonth() + n2)
        else d.setFullYear(d.getFullYear() + n2)
        return [{ kind: "date", title: fmt(d), glyph: "󰃭", sub: daysBetween(now, d) + " " + T("dias a partir de hoje"), value: d.toLocaleDateString(locale, "dd/MM/yyyy") }]
    }
    if ((m = s.match(/^(?:(proxima|proximo|next)\s+)?(domingo|segunda|terca|quarta|quinta|sexta|sabado|sunday|monday|tuesday|wednesday|thursday|friday|saturday)(?:-feira)?$/)) && m[1]) {
        d = nextWeekday(m[2], now, true)
        var n3 = daysBetween(now, d)
        return [{ kind: "date", title: fmt(d), glyph: "󰃭", sub: T("daqui a") + " " + n3 + " " + plural(n3, "dia", "dias"), value: d.toLocaleDateString(locale, "dd/MM/yyyy") }]
    }
    return []
}

// ===================================================================== Atalhos da web
var WEB = [
    { k: "g", title: "Google", url: "https://www.google.com/search?q=" },
    { k: "yt", title: "YouTube", url: "https://www.youtube.com/results?search_query=" },
    { k: "wiki", title: "Wikipédia", url: "https://pt.wikipedia.org/w/index.php?search=" },
    { k: "wen", title: "Wikipedia (English)", url: "https://en.wikipedia.org/w/index.php?search=" },
    { k: "gh", title: "GitHub", url: "https://github.com/search?q=" },
    { k: "maps", title: "Google Maps", url: "https://www.google.com/maps/search/" },
    { k: "img", title: "Imagens do Google", url: "https://www.google.com/search?tbm=isch&q=" },
    { k: "tr", title: "Traduzir (Google Tradutor)", url: "https://translate.google.com/?sl=auto&tl=pt&op=translate&text=" },
    { k: "en", title: "Traduzir para o inglês", url: "https://translate.google.com/?sl=auto&tl=en&op=translate&text=" },
    { k: "dic", title: "Dicionário (Cambridge)", url: "https://dictionary.cambridge.org/dictionary/english/" },
    { k: "aur", title: "AUR (pacotes)", url: "https://aur.archlinux.org/packages?K=" }
]
function web(q) {
    var m = q.match(/^\s*(\S+)\s+(.+)$/)
    if (!m) return []
    var key = m[1].toLowerCase(), text = m[2].trim()
    for (var i = 0; i < WEB.length; i++) {
        if (WEB[i].k === key) return [{ kind: "web", title: T(WEB[i].title) + ": " + text, glyph: "󰖟", sub: T("Enter abre no navegador"),
                                         url: WEB[i].url + encodeURIComponent(key === "dic" ? text.toLowerCase().replace(/\s+/g, "-") : text) }]
    }
    return []
}

// ===================================================================== Emojis em português
var EMOJI_PT = {
    fogo: "fire", coracao: "red heart", amor: "red heart", risada: "joy", rindo: "joy", feliz: "smil", sorriso: "smil", triste: "sad", chorando: "cry",
    festa: "party", parabens: "party", joinha: "thumbs up", ok: "ok", palmas: "clap", estrela: "star", brilho: "sparkles", livro: "book",
    lapis: "pencil", escola: "school", professor: "teacher", aluno: "student", certo: "check", errado: "cross mark", alerta: "warning",
    dinheiro: "money", relogio: "clock", sol: "sun", chuva: "rain", cafe: "coffee", pizza: "pizza", bolo: "cake", presente: "gift",
    musica: "music", cachorro: "dog", gato: "cat", flor: "flower", foguete: "rocket", ideia: "bulb", pensando: "thinking", olhos: "eyes",
    raiva: "angry", medo: "fear", beijo: "kiss", bandeira: "flag", brasil: "brazil", maos: "hands", oracao: "pray", forca: "muscle",
    computador: "computer", telefone: "phone", casa: "house", carro: "car", aviao: "airplane", trofeu: "trophy", medalha: "medal", "100": "hundred"
}
function emoji(q, list) {
    var m = plain(q).match(/^(?:emoji|emojis)\s+(.+)$/)
    if (!m || !list || !list.length) return []
    var w = m[1], en = EMOJI_PT[w] || w
    var exact = [], word = [], part = []
    var re = new RegExp("\\b" + en.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"))
    for (var i = 0; i < list.length; i++) {
        var n = list[i].n
        if (n === en) exact.push(list[i])
        else if (re.test(n)) word.push(list[i])
        else if (n.indexOf(en) >= 0) part.push(list[i])
    }
    var out = exact.concat(word, part).slice(0, 8)
    return out.map(function (x) { return { kind: "emoji", title: x.e + "  " + x.n, glyph: "󰞅", sub: T("Enter digita no app aberto (e copia)"), value: x.e } })
}

// ===================================================================== Ajuda ("?")
var HELP = [
    { t: "Calculadora", g: "󰃬", k: "conta calcular math", ex: ["(12*8) + 15", "15% de 200", "raiz de 2", "5!"] },
    { t: "Moedas", g: "󰁰", k: "dinheiro cambio dolar euro currency money", ex: ["100 usd", "50 euros em reais", "R$ 200 em dólar"] },
    { t: "Unidades", g: "󰕒", k: "converter medidas units", ex: ["5 km em mi", "72f", "5'11\" em cm", "2 xícaras em ml", "100 km/h em mph"] },
    { t: "Fusos horários", g: "󰥔", k: "hora horario fuso time zone", ex: ["hora em lisboa", "hora", "15h de londres no brasil", "3pm cet to pst"] },
    { t: "Datas", g: "󰃭", k: "data dias prazo date", ex: ["dias até 28/11", "hoje + 45 dias", "próxima sexta", "dias entre 01/10 e 28/11"] },
    { t: "Janelas abertas", g: "󰖯", k: "janela window trocar alternar", ex: ["w ", "w chrome"] },
    { t: "Atalhos da web", g: "󰖟", k: "web google youtube wiki buscar", ex: ["yt present perfect", "wiki machado de assis", "tr how are you", "dic awkward", "maps padaria"] },
    { t: "Emojis", g: "󰞅", k: "emoji carinha", ex: ["emoji fogo", "emoji festa", "emoji joinha"] },
    { t: "Fechar programa", g: "󰅙", k: "kill matar fechar travado processo", ex: ["fechar ", "fechar chrome"] },
    { t: "Lembretes", g: "󰀠", k: "lembrar lembrete alarme reminder", ex: ["lembrar em 20 min de ligar para o Leo", "lembretes"] },
    { t: "Textos rápidos", g: "󰅌", k: "snippet texto email", ex: [":"] },
    { t: "Arquivos e conteúdo", g: "󰈔", k: "arquivo pdf documento buscar dentro", ex: ["present perfect", "contrato"] }
]
function help(q) {
    var s = plain(q).replace(/^\?\s*/, "")
    var topics = s ? HELP.filter(function (h) { return plain(h.t).indexOf(s) >= 0 || plain(T(h.t)).indexOf(s) >= 0 || h.k.indexOf(s) >= 0 }) : HELP
    var out = []
    for (var i = 0; i < topics.length; i++) {
        var h = topics[i]
        out.push({ kind: "help", title: T(h.t), glyph: h.g, sub: h.ex.join("  ·  "), fill: h.ex[0] })
        if (s) for (var j = 0; j < h.ex.length; j++) out.push({ kind: "help", title: "   " + h.ex[j], glyph: "󰁔", sub: T("Enter experimenta"), fill: h.ex[j] })
    }
    return out
}

// Palavras das ações dos apps ("Nova janela anônima" → "new incognito window")
var ACTION_WORDS = { nova: "new", novo: "new", janela: "window", anonima: "incognito", anonimo: "incognito", privada: "private", aba: "tab",
                     guia: "tab", perfil: "profile", configuracoes: "settings", preferencias: "preferences", compor: "compose", mensagem: "message" }
function actionMatch(name, rest) {
    var n = plain(name)
    var words = plain(rest).split(/\s+/).filter(function (w) { return w })
    for (var i = 0; i < words.length; i++) {
        var w = words[i], en = ACTION_WORDS[w]
        if (n.indexOf(w) < 0 && !(en && n.indexOf(en) >= 0)) return false
    }
    return words.length > 0
}
