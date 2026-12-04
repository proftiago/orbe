// Seleção por caixa (como no Finder/Windows): arrastar no vazio desenha um
// retângulo e seleciona o que ele toca. Ctrl/Shift somam à seleção que já
// existia. Passou da borda de cima/baixo, a lista rola sozinha.
// Clique simples no vazio limpa a seleção; botão direito abre o menu da pasta.
// Fica atrás dos itens, dentro do conteúdo da lista (coordenadas do conteúdo).
import QtQuick
import "../services"

MouseArea {
    id: rb
    property Flickable view
    property var fm
    property var menu
    property var root
    property var rectOf                    // function(i) → Qt.rect do item i (coordenadas do conteúdo)

    parent: view.contentItem
    width: Math.max(view.width, view.contentWidth)
    height: Math.max(view.height, view.contentHeight + 60)
    z: -1
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    preventStealing: true                  // a lista não rouba o arraste para rolar

    property point start
    property point cur
    property bool active: false
    property var base: ({})
    property point inView                  // ponteiro em coordenadas da lista (para rolar)

    function update() {
        const x1 = Math.min(start.x, cur.x), x2 = Math.max(start.x, cur.x)
        const y1 = Math.min(start.y, cur.y), y2 = Math.max(start.y, cur.y)
        const s = Object.assign({}, base)
        const list = fm.entries
        for (let i = 0; i < list.length; i++) {
            const r = rectOf(i)
            if (r.x < x2 && r.x + r.width > x1 && r.y < y2 && r.y + r.height > y1) s[list[i].path] = true
        }
        fm.selected = s
    }

    onPressed: m => {
        root.forceActiveFocus()
        if (m.button !== Qt.LeftButton) return
        start = Qt.point(m.x, m.y); cur = start; active = false
        base = (m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) ? Object.assign({}, fm.selected) : ({})
    }
    onPositionChanged: m => {
        if (!(m.buttons & Qt.LeftButton)) return
        cur = Qt.point(m.x, Math.max(0, Math.min(height, m.y)))
        if (!active && Math.abs(cur.x - start.x) + Math.abs(cur.y - start.y) > 6) active = true
        if (!active) return
        inView = mapToItem(view, m.x, m.y)
        scroller.running = inView.y < 0 || inView.y > view.height
        update()
    }
    onReleased: { scroller.running = false; Qt.callLater(() => rb.active = false) }
    onCanceled: { scroller.running = false; active = false }
    onClicked: m => {
        if (active) return
        if (m.button === Qt.RightButton) { fm.clearSel(); menu.openAt(null, mapToItem(root, m.x, m.y)); return }
        if (!(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) fm.clearSel()
    }

    // Rola enquanto o ponteiro está fora da lista, levando a caixa junto
    Timer {
        id: scroller
        interval: 16
        repeat: true
        onTriggered: {
            const v = rb.view
            const over = rb.inView.y < 0 ? rb.inView.y : rb.inView.y - v.height
            const maxY = Math.max(0, v.contentHeight - v.height)
            v.contentY = Math.max(0, Math.min(maxY, v.contentY + Math.max(-30, Math.min(30, over * 0.35))))
            const p = rb.mapFromItem(v, rb.inView.x, rb.inView.y)
            rb.cur = Qt.point(p.x, Math.max(0, Math.min(rb.height, p.y)))
            rb.update()
        }
    }

    // A caixa
    Rectangle {
        visible: rb.active
        x: Math.min(rb.start.x, rb.cur.x)
        y: Math.min(rb.start.y, rb.cur.y)
        width: Math.abs(rb.cur.x - rb.start.x)
        height: Math.abs(rb.cur.y - rb.start.y)
        radius: ShellState.rXs
        color: Qt.alpha(ShellState.accent, 0.14)
        border.color: Qt.alpha(ShellState.accent, 0.7)
        border.width: 1
    }
}
