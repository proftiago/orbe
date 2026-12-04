// Pasta como destino de arraste: move a seleção para dentro (Alt/Ctrl: copia,
// Ctrl+Alt: cria atalho). Pergunta antes de substituir algo com o mesmo nome.
import QtQuick

DropArea {
    id: da
    property var e
    property var fm
    property var root
    keys: ["files"]
    enabled: e && e.dir && !fm.isSel(e) && !fm.listing.trash
    readonly property bool over: containsDrag
    // Segurar o arraste em cima da pasta abre ela (como no Finder)
    onEntered: spring.restart()
    onExited: spring.stop()
    Timer { id: spring; interval: 1100; onTriggered: if (da.containsDrag && da.e?.dir) da.fm.navigate(da.e.path) }
    onDropped: d => {
        spring.stop()
        const src = root.dragPaths
        if (!src.length) return
        if (root.ghost.aliasMode) { fm.request("alias", { paths: src, dest: e.path }, () => {}); return }
        fm.transfer(!root.ghost.copyMode, src, e.path)
    }
}
