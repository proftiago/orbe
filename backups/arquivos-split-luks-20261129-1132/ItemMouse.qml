// Clique, clique duplo, clique direito e arraste de um item (comum a todas
// as visualizações). Arrastar leva a seleção para uma pasta ou para a barra
// lateral (Ctrl: copia em vez de mover).
import QtQuick

MouseArea {
    id: ma
    property var e
    property var fm
    property var menu
    property var root                     // FilesWindow (para posições e o "fantasma" do arraste)
    property bool openOnClick: false      // colunas: clicar numa pasta já entra nela
    signal activated()
    property var renameZone: m => false   // só renomeia se o clique foi no nome (cada visualização diz onde é)
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: Qt.PointingHandCursor

    property bool dragging: false
    property point pressPos
    drag.threshold: 8
    preventStealing: true                 // senão a lista rola em vez de arrastar os arquivos

    onPressed: m => {
        root.forceActiveFocus()
        pressPos = Qt.point(m.x, m.y)
        wasSel = fm.isSel(e) && fm.selectedList.length === 1
        // Como no Finder: apertar num item fora da seleção já o seleciona
        if (m.button === Qt.LeftButton && !fm.isSel(e) && !(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)))
            fm.clickItem(e, 0)
    }
    onClicked: m => {
        if (dragging) return
        if (m.button === Qt.RightButton) { fm.contextSelect(e); menu.openAt(e, mapToItem(root, m.x, m.y)); return }
        if (m.button === Qt.MiddleButton) { if (e.dir) fm.newTab(e.path); return }
        fm.clickItem(e, m.modifiers)
        if (wasSel && m.button === Qt.LeftButton && !m.modifiers && renameZone(m)) renameTimer.restart()
        if (openOnClick && e.dir && !(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) fm.openItem(e)
        activated()
    }
    onDoubleClicked: m => { if (m.button === Qt.LeftButton) { renameTimer.stop(); fm.openItem(e) } }
    // Clicar de novo no nome de um item já selecionado (e esperar) renomeia, como no Finder
    property bool wasSel: false
    Timer { id: renameTimer; interval: 700; onTriggered: if (ma.fm.selectedList.length === 1 && ma.fm.isSel(ma.e)) ma.fm.startRename(ma.e) }

    // Arraste: move o "fantasma" (FilesWindow.ghost) e solta nas DropArea
    onPositionChanged: m => {
        if (!pressed || fm.listing.trash || !(m.buttons & Qt.LeftButton)) return
        const dx = m.x - pressPos.x, dy = m.y - pressPos.y
        if (!dragging && Math.abs(dx) + Math.abs(dy) > 10) {
            dragging = true
            if (!fm.isSel(e)) fm.clickItem(e, Qt.ControlModifier)   // Ctrl+arrastar um item de fora: entra junto
            root.beginDrag()
        }
        if (dragging) {
            const p = mapToItem(root, m.x, m.y)
            root.ghost.x = p.x - root.ghost.width / 2
            root.ghost.y = p.y - root.ghost.height / 2
        }
    }
    onReleased: m => {
        if (!dragging) return
        dragging = false
        root.endDrag(m.modifiers)
    }
    onCanceled: { dragging = false }   // a pasta abriu sozinha durante o arraste: a janela termina o arraste
}
