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
    property bool replying: false    // algum balão com o campo de resposta aberto

    // ---------- Grupos por app (pilhas como no iOS) ----------
    function appKey(n) { return String(n?.desktopEntry || n?.appName || "?").toLowerCase() }

    // ---------- Regras por app (Configurações › Apps › Notificações) ----------
    // apps: os que já mandaram notificação { chave: { name, icon } }
    // rules: { chave: "all" (balão e som) | "quiet" (só na central) | "off" (nada) }
    property var apps: ({})
    property var rules: ({})
    FileView {
        id: rulesFile
        path: Quickshell.statePath("notif-apps.json")
        blockLoading: true
        printErrors: false
        onLoaded: { try { const d = JSON.parse(text() || "{}"); root.apps = d.apps ?? {}; root.rules = d.rules ?? {} } catch (e) {} }
    }
    Timer { interval: 3000; running: true; onTriggered: { for (const n of root.list.values) root.remember(n) } }
    function saveRules() { rulesFile.setText(JSON.stringify({ apps: apps, rules: rules })) }
    function ruleOf(key) { return rules[key] ?? "all" }
    function setRule(key, r) { const x = Object.assign({}, rules); if (r === "all") delete x[key]; else x[key] = r; rules = x; saveRules() }
    function remember(n) {
        const k = appKey(n)
        const name = n.appName || k, icon = n.appIcon || ""
        if (apps[k] && apps[k].name === name && apps[k].icon === icon) return
        const a = Object.assign({}, apps); a[k] = { name: name, icon: icon }; apps = a; saveRules()
    }
    // Grupos da central: [{ key, app, items: [mais nova primeiro] }], o mais recente em cima
    readonly property var groups: {
        const map = {}, order = []
        const all = list.values.slice().sort((a, b) => (times[b.id] ?? 0) - (times[a.id] ?? 0) || b.id - a.id)
        for (const n of all) {
            const k = appKey(n)
            if (!map[k]) { map[k] = { key: k, app: n.appName || I18n.t("Notificação"), items: [] }; order.push(map[k]) }
            map[k].items.push(n)
        }
        return order
    }
    // Balões: só o mais novo de cada app aparece; os outros ficam "atrás" dele
    function visiblePopupsOf(n) {
        const k = appKey(n)
        return list.values.filter(x => !hidden[x.id] && appKey(x) === k)
    }
    function behindNewer(n) {
        return visiblePopupsOf(n).some(x => x.id > n.id)
    }
    function hideGroupPopups(n) {
        const h = Object.assign({}, hidden)
        for (const x of visiblePopupsOf(n)) h[x.id] = true
        hidden = h
    }
    function dismissGroup(key) { for (const n of list.values.slice()) if (appKey(n) === key) n.dismiss() }
    function hideAllPopups() { for (const n of list.values) hidePopup(n) }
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
        inlineReplySupported: true      // "Responder…" direto na notificação (quando o app oferece)

        onNotification: n => {
            root.remember(n)
            const rule = root.ruleOf(root.appKey(n))
            if (rule === "off" && n.urgency !== NotificationUrgency.Critical) { n.tracked = false; return }
            n.tracked = true
            const t = Object.assign({}, root.times); t[n.id] = Date.now(); root.times = t

            // Tela compartilhada: nada aparece (nem as críticas), vai quieta para a central
            if (ScreenShare.active) root.hidePopup(n)
            // Não perturbe: vai direto para a central (menos as críticas)
            else if (ShellState.dnd && n.urgency !== NotificationUrgency.Critical) root.hidePopup(n)
            // App em modo silencioso: vai quieto para a central
            else if (rule === "quiet" && n.urgency !== NotificationUrgency.Critical) root.hidePopup(n)
            // A ilha "respira" e mostra o app
            else {
                // Sem o "plim" quando o app pede (suppress-sound; ex.: Conversas com o som desligado)
                if (n.urgency !== NotificationUrgency.Low && !n.hints?.["suppress-sound"]) Island.play("message")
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
