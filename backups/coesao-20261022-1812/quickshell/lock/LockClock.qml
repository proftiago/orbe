// Data e hora da tela de bloqueio, com as escolhas de LockLook (fonte, tamanho,
// espessura, hora empilhada, data). Também na prévia de Configurações › Tela de
// bloqueio. O greeter (tela de login) tem uma cópia do mesmo desenho.
// Os números são medidos pela própria fonte (sem a sobra que cada fonte reserva
// acima e abaixo), então a hora empilhada fica colada e o tamanho é exato; se
// não couber em maxHeight, o relógio diminui sozinho.
import QtQuick
import "../services"

Column {
    id: c
    required property date now
    required property real screenHeight
    property real maxHeight: Infinity
    readonly property bool alignLeft: LockLook.left
    readonly property string hours: ShellState.clock24 ? now.toLocaleString(I18n.locale, "HH") : String((now.getHours() % 12) || 12)   // 12 h sem AM/PM
    readonly property string minutes: now.toLocaleString(I18n.locale, "mm")

    // Medidas da fonte a 100 px: altura dos números e onde começam acima da linha de base
    FontMetrics { id: fm; font.family: LockLook.font; font.pixelSize: 100; font.weight: LockLook.weight }
    readonly property rect digits: fm.tightBoundingRect("0123456789")
    readonly property real capRatio: Math.max(0.5, digits.height / 100)
    readonly property real dateBlock: LockLook.prefs.date ? dateText.implicitHeight : 0
    readonly property real lines: LockLook.stacked ? 2 : 1
    readonly property real gapRatio: 0.1
    readonly property int px: {
        const want = screenHeight * 0.14 * LockLook.size
        const fit = (maxHeight - dateBlock) / (lines * capRatio + (lines - 1) * gapRatio)
        return Math.max(24, Math.round(Math.min(want, fit)))
    }
    spacing: 0

    Text {
        id: dateText
        visible: LockLook.prefs.date
        anchors.horizontalCenter: c.alignLeft ? undefined : parent.horizontalCenter
        text: {
            const s = c.now.toLocaleDateString(I18n.locale, I18n.isPortuguese ? "dddd, d 'de' MMMM" : "dddd, MMMM d")
            return s.charAt(0).toUpperCase() + s.slice(1)
        }
        font.family: ShellState.uiFont
        font.pixelSize: Math.max(16, Math.round(c.screenHeight * 0.026))
        font.weight: Font.Medium
        color: "#e6ffffff"
        bottomPadding: 12
    }
    Repeater {
        model: LockLook.stacked ? [c.hours, c.minutes] : [c.hours + ":" + c.minutes]
        // Caixa do tamanho exato dos números; o texto sobe para o topo dela
        Item {
            required property string modelData
            required property int index
            anchors.horizontalCenter: c.alignLeft ? undefined : parent.horizontalCenter
            width: t.implicitWidth
            height: c.px * c.capRatio + (index > 0 ? c.px * c.gapRatio : 0)
            Text {
                id: t
                y: (parent.index > 0 ? c.px * c.gapRatio : 0) - c.px / 100 * (fm.ascent + c.digits.y)
                text: parent.modelData
                font.family: LockLook.font
                font.pixelSize: c.px
                font.weight: LockLook.weight
                font.letterSpacing: -2
                color: ShellState.fg
            }
        }
    }
}
