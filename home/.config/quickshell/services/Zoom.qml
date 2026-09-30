// Lupa: aproxima a tela em volta do cursor (zoom do próprio Hyprland), para
// mostrar um detalhe numa aula. SUPER + Z liga/desliga, SUPER + = e SUPER + -
// ajustam. A ilha mostra o aumento enquanto está ligada.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property real factor: 1.0
    property real last: 2.0              // aumento usado da última vez
    readonly property bool active: factor > 1.0

    function set(f) {
        f = Math.round(Math.max(1, Math.min(6, f)) * 4) / 4
        factor = f
        if (f > 1) last = f
        Quickshell.execDetached(["hyprctl", "dispatch",
            `(function() hl.config({ cursor = { zoom_factor = ${f} } }) return hl.dsp.exec_cmd("true") end)()`])
    }
    function toggle() { set(active ? 1 : last) }
    function zoomIn() { set((active ? factor : 1) + 0.5) }
    function zoomOut() { set(factor - 0.5) }

    IpcHandler {
        target: "zoom"
        function toggle(): void { root.toggle() }
        function zoomIn(): void { root.zoomIn() }
        function zoomOut(): void { root.zoomOut() }
        function off(): void { root.set(1) }
    }
}
