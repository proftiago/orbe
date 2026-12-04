// Pasta como destino de arraste: move a seleção para dentro (Ctrl: copia)
import QtQuick

DropArea {
    id: da
    property var e
    property var fm
    property var root
    keys: ["files"]
    enabled: e && e.dir && !fm.isSel(e) && !fm.listing.trash
    readonly property bool over: containsDrag
    onDropped: d => {
        const src = fm.selectedList.map(x => x.path)
        if (!src.length) return
        fm.request(root.ghost.copyMode ? "copy" : "move", { sources: src, dest: e.path })
    }
}
