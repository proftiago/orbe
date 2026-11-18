// Relógio estiloso da área de trabalho (no espírito do Rainmeter), com cinco
// visuais: Empilhado, Analógico, Anéis, Por extenso e Elegante. O estilo é
// escolhido no modo edição dos widgets (setinhas embaixo do relógio) e fica
// salvo no layout (desktop-widgets.json › relogio.style).
import QtQuick
import QtQuick.Effects
import "../services"

Item {
    id: sc
    property string style: "stack"
    property bool live: true                  // só atualiza com a área de trabalho à vista
    readonly property real k: width / 400

    property date now: new Date()
    Timer {
        interval: 1000; repeat: true; triggeredOnStart: true
        running: sc.live && sc.visible
        onTriggered: sc.now = new Date()
    }

    readonly property color fg: "#ffffff"
    readonly property color dim: "#b8ffffff"
    readonly property color faint: "#2effffff"
    readonly property color acc: ShellState.accent
    readonly property int hh: now.getHours()
    readonly property int mm: now.getMinutes()
    readonly property int ss: now.getSeconds()
    function two(n) { return String(n).padStart(2, "0") }
    readonly property string hStr: ShellState.clock24 ? two(hh) : String((hh % 12) || 12)
    readonly property string mStr: two(mm)
    readonly property bool pt: I18n.locale.name.startsWith("pt")
    function cap(t) { return t.charAt(0).toUpperCase() + t.slice(1) }
    readonly property string dayName: cap(now.toLocaleDateString(I18n.locale, "dddd"))
    readonly property string dateLong: now.toLocaleDateString(I18n.locale, pt ? "d 'de' MMMM" : "MMMM d")

    implicitHeight: loader.item ? loader.item.implicitHeight : 120

    // Sombra suave: lê bem em qualquer papel de parede
    layer.enabled: true
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: "#a0000000"
        shadowBlur: 0.7
        shadowVerticalOffset: 2
    }

    Loader {
        id: loader
        width: parent.width
        sourceComponent: ({ stack: stackC, analog: analogC, rings: ringsC, words: wordsC, line: lineC })[sc.style] ?? stackC
    }

    // ---------- 1. Empilhado: hora pesada, minutos finos ----------
    Component {
        id: stackC
        Column {
            width: sc.width
            Text {
                text: sc.dayName.toUpperCase()
                color: sc.acc
                font.family: "Montserrat"; font.weight: Font.DemiBold
                font.pixelSize: Math.round(15 * sc.k); font.letterSpacing: 7 * sc.k
                leftPadding: 6 * sc.k
            }
            Column {
            spacing: -52 * sc.k
            Text {
                text: sc.hStr
                color: sc.fg
                font.family: "Montserrat"; font.weight: Font.Black
                font.pixelSize: Math.round(150 * sc.k)
                lineHeightMode: Text.FixedHeight; lineHeight: 118 * sc.k
            }
            Text {
                text: sc.mStr
                color: sc.fg
                font.family: "Montserrat"; font.weight: Font.Thin
                font.pixelSize: Math.round(150 * sc.k)
                lineHeightMode: Text.FixedHeight; lineHeight: 128 * sc.k
            }
            }
            Row {
                spacing: 10 * sc.k
                leftPadding: 6 * sc.k
                Rectangle { width: 28 * sc.k; height: 2 * sc.k; radius: height / 2; color: sc.acc; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: sc.dateLong
                    color: sc.dim
                    font.family: "Montserrat"; font.weight: Font.Medium
                    font.pixelSize: Math.round(16 * sc.k); font.letterSpacing: 1.5 * sc.k
                }
            }
        }
    }

    // ---------- 2. Analógico minimalista ----------
    Component {
        id: analogC
        Column {
            width: sc.width
            spacing: 14 * sc.k
            Canvas {
                id: dial
                anchors.horizontalCenter: parent.horizontalCenter
                width: sc.width * 0.82; height: width
                renderStrategy: Canvas.Cooperative
                Connections { target: sc; function onNowChanged() { dial.requestPaint() } }
                onPaint: {
                    const c = getContext("2d"), r = width / 2, k = sc.k
                    c.reset()
                    c.translate(r, r)
                    // Aro
                    c.beginPath(); c.arc(0, 0, r - 2 * k, 0, Math.PI * 2)
                    c.strokeStyle = "rgba(255,255,255,0.22)"; c.lineWidth = 2 * k; c.stroke()
                    // Marcas: horas maiores, minutos pontinhos
                    for (let i = 0; i < 60; i++) {
                        const a = i * Math.PI / 30, big = i % 5 === 0
                        const r1 = r - (big ? 22 : 14) * k, r2 = r - 10 * k
                        c.beginPath()
                        c.moveTo(Math.sin(a) * r1, -Math.cos(a) * r1)
                        c.lineTo(Math.sin(a) * r2, -Math.cos(a) * r2)
                        c.strokeStyle = big ? "rgba(255,255,255,0.9)" : "rgba(255,255,255,0.28)"
                        c.lineWidth = (big ? 3 : 1.5) * k; c.lineCap = "round"; c.stroke()
                    }
                    const h = sc.hh % 12, m = sc.mm, s = sc.ss
                    function hand(angle, len, tail, w, color) {
                        c.beginPath()
                        c.moveTo(-Math.sin(angle) * tail, Math.cos(angle) * tail)
                        c.lineTo(Math.sin(angle) * len, -Math.cos(angle) * len)
                        c.strokeStyle = color; c.lineWidth = w; c.lineCap = "round"; c.stroke()
                    }
                    hand((h + m / 60) * Math.PI / 6, r * 0.5, 0, 8 * k, "#ffffff")
                    hand((m + s / 60) * Math.PI / 30, r * 0.74, 0, 5 * k, "#ffffff")
                    hand(s * Math.PI / 30, r * 0.82, r * 0.16, 2 * k, sc.acc.toString())
                    c.beginPath(); c.arc(0, 0, 7 * k, 0, Math.PI * 2); c.fillStyle = sc.acc.toString(); c.fill()
                    c.beginPath(); c.arc(0, 0, 3 * k, 0, Math.PI * 2); c.fillStyle = "#ffffff"; c.fill()
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: sc.dayName + " · " + sc.dateLong
                color: sc.dim
                font.family: "Montserrat"; font.weight: Font.Medium
                font.pixelSize: Math.round(16 * sc.k); font.letterSpacing: 1 * sc.k
            }
        }
    }

    // ---------- 3. Anéis: horas, minutos e segundos enchendo ----------
    Component {
        id: ringsC
        Item {
            width: sc.width
            implicitHeight: rings.height
            Canvas {
                id: rings
                anchors.horizontalCenter: parent.horizontalCenter
                width: sc.width * 0.86; height: width
                renderStrategy: Canvas.Cooperative
                Connections { target: sc; function onNowChanged() { rings.requestPaint() } }
                onPaint: {
                    const c = getContext("2d"), r = width / 2, k = sc.k, lw = 11 * k
                    c.reset()
                    c.translate(r, r)
                    const parts = [
                        [sc.ss / 60, sc.acc.toString(), r - lw],
                        [(sc.mm + sc.ss / 60) / 60, "rgba(255,255,255,0.95)", r - lw * 2.7],
                        [((sc.hh % 12) + sc.mm / 60) / 12, "rgba(255,255,255,0.55)", r - lw * 4.4]
                    ]
                    for (const [f, color, rr] of parts) {
                        c.beginPath(); c.arc(0, 0, rr, 0, Math.PI * 2)
                        c.strokeStyle = "rgba(255,255,255,0.10)"; c.lineWidth = lw; c.stroke()
                        if (f <= 0) continue
                        c.beginPath(); c.arc(0, 0, rr, -Math.PI / 2, -Math.PI / 2 + f * Math.PI * 2)
                        c.strokeStyle = color; c.lineWidth = lw; c.lineCap = "round"; c.stroke()
                    }
                }
            }
            Column {
                anchors.centerIn: rings
                spacing: 2 * sc.k
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: sc.hStr + ":" + sc.mStr
                    color: sc.fg
                    font.family: "Montserrat"; font.weight: Font.Light
                    font.pixelSize: Math.round(60 * sc.k)
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: sc.dayName.toUpperCase()
                    color: sc.dim
                    font.family: "Montserrat"; font.weight: Font.DemiBold
                    font.pixelSize: Math.round(12 * sc.k); font.letterSpacing: 4 * sc.k
                }
            }
        }
    }

    // ---------- 4. Por extenso: "são dez e quinze da noite" ----------
    readonly property var phrase: {
        const nomes = ["", "uma", "duas", "três", "quatro", "cinco", "seis", "sete", "oito", "nove", "dez", "onze", "doze"]
        const mins = { 5: "cinco", 10: "dez", 15: "quinze", 20: "vinte", 25: "vinte e cinco", 30: "meia" }
        let m = Math.round(mm / 5) * 5, h = hh
        if (m === 60) { m = 0; h = (h + 1) % 24 }
        let para = false
        if (m > 30) { para = true; m = 60 - m; h = (h + 1) % 24 }
        const especial = h === 0 ? "meia-noite" : h === 12 ? "meio-dia" : ""
        const hora = especial || nomes[h % 12 || 12]
        let main
        if (m === 0) main = especial ? hora : hora + " em ponto"
        else if (para) main = mins[m] + (h === 0 ? " para a " : h === 12 ? " para o " : (h % 12 === 1 ? " para a " : " para as ")) + hora
        else main = hora + " e " + mins[m]
        const plural = !especial && (h % 12 || 12) !== 1
        const lead = para || plural ? "são" : "é"
        const periodo = especial ? "" : h < 5 ? "da madrugada" : h < 12 ? "da manhã" : h < 18 ? "da tarde" : "da noite"
        return { lead: lead, main: main, periodo: periodo }
    }
    Component {
        id: wordsC
        Column {
            width: sc.width
            spacing: 2 * sc.k
            Text {
                text: sc.phrase.lead
                color: sc.dim
                font.family: "Playfair Display"; font.italic: true
                font.pixelSize: Math.round(26 * sc.k)
            }
            Text {
                width: sc.width
                text: sc.phrase.main
                wrapMode: Text.WordWrap
                color: sc.fg
                font.family: "Playfair Display"; font.weight: Font.Bold
                font.pixelSize: Math.round(54 * sc.k)
                lineHeight: 0.92
            }
            Text {
                visible: sc.phrase.periodo !== ""
                text: sc.phrase.periodo
                color: sc.acc
                font.family: "Playfair Display"; font.italic: true
                font.pixelSize: Math.round(30 * sc.k)
            }
            Text {
                topPadding: 10 * sc.k
                text: (sc.dayName + ", " + sc.dateLong).toUpperCase()
                color: sc.dim
                font.family: "Montserrat"; font.weight: Font.Medium
                font.pixelSize: Math.round(12 * sc.k); font.letterSpacing: 3 * sc.k
            }
        }
    }

    // ---------- 5. Elegante: dia espaçado, data e hora ----------
    Component {
        id: lineC
        Column {
            width: sc.width
            spacing: 6 * sc.k
            Text {
                width: sc.width
                horizontalAlignment: Text.AlignHCenter
                text: sc.dayName.toUpperCase()
                color: sc.fg
                font.family: "Montserrat"; font.weight: Font.ExtraLight
                font.pixelSize: Math.round(Math.min(56, 560 / Math.max(6, sc.dayName.length)) * sc.k)
                font.letterSpacing: 9 * sc.k
            }
            Text {
                width: sc.width
                horizontalAlignment: Text.AlignHCenter
                text: sc.dateLong.toUpperCase()
                color: sc.dim
                font.family: "Montserrat"; font.weight: Font.Medium
                font.pixelSize: Math.round(14 * sc.k); font.letterSpacing: 5 * sc.k
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14 * sc.k
                topPadding: 4 * sc.k
                Rectangle { width: 36 * sc.k; height: 1.5 * sc.k; color: sc.acc; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: sc.hStr + ":" + sc.mStr
                    color: sc.acc
                    font.family: "Montserrat"; font.weight: Font.Medium
                    font.pixelSize: Math.round(22 * sc.k); font.letterSpacing: 3 * sc.k
                }
                Rectangle { width: 36 * sc.k; height: 1.5 * sc.k; color: sc.acc; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
