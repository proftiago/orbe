// Um app do Orbe carregado só quando é aberto (economiza memória). O app fica
// na memória enquanto está aberto e é descarregado 1 minuto depois de fechado.
// Uso (shell.qml): AppSlot { id: x; Monitor {} } e x.get().ipc.toggle()
import QtQuick
import Quickshell

Scope {
    id: slot
    default property Component app
    readonly property var item: loader.item
    function get() { loader.active = true; unload.stop(); return loader.item }

    LazyLoader { id: loader; component: slot.app }
    Connections {
        target: loader.item
        ignoreUnknownSignals: true
        function onShownChanged() { if (loader.item.shown) unload.stop(); else unload.restart() }
    }
    Timer { id: unload; interval: 60000; onTriggered: if (loader.item && !loader.item.shown) loader.active = false }
}
