// Ícone estilo Face ID: quatro cantos + rosto. Em "success" vira um ✓.
import QtQuick

Canvas {
    id: icon
    property string mode: "idle"     // idle | scanning | failed | success
    property color tint: "#ffffff"
    property real lineWidth: Math.max(2, width / 20)

    onModeChanged: requestPaint()
    onTintChanged: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.strokeStyle = tint
        ctx.lineWidth = lineWidth
        ctx.lineCap = "round"
        ctx.lineJoin = "round"
        const i = lineWidth / 2 + 0.5, w = width - i, h = height - i
        const k = width * 0.28, r = width * 0.14
        ctx.beginPath()
        if (mode === "success") {
            ctx.moveTo(width * 0.24, height * 0.52)
            ctx.lineTo(width * 0.43, height * 0.70)
            ctx.lineTo(width * 0.78, height * 0.32)
            ctx.stroke()
            return
        }
        // cantos
        ctx.moveTo(i, k); ctx.lineTo(i, r); ctx.quadraticCurveTo(i, i, r, i); ctx.lineTo(k, i)
        ctx.moveTo(width - k, i); ctx.lineTo(w - r + i, i); ctx.quadraticCurveTo(w, i, w, r); ctx.lineTo(w, k)
        ctx.moveTo(w, height - k); ctx.lineTo(w, h - r + i); ctx.quadraticCurveTo(w, h, w - r + i, h); ctx.lineTo(width - k, h)
        ctx.moveTo(k, h); ctx.lineTo(r, h); ctx.quadraticCurveTo(i, h, i, h - r + i); ctx.lineTo(i, height - k)
        // olhos
        ctx.moveTo(width * 0.36, height * 0.35); ctx.lineTo(width * 0.36, height * 0.43)
        ctx.moveTo(width * 0.64, height * 0.35); ctx.lineTo(width * 0.64, height * 0.43)
        // nariz
        ctx.moveTo(width * 0.51, height * 0.35); ctx.lineTo(width * 0.51, height * 0.56); ctx.lineTo(width * 0.46, height * 0.56)
        // boca
        ctx.moveTo(width * 0.35, height * 0.68); ctx.quadraticCurveTo(width * 0.5, height * 0.78, width * 0.65, height * 0.68)
        ctx.stroke()
    }
}
