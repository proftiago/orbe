// Preferência do efeito profundidade da tela de bloqueio. (Antes também
// baixava um wallpaper novo do Wallhaven por dia; isso foi removido.)
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property bool daily: false
    property bool depth: true         // efeito profundidade na tela de bloqueio
    property string lastDaily: ""

    FileView {
        id: prefFile
        path: Quickshell.statePath("wallday.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try {
            const p = JSON.parse(prefFile.text() || "{}")
            if (p.depth !== undefined) depth = p.depth
            lastDaily = p.lastDaily ?? ""
        } catch (e) {}
    }
    function save() { prefFile.setText(JSON.stringify({ daily: false, depth: depth, lastDaily: lastDaily })) }
    function setDepth(on) { depth = on; save() }

    // O "wallpaper do dia" foi tirado do sistema (2026-11-16, pedido do usuário):
    // nada mais é baixado sozinho. `daily` fica sempre falso para quem ainda lê.
}
