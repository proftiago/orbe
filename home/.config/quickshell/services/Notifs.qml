// Servidor de notificações + histórico. Cada notificação vira um balão
// (Notifications/) e fica guardada para a central (bar/NotificationCenter)
// até ser apagada. Esconder o balão não apaga do histórico.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

Singleton {
    id: root

    readonly property int maxPopups: 5
    readonly property int maxHistory: 50

    readonly property var list: server.trackedNotifications
    readonly property int count: list.values.length

    // Balões já escondidos (id → true) e hora de chegada (id → ms)
    property var hidden: ({})
    property var times: ({})

    function hidePopup(n) {
        if (!n || hidden[n.id]) return
        const h = Object.assign({}, hidden); h[n.id] = true; hidden = h
    }
    function dismiss(n) { n?.dismiss() }
    function clearAll() { for (const n of list.values.slice()) n.dismiss() }

    // `qs ipc call notifs clear` apaga todas
    IpcHandler {
        target: "notifs"
        function clear(): void { root.clearAll() }
    }

    NotificationServer {
        id: server
        keepOnReload: false
        bodySupported: true
        bodyMarkupSupported: true
        imageSupported: true
        actionsSupported: true

        onNotification: n => {
            n.tracked = true
            const t = Object.assign({}, root.times); t[n.id] = Date.now(); root.times = t

            // Não perturbe: vai direto para a central (menos as críticas)
            if (ShellState.dnd && n.urgency !== NotificationUrgency.Critical) root.hidePopup(n)
            // A ilha "respira" e mostra o app
            else {
                if (n.urgency !== NotificationUrgency.Low) Island.play("message")
                Island.show("notif", { app: n.appName || I18n.t("Notificação"), icon: n.appIcon || n.image, summary: n.summary }, 3000)
            }

            // No máximo `maxPopups` balões: esconde os mais antigos
            const showing = root.list.values.filter(x => !root.hidden[x.id])
            for (let i = 0; i < showing.length - root.maxPopups; i++) root.hidePopup(showing[i])

            // Histórico limitado: apaga os mais antigos
            const all = root.list.values
            for (let i = 0; i < all.length - root.maxHistory; i++) all[i].dismiss()
        }
    }
}
