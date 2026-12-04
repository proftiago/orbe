// Acabamento de "vidro líquido" (estilo Vidro, parecido com o iOS) por cima de
// uma superfície translúcida: brilho suave no topo e uma borda de luz que
// nasce forte no canto de cima à esquerda (e um pouco no de baixo à direita)
// e some no meio, como o reflexo de uma luz no vidro. Só aparece no estilo Vidro.
// O desfoque do que está atrás vem do Hyprland (layer_rule blur-orbe-panels).
//   GlassRim { anchors.fill: parent; radius: parent.radius }
import QtQuick
import "../services"

Item {
    id: g
    property real radius: 0
    property real strength: 1            // 0..1: menos brilho em superfícies pequenas
    visible: ShellState.style === "glass"
    enabled: false                       // não pega cliques

    // Brilho no topo (luz batendo no vidro)
    Rectangle {
        anchors.fill: parent
        radius: g.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.10 * g.strength) }
            GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.025 * g.strength) }
            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
        }
    }

    // Borda de luz: traço fino com degradê diagonal (forte no canto de cima à
    // esquerda, some no meio, volta um pouco no de baixo à direita)
    Canvas {
        id: rim
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections { target: g; function onRadiusChanged() { rim.requestPaint() } function onStrengthChanged() { rim.requestPaint() } }
        onPaint: {
            const c = getContext("2d")
            c.reset()
            const w = width, h = height, lw = 1.3, k = g.strength
            if (w < 4 || h < 4) return
            const r = Math.max(0, Math.min(g.radius, w / 2, h / 2) - lw / 2)
            const gr = c.createLinearGradient(0, 0, w, h)
            gr.addColorStop(0.0,  Qt.rgba(1, 1, 1, 0.85 * k))
            gr.addColorStop(0.22, Qt.rgba(1, 1, 1, 0.22 * k))
            gr.addColorStop(0.55, Qt.rgba(1, 1, 1, 0.07 * k))
            gr.addColorStop(1.0,  Qt.rgba(1, 1, 1, 0.38 * k))
            c.strokeStyle = gr
            c.lineWidth = lw
            const x = lw / 2, y = lw / 2, ww = w - lw, hh = h - lw
            c.beginPath()
            c.moveTo(x + r, y)
            c.arcTo(x + ww, y, x + ww, y + hh, r)
            c.arcTo(x + ww, y + hh, x, y + hh, r)
            c.arcTo(x, y + hh, x, y, r)
            c.arcTo(x, y, x + ww, y, r)
            c.closePath()
            c.stroke()
        }
    }
}
