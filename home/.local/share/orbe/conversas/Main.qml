// Orbe Conversas: abas no topo com os serviços (ícone do site, nome e bolinha com
// as não lidas) e o serviço escolhido embaixo. Arraste uma aba para mudar a ordem;
// duplo clique no nome para renomear. Todos ficam
// abertos por baixo (notificações e contadores continuam chegando), cada um com
// a sua sessão. Clique direito num serviço: recarregar, silenciar, renomear,
// mover, remover, ligar/desligar o som. "♪" embaixo: som de todos os serviços.
// "+": adicionar do catálogo ou qualquer site.
// Atalhos: Ctrl+1…9 escolhe · Ctrl+Tab próximo · Ctrl+R recarrega · Ctrl+N adiciona
import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import QtQuick.Window
import QtWebEngine

Window {
    id: win
    width: 1180
    height: 780
    minimumWidth: 640
    minimumHeight: 420
    visible: !startHidden
    readonly property int totalUnread: {
        let n = 0
        for (const sv of services) if (!sv.muted) n += unread[sv.id] ?? 0
        return n
    }
    title: (totalUnread > 0 ? "(" + totalUnread + ") " : "") + (backend.pt ? "Orbe Conversas" : "Orbe Messages")
    readonly property var t: backend.theme
    // vidro fosco: fundo translúcido; o Hyprland desfoca o que está atrás (regra vidro-fosco-apps)
    color: Qt.alpha(t.bg, 0.42)

    property int current: 0
    readonly property var services: backend.services
    property var unread: ({})          // id -> número
    property string menuFor: ""        // serviço com o menu aberto
    property real menuX: 0
    property real menuY: 0
    property bool adding: false
    property string editingTab: ""     // aba com o nome sendo editado
    property string confirmRemove: ""
    property string tipText: ""        // dica da aba sob o mouse
    property real tipX: 0

    function tr(pt, en) { return backend.pt ? pt : en }

    // ---- Para onde vai uma janela nova ----
    // Login (Google, Microsoft…) e popups de "entrar com…": janelinha dentro do app,
    // na mesma sessão. Mesmo site do serviço: no próprio serviço. O resto: navegador.
    readonly property var authHosts: ["accounts.google.com", "accounts.youtube.com", "login.microsoftonline.com", "login.live.com",
        "login.microsoft.com", "appleid.apple.com", "www.facebook.com", "m.facebook.com", "github.com", "auth.openai.com", "slack.com", "discord.com"]
    function hostOf(u) { const m = String(u).match(/^[a-z]+:\/\/([^/:?#]+)/i); return m ? m[1].toLowerCase() : "" }
    function baseOf(h) { const p = h.split("."); return p.slice(-2).join(".") }
    function route(r, view, prof, serviceUrl) {
        // Fotos e arquivos abertos pelo WhatsApp/Telegram vêm como blob:/data:, que só existem
        // dentro desta sessão (o navegador de fora não abre): mostra numa janela do próprio app
        if (/^(blob|data|filesystem):/i.test(r.requestedUrl.toString())) { openPopup(r, prof); return }
        const h = hostOf(r.requestedUrl)
        const dialog = r.destination === WebEngineNewWindowRequest.InNewDialog
        if (dialog || authHosts.includes(h)) { openPopup(r, prof); return }
        if (h && baseOf(h) === baseOf(hostOf(serviceUrl))) { view.url = r.requestedUrl; return }
        backend.openExternal(r.requestedUrl.toString())
    }
    function openPopup(r, prof) {
        const w = popupComp.createObject(win, { prof: prof })
        r.openIn(w.view)
    }
    Component {
        id: popupComp
        Window {
            id: pw
            property var prof
            property alias view: pv
            width: 520; height: 680
            visible: true
            title: pv.title || win.title
            color: win.t.bg
            WebEngineView {
                id: pv
                anchors.fill: parent
                profile: pw.prof
                onWindowCloseRequested: pw.destroy()
                onNewWindowRequested: r => win.openPopup(r, pw.prof)
                onPermissionRequested: p => win.askPermission(p, pv.title || "")
                onFileDialogRequested: r => win.pickFiles(r)
                onContextMenuRequested: r => pov.contextMenu(r, pv)
                onJavaScriptDialogRequested: r => pov.jsDialog(r)
                onAuthenticationDialogRequested: r => pov.auth(r)
                onTooltipRequested: r => pov.tooltip(r, pv)
            }
            WebOverlay { id: pov }
            onClosing: pw.destroy()
        }
    }
    // Cor da aba: a escolhida pelo usuário ou a da marca do site
    readonly property var tabPalette: ["#25D366", "#2AABEE", "#7C5CFF", "#FF5C8A", "#FF9F0A", "#FFD60A", "#64D2FF", "#BF5AF2", "#FF453A", "#8E8E93"]
    function brandColor(svc) {
        if (svc?.color) return svc.color
        const h = hostOf(svc?.url ?? "")
        const map = [["whatsapp", "#25D366"], ["telegram", "#2AABEE"], ["mail.google", "#EA4335"], ["calendar.google", "#4285F4"],
            ["classroom", "#1E8E3E"], ["meet.google", "#00A884"], ["drive.google", "#FBBC04"], ["instagram", "#E1306C"],
            ["messenger", "#0084FF"], ["discord", "#5865F2"], ["slack", "#E01E5A"], ["teams", "#6264A7"], ["outlook", "#0078D4"],
            ["linkedin", "#0A66C2"], ["chatgpt", "#10A37F"], ["claude", "#D97757"], ["notion", "#9B9B9B"], ["trello", "#0079BF"],
            ["spotify", "#1DB954"], ["youtube", "#FF0033"]]
        for (const [k, c] of map) if (h.indexOf(k) >= 0) return c
        return t.accent
    }
    // Anexos: o Orbe Arquivos no modo "escolher" (vários de uma vez); a resposta
    // chega depois, pelo filesPicked
    property var pendingPicks: ({})
    property int pickSeq: 0
    function pickFiles(r) {
        r.accepted = true
        const id = ++pickSeq
        pendingPicks[id] = r
        backend.pickFilesAsync(id, r.mode, r.acceptedMimeTypes, r.defaultFileName)
    }
    Connections {
        target: backend
        function onFilesPicked(id, files) {
            const r = win.pendingPicks[id]
            delete win.pendingPicks[id]
            if (!r) return
            if (files.length) r.dialogAccept(files); else r.dialogReject()
        }
    }
    function tint(c, a) { const q = Qt.color(c); return Qt.rgba(q.r, q.g, q.b, a) }
    function startRename(id) { win.menuFor = ""; win.editingTab = id }
    // Arrastou a aba: muda a ordem e continua no mesmo serviço que estava aberto
    function moveService(from, to) {
        const keep = services[current]?.id ?? ""
        backend.move(from, to)
        if (keep) selectService(keep)
    }
    onCurrentChanged: Qt.callLater(() => bar.ensureVisible(current))
    function selectService(id) { const i = services.findIndex(s => s.id === id); if (i >= 0) current = i }
    property var views: ({})           // id -> WebEngineView (cada página se registra)
    property var profiles: ({})        // id -> sessão (aberta uma vez só; o Qt não deixa abrir de novo)
    // Páginas num modelo estável: mudar a lista (renomear, silenciar, remover) só
    // acrescenta/tira a página daquele serviço; as outras continuam abertas
    ListModel { id: pageModel }
    function syncPages() {
        const ids = services.map(s => s.id)
        for (let i = pageModel.count - 1; i >= 0; i--)
            if (!ids.includes(pageModel.get(i).sid)) pageModel.remove(i)
        for (const id of ids) {
            let found = false
            for (let i = 0; i < pageModel.count; i++) if (pageModel.get(i).sid === id) { found = true; break }
            if (!found) pageModel.append({ sid: id })
        }
    }
    onServicesChanged: syncPages()
    Component.onCompleted: syncPages()
    // Toca som? (o geral e o do serviço; "silent" só tira o som, a notificação continua)
    function soundFor(svc) { return backend.soundOn && !(svc?.silent ?? false) }
    // ---- Permissões dos sites ----
    // Antes: tudo liberado sem perguntar. Agora só notificações e área de
    // transferência passam direto; o resto aparece num aviso (Permitir/Negar)
    // e a resposta fica guardada pelo perfil (persistentPermissionsPolicy).
    property var permQueue: []        // [{ p, who }]
    function permLabel(t) {
        const P = WebEnginePermission.PermissionType
        if (t === P.MediaAudioCapture) return tr("usar o microfone", "use the microphone")
        if (t === P.MediaVideoCapture) return tr("usar a câmera", "use the camera")
        if (t === P.MediaAudioVideoCapture) return tr("usar a câmera e o microfone", "use the camera and microphone")
        if (t === P.Geolocation) return tr("saber a sua localização", "know your location")
        if (t === P.DesktopVideoCapture || t === P.DesktopAudioVideoCapture) return tr("ver e transmitir a sua tela", "see and share your screen")
        if (t === P.MouseLock) return tr("prender o mouse", "lock the mouse")
        if (t === P.LocalFontsAccess) return tr("ler as fontes do computador", "read your computer's fonts")
        return tr("usar um recurso do computador", "use a computer feature")
    }
    function askPermission(p, who) {
        const P = WebEnginePermission.PermissionType
        if (p.permissionType === P.Notifications || p.permissionType === P.ClipboardReadWrite) { p.grant(); return }
        const host = p.origin.toString().replace(/^https?:\/\//, "").replace(/\/.*$/, "")
        permQueue = permQueue.concat([{ p: p, who: who || host }])
        win.show(); win.raise()
    }
    function answerPermission(ok) {
        const q = permQueue.slice(), it = q.shift()
        if (it) { if (ok) it.p.grant(); else it.p.deny() }
        permQueue = q
    }

    function svcById(id) { return services.find(s => s.id === id) ?? null }
    function viewAt(i) { return services[i] ? views[services[i].id] ?? null : null }

    // Fechar só esconde: as notificações continuam (sair pela bandeja)
    onClosing: close => { close.accepted = false; win.visible = false }

    Shortcut { sequences: ["Ctrl+Tab"]; onActivated: win.current = (win.current + 1) % Math.max(1, win.services.length) }
    Shortcut { sequences: ["Ctrl+Shift+Tab", "Ctrl+Backtab"]; onActivated: win.current = (win.current - 1 + win.services.length) % Math.max(1, win.services.length) }
    // Zoom das páginas: Ctrl + / Ctrl − / Ctrl 0 (100%)
    function zoomBy(d) { backend.setZoom(Math.round((backend.zoom + d) * 10) / 10) }
    Shortcut { sequences: ["Ctrl+=", "Ctrl++", "Ctrl+Shift+="]; onActivated: win.zoomBy(0.1) }
    Shortcut { sequences: ["Ctrl+-"]; onActivated: win.zoomBy(-0.1) }
    Shortcut { sequences: ["Ctrl+0"]; onActivated: backend.setZoom(1.0) }
    Shortcut { sequences: ["Ctrl+R", "F5"]; onActivated: win.viewAt(win.current)?.reload() }
    Shortcut { sequence: "Ctrl+N"; onActivated: win.adding = true }
    Shortcut { sequence: "Escape"; enabled: win.adding || win.menuFor !== "" || win.editingTab !== ""; onActivated: { win.adding = false; win.menuFor = ""; win.editingTab = "" } }
    Repeater {
        model: 9
        Item { Shortcut { sequence: "Ctrl+" + (index + 1); onActivated: if (index < win.services.length) win.current = index } }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- Abas no topo (arrastar reorganiza · duplo clique renomeia) ----
        Rectangle {
            id: bar
            objectName: "bar"
            z: 10
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            color: Qt.alpha(win.t.s0, 0.35)
            property int dragFrom: -1      // aba sendo arrastada
            property int dropIdx: -1       // onde ela vai cair
            // Posição de destino: quantas outras abas ficam à esquerda do centro da arrastada
            function dropIndexAt(cx, from) {
                let n = 0
                for (let i = 0; i < tabsRep.count; i++) {
                    if (i === from) continue
                    const it = tabsRep.itemAt(i)
                    if (it && it.x + it.width / 2 < cx) n++
                }
                return n
            }
            // Onde desenhar a linha de "vai cair aqui"
            function indicatorX() {
                const others = []
                for (let i = 0; i < tabsRep.count; i++) if (i !== dragFrom && tabsRep.itemAt(i)) others.push(tabsRep.itemAt(i))
                if (others.length === 0) return 0
                if (dropIdx < others.length) return others[dropIdx].x - 3
                const l = others[others.length - 1]
                return l.x + l.width + 1
            }
            function ensureVisible(i) {
                const it = tabsRep.itemAt(i)
                if (!it) return
                if (it.x < tabsFlick.contentX) tabsFlick.contentX = it.x
                else if (it.x + it.width > tabsFlick.contentX + tabsFlick.width) tabsFlick.contentX = it.x + it.width - tabsFlick.width
            }
            // Versão B: abas e botões numa cápsula flutuante, centralizada
            Rectangle {
                anchors.centerIn: dock
                width: dock.width; height: dock.height; radius: dock.radius
                anchors.verticalCenterOffset: 4
                color: Qt.rgba(0, 0, 0, 0.35)
            }
            Rectangle {
                id: dock
                anchors.centerIn: parent
                height: 46; radius: 23
                width: Math.min(tabRow.width + tools.width + 28, bar.width - 24)
                color: Qt.rgba(1, 1, 1, 0.075)
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)
                Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            Flickable {
                id: tabsFlick
                anchors.left: parent.left; anchors.leftMargin: 5
                anchors.right: tools.left; anchors.rightMargin: 6
                anchors.top: parent.top; anchors.bottom: parent.bottom
                contentWidth: tabRow.width; contentHeight: height
                clip: true
                interactive: false
                // Muitas abas: a rodinha do mouse rola para os lados
                WheelHandler {
                    onWheel: e => {
                        const d = e.angleDelta.y !== 0 ? e.angleDelta.y : e.angleDelta.x
                        tabsFlick.contentX = Math.max(0, Math.min(Math.max(0, tabsFlick.contentWidth - tabsFlick.width), tabsFlick.contentX - d))
                    }
                }
                Row {
                    id: tabRow
                    height: parent.height
                    spacing: 6
                    Repeater {
                        id: tabsRep
                        objectName: "tabsRep"
                        model: win.services
                        Item {
                            id: tab
                            required property var modelData
                            required property int index
                            readonly property var view: win.views[modelData.id] ?? null
                            readonly property int count: win.unread[modelData.id] ?? 0
                            readonly property bool active: win.current === index
                            readonly property bool editing: win.editingTab === modelData.id
                            property bool dragged: false
                            property int lastCount: 0
                            onCountChanged: { if (count > lastCount) badgePop.restart(); lastCount = count }
                            Timer {
                                id: tipTimer
                                interval: 650
                                onTriggered: {
                                    const p = tab.mapToItem(win.contentItem, tab.width / 2, 0)
                                    let txt = tab.modelData.name
                                    if (tab.count > 0) txt += "  ·  " + tab.count + win.tr(tab.count === 1 ? " não lida" : " não lidas", " unread")
                                    if (tab.modelData.muted) txt += "  ·  " + win.tr("silenciado", "muted")
                                    win.tipText = txt; win.tipX = p.x
                                }
                            }
                            readonly property color tone: win.brandColor(modelData)
                            // Enquanto outra aba é arrastada, esta desliza para abrir espaço
                            readonly property real shift: {
                                const f = bar.dragFrom, d = bar.dropIdx
                                if (f < 0 || d < 0 || index === f) return 0
                                const w = (tabsRep.itemAt(f)?.width ?? 0) + tabRow.spacing
                                const j = index < f ? index : index - 1
                                if (index < f && j >= d) return w
                                if (index > f && j < d) return -w
                                return 0
                            }
                            width: Math.min(230, Math.max(112, tabContent.implicitWidth + 28))
                            height: tabRow.height
                            z: tabArea.drag.active ? 5 : 0

                            // Sombra da aba sendo arrastada
                            Rectangle {
                                visible: tabArea.drag.active
                                x: chip.x + 2; y: chip.y + 4
                                width: chip.width; height: chip.height; radius: chip.radius
                                color: Qt.rgba(0, 0, 0, 0.45)
                            }
                            Rectangle {
                                id: chip
                                y: 5
                                width: parent.width; height: parent.height - 10
                                radius: height / 2
                                transform: Translate { x: tab.shift; Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } } }
                                color: tabArea.drag.active ? win.t.s3
                                     : tab.active ? "#ffffff"
                                     : tabArea.containsMouse ? win.t.s2 : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }
                                border.width: tabArea.drag.active ? 1 : 0
                                border.color: tabArea.drag.active ? win.t.s5 : win.tint(tab.tone, 0.42)
                                opacity: tab.modelData.muted && !tab.active ? 0.5 : 1
                                scale: tabArea.drag.active ? 1.05 : tabArea.pressed ? 0.97 : 1
                                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                Row {
                                    id: tabContent
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 6
                                    spacing: 8
                                    // Ícone num círculo com a cor da aba
                                    Rectangle {
                                        width: 26; height: 26; radius: 13
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: tab.active ? tab.tone : win.tint(tab.tone, 0.22)
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                    Item {
                                        width: 15; height: 15
                                        anchors.centerIn: parent
                                        Image {
                                            id: fav
                                            anchors.fill: parent
                                            sourceSize: Qt.size(32, 32)
                                            source: tab.view && tab.view.icon.toString() !== "" ? tab.view.icon : ""
                                            smooth: true
                                            visible: status === Image.Ready
                                        }
                                        Text {
                                            anchors.centerIn: parent
                                            visible: !fav.visible
                                            text: tab.modelData.name.charAt(0).toUpperCase()
                                            color: tab.active ? "#ffffff" : tab.tone; font.pixelSize: 12; font.bold: true
                                        }
                                    }
                                    }
                                    Text {
                                        visible: !tab.editing
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.min(implicitWidth, 130)
                                        elide: Text.ElideRight
                                        text: tab.modelData.name
                                        color: tab.active ? "#1d1f26" : win.t.fgSoft
                                        font.pixelSize: 13; font.weight: tab.active ? Font.DemiBold : Font.Medium
                                    }
                                    // Renomear direto na aba
                                    Rectangle {
                                        visible: tab.editing
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 130; height: 24; radius: 6
                                        color: win.t.s1; border.color: win.t.accent
                                        TextInput {
                                            id: nameEdit
                                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                                            verticalAlignment: TextInput.AlignVCenter
                                            color: win.t.fg; font.pixelSize: 13
                                            selectByMouse: true
                                            clip: true
                                            onAccepted: tab.commitName()
                                            onEditingFinished: tab.commitName()
                                            Keys.onEscapePressed: win.editingTab = ""
                                        }
                                    }
                                    // Não lidas
                                    Rectangle {
                                        id: badgeBox
                                        visible: tab.count > 0 && !tab.editing
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 18; width: Math.max(18, badge.implicitWidth + 9); radius: 9
                                        color: tab.modelData.muted ? win.t.s5 : win.t.red
                                        border.width: 2; border.color: tab.active ? "transparent" : win.t.s0
                                        Text { id: badge; anchors.centerIn: parent; text: tab.count > 99 ? "99+" : tab.count; color: "#ffffff"; font.pixelSize: 10; font.bold: true }
                                        SequentialAnimation {
                                            id: badgePop
                                            NumberAnimation { target: badgeBox; property: "scale"; to: 1.35; duration: 120; easing.type: Easing.OutQuad }
                                            NumberAnimation { target: badgeBox; property: "scale"; to: 1; duration: 260; easing.type: Easing.OutBack }
                                        }
                                    }
                                    Text {
                                        visible: !win.soundFor(tab.modelData) && !tab.modelData.muted && !tab.editing && backend.soundOn
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "🔇"; font.pixelSize: 10; color: win.t.fgFaint
                                    }
                                }
                                MouseArea {
                                    id: tabArea
                                    anchors.fill: parent
                                    enabled: !tab.editing
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                    drag.target: pressedButtons & Qt.LeftButton ? chip : undefined
                                    drag.axis: Drag.XAxis
                                    drag.threshold: 8
                                    onPressed: { tab.dragged = false; tipTimer.stop(); win.tipText = "" }
                                    onContainsMouseChanged: {
                                        if (containsMouse && !drag.active) tipTimer.restart()
                                        else { tipTimer.stop(); win.tipText = "" }
                                    }
                                    onPositionChanged: {
                                        if (!drag.active) return
                                        tab.dragged = true
                                        bar.dragFrom = tab.index
                                        bar.dropIdx = bar.dropIndexAt(chip.mapToItem(tabRow, chip.width / 2, 0).x, tab.index)
                                    }
                                    onReleased: {
                                        if (bar.dragFrom !== tab.index) { chip.x = 0; return }
                                        const from = tab.index, to = bar.dropIdx
                                        chip.x = 0
                                        bar.dragFrom = -1; bar.dropIdx = -1
                                        if (to >= 0 && to !== from) Qt.callLater(win.moveService, from, to)
                                    }
                                    onClicked: m => {
                                        if (tab.dragged) return
                                        if (m.button === Qt.RightButton) {
                                            menu.sid = tab.modelData.id; win.menuFor = tab.modelData.id
                                            const p = tab.mapToItem(win.contentItem, 0, tab.height)
                                            win.menuX = p.x; win.menuY = p.y
                                        } else win.current = tab.index
                                    }
                                    onDoubleClicked: m => { if (m.button === Qt.LeftButton) win.startRename(tab.modelData.id) }
                                }
                            }
                            function commitName() {
                                if (win.editingTab !== modelData.id) return
                                const n = nameEdit.text.trim()
                                win.editingTab = ""
                                if (n && n !== modelData.name) backend.renameService(modelData.id, n)
                            }
                            onEditingChanged: if (editing) { nameEdit.text = modelData.name; nameEdit.forceActiveFocus(); nameEdit.selectAll() }
                        }
                    }
                }
                // Indicador da aba ativa: desliza até a aba escolhida, na cor dela
                Rectangle {
                    id: activeLine
                    readonly property var it: { win.services; tabRow.width; return tabsRep.itemAt(win.current) }
                    visible: false   // versão B: a aba ativa é a pílula branca
                    x: it ? it.x + 16 : 0
                    width: it ? Math.max(12, it.width - 32) : 0
                    y: tabRow.height - 5; height: 3; radius: 1.5
                    color: win.brandColor(win.services[win.current])
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 260 } }
                }
            }

            // Som de todos + adicionar
            Row {
                id: tools
                anchors.right: parent.right; anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                // Zoom: −  80%  +
                Rectangle {
                    width: zoomRow.implicitWidth + 8; height: 34; radius: 17
                    color: Qt.rgba(1, 1, 1, 0.06)
                    Row {
                        id: zoomRow
                        anchors.centerIn: parent
                        ZoomBtn { label: "−"; onPicked: win.zoomBy(-0.1); enabled: backend.zoom > 0.5 }
                        Text {
                            width: 40; height: 30
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            text: Math.round(backend.zoom * 100) + "%"
                            color: win.t.fgSoft; font.pixelSize: 12; font.weight: Font.Medium
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.setZoom(backend.zoom === 1.0 ? 0.8 : 1.0) }
                        }
                        ZoomBtn { label: "+"; onPicked: win.zoomBy(0.1); enabled: backend.zoom < 1.5 }
                    }
                }
                Rectangle {
                    width: 34; height: 34; radius: 17
                    color: soundArea.containsMouse ? win.t.s2 : "transparent"
                    // Sino (som ligado) / sino riscado (desligado), no mesmo traço dos outros ícones
                    Shape {
                        anchors.centerIn: parent
                        width: 18; height: 18
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: backend.soundOn ? win.t.fgDim : win.t.fgFaint
                            strokeWidth: 1.7; fillColor: "transparent"
                            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                            PathSvg { path: "M4.5 13 V8.5 a4.5 4.5 0 0 1 9 0 V13 l1.5 1.5 H3 Z M7.3 16.3 a1.8 1.8 0 0 0 3.4 0" }
                        }
                        ShapePath {
                            strokeColor: backend.soundOn ? "transparent" : win.t.fgDim
                            strokeWidth: 1.9; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                            PathSvg { path: "M2.5 2.5 L15.5 15.5" }
                        }
                    }
                    MouseArea { id: soundArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.setSoundOn(!backend.soundOn) }
                    Rectangle {
                        visible: opacity > 0
                        opacity: soundArea.containsMouse ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        anchors.right: parent.right; y: parent.height + 8
                        width: soundTip.implicitWidth + 18; height: 26; radius: 8
                        color: win.t.s2; border.color: win.t.s4
                        Text {
                            id: soundTip
                            anchors.centerIn: parent
                            text: backend.soundOn ? win.tr("Som das notificações: ligado", "Notification sounds: on")
                                                  : win.tr("Som das notificações: desligado", "Notification sounds: off")
                            color: win.t.fg; font.pixelSize: 12
                        }
                    }
                }
                Rectangle {
                    width: 34; height: 34; radius: 17
                    color: addArea.containsMouse ? win.t.s3 : win.t.s2
                    Text { anchors.centerIn: parent; text: "+"; color: win.t.fgDim; font.pixelSize: 19 }
                    MouseArea { id: addArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.adding = true }
                }
            }
            }
        }

        // ---- Serviços (todos vivos; só o escolhido aparece) ----
        Item {
            id: stack
            Layout.fillWidth: true
            Layout.fillHeight: true
            Repeater {
                model: pageModel
                Item {
                    id: page
                    required property string sid
                    // Dados atuais do serviço (nome, silenciado…); o endereço só vale na criação
                    readonly property var modelData: win.svcById(sid) ?? ({ id: sid, name: "", url: "about:blank" })
                    property var view: loader.item
                    anchors.fill: parent
                    visible: (win.services[win.current]?.id ?? "") === sid
                    onVisibleChanged: if (visible) pageFade.restart()
                    NumberAnimation { id: pageFade; target: page; property: "opacity"; from: 0; to: 1; duration: 180; easing.type: Easing.OutCubic }

                    // Sessão própria e permanente de cada serviço (~/.local/share/orbe-conversas)
                    WebEngineProfilePrototype {
                        id: proto
                        storageName: "svc-" + page.sid
                        persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
                        httpCacheType: WebEngineProfile.DiskHttpCache
                        persistentPermissionsPolicy: WebEngineProfile.StoreOnDisk
                    }
                    // A página só nasce depois que a sessão existe (senão o Qt trava)
                    property var prof: null
                    Component.onCompleted: {
                        let p = win.profiles[sid]
                        if (p) { prof = p; return }
                        p = proto.instance()
                        if (!p) return
                        win.profiles[sid] = p
                        p.httpUserAgent = backend.userAgent
                        // Se apresenta como Google Chrome também nas "client hints"
                        // (sem isso o motor diz "QtWebEngine" e o Google recusa o login)
                        p.clientHints.fullVersionList = { "Google Chrome": backend.chromeVersion, "Chromium": backend.chromeVersion, "Not=A?Brand": "24.0.0.0" }
                        p.clientHints.fullVersion = backend.chromeVersion
                        p.downloadPath = backend.downloadDir
                        prof = p
                    }
                    Connections {
                        target: page.prof
                        function onPresentNotification(n) {
                            if (!page.modelData.muted)
                                backend.notify(page.modelData.id, page.modelData.name, n.title, n.message, win.soundFor(page.modelData))
                            n.show()
                        }
                        function onDownloadRequested(d) {
                            d.downloadDirectory = backend.downloadDir
                            d.accept()
                            d.isFinishedChanged.connect(() => {
                                if (d.isFinished && d.state === WebEngineDownloadRequest.DownloadCompleted)
                                    backend.downloaded(d.downloadFileName, d.downloadDirectory)
                            })
                        }
                    }
                    Loader {
                        id: loader
                        anchors.fill: parent
                        active: page.prof !== null
                        onLoaded: { const v = Object.assign({}, win.views); v[page.sid] = item; win.views = v }
                        sourceComponent: WebEngineView {
                        id: web
                        profile: page.prof
                        Component.onCompleted: url = win.svcById(page.sid)?.url ?? "about:blank"   // uma vez só
                        backgroundColor: win.t.bg
                        zoomFactor: backend.zoom
                        // O site às vezes volta ao 100% ao navegar: reaplica
                        onLoadingChanged: if (zoomFactor !== backend.zoom) zoomFactor = backend.zoom
                        settings.focusOnNavigationEnabled: false
                        settings.playbackRequiresUserGesture: false
                        // Sem som: cala o "plim" do próprio site enquanto ele está em segundo
                        // plano; aberto na tela, áudios e chamadas tocam normalmente
                        audioMuted: !(win.visible && win.active && page.visible) && (backend.quiet || !win.soundFor(page.modelData))   // em aula: só a página que você está vendo toca som
                        // Não lidas pelo título ("(3) WhatsApp", "Telegram (3)", "Caixa de entrada (12)")
                        onTitleChanged: {
                            const m = title.match(/\((\d+)\)/) || title.match(/^(\d+)\s/)
                            const n = m ? parseInt(m[1]) : 0
                            const u = Object.assign({}, win.unread); u[page.modelData.id] = n; win.unread = u
                            backend.setUnread(page.modelData.id, n)
                        }
                        // Notificações e área de transferência: liberadas. Câmera, microfone,
                        // localização, tela…: pergunta uma vez por site (fica guardado)
                        onPermissionRequested: p => win.askPermission(p, page.modelData.name || "")
                        // Anexos: seletor próprio, com vários arquivos de uma vez
                        onFileDialogRequested: r => win.pickFiles(r)
                        // Links para fora abrem no navegador padrão
                        onNewWindowRequested: r => win.route(r, web, page.prof, page.modelData.url)
                        // Menu, avisos, login e dicas no estilo do sistema (ver WebOverlay)
                        onContextMenuRequested: r => overlay.contextMenu(r, web)
                        onJavaScriptDialogRequested: r => overlay.jsDialog(r)
                        onAuthenticationDialogRequested: r => overlay.auth(r)
                        onTooltipRequested: r => overlay.tooltip(r, web)
                    }
                    }
                    // O Google recusou o login aqui dentro: oferece abrir como app do Chrome
                    readonly property bool googleRejected: (page.view?.url.toString() ?? "").indexOf("accounts.google.com/v3/signin/rejected") >= 0
                    Rectangle {
                        visible: page.googleRejected
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 24
                        width: Math.min(parent.width - 40, rejRow.implicitWidth + 32); height: 56; radius: 28
                        color: win.t.s2; border.color: win.t.s4
                        z: 5
                        Row {
                            id: rejRow
                            anchors.centerIn: parent
                            spacing: 14
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: win.tr("O Google não deixou entrar por aqui.", "Google won't allow signing in here.")
                                color: win.t.fg; font.pixelSize: 13
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: rejText.implicitWidth + 28; height: 36; radius: 18
                                color: win.t.accent
                                Text { id: rejText; anchors.centerIn: parent; text: win.tr("Abrir como app do Chrome", "Open as a Chrome app"); color: Qt.colorEqual(win.t.accent, "#ffffff") ? "#000000" : "#ffffff"; font.pixelSize: 13; font.bold: true }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.chromeApp(page.modelData.url) }
                            }
                        }
                    }
                    // Carregando, na cor do serviço
                    Rectangle {
                        anchors.top: parent.top
                        height: 3; radius: 1.5
                        width: parent.width * (page.view?.loadProgress ?? 0) / 100
                        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        visible: page.view?.loading ?? false
                        color: win.brandColor(page.modelData)
                    }
                }
            }
            // Nenhum serviço
            Column {
                anchors.centerIn: parent
                visible: win.services.length === 0
                spacing: 14
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 76; height: 76; radius: 38
                    color: emptyArea.containsMouse ? win.t.s3 : win.t.s2
                    border.color: win.t.s4
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Text { anchors.centerIn: parent; text: "+"; color: win.t.fg; font.pixelSize: 34; font.weight: Font.Light }
                    MouseArea { id: emptyArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.adding = true }
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: win.tr("Nenhum serviço ainda", "No services yet"); color: win.t.fg; font.pixelSize: 18; font.bold: true }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: win.tr("Adicione o WhatsApp, o Telegram ou qualquer site", "Add WhatsApp, Telegram or any site"); color: win.t.fgDim; font.pixelSize: 13 }
            }
        }
    }

    // ---- Dica da aba (nome inteiro, não lidas) ----
    Rectangle {
        z: 30
        opacity: win.tipText !== "" && win.menuFor === "" && !win.adding && win.confirmRemove === "" && win.editingTab === "" ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        x: Math.max(8, Math.min(win.tipX - width / 2, win.width - width - 8))
        y: bar.height + 6
        width: tipLabel.implicitWidth + 22; height: 28; radius: 9
        color: win.t.s2; border.color: win.t.s4
        Text { id: tipLabel; anchors.centerIn: parent; text: win.tipText; color: win.t.fg; font.pixelSize: 12 }
    }

    // ---- Menu do serviço (clique direito) ----
    MouseArea { anchors.fill: parent; visible: win.menuFor !== ""; z: 40; onClicked: win.menuFor = "" }
    Rectangle {
        id: menu
        property string sid: ""
        readonly property int idx: win.services.findIndex(s => s.id === sid)
        readonly property var svc: idx >= 0 ? win.services[idx] : null
        visible: win.menuFor !== "" && svc !== null
        z: 41
        x: Math.max(8, Math.min(win.menuX, win.width - width - 8))
        y: Math.max(8, Math.min(win.menuY + 4, win.height - height - 8))
        width: 240
        height: menuCol.implicitHeight + 12
        radius: 14
        color: win.t.s1; border.color: win.t.s4
        transformOrigin: Item.TopLeft
        onVisibleChanged: if (visible) menuOpen.restart()
        ParallelAnimation {
            id: menuOpen
            NumberAnimation { target: menu; property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
            NumberAnimation { target: menu; property: "scale"; from: 0.94; to: 1; duration: 170; easing.type: Easing.OutCubic }
        }
        // sombra
        Rectangle { z: -1; anchors.fill: parent; anchors.topMargin: 6; anchors.leftMargin: 2; anchors.rightMargin: -2; anchors.bottomMargin: -8; radius: 16; color: Qt.rgba(0, 0, 0, 0.35) }
        Column {
            id: menuCol
            x: 6; y: 6
            width: parent.width - 12
            // Cabeçalho: ícone e nome do serviço
            Item {
                width: parent.width; height: 46
                Row {
                    x: 10; anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Rectangle {
                        width: 26; height: 26; radius: 13
                        anchors.verticalCenter: parent.verticalCenter
                        color: win.tint(win.brandColor(menu.svc), 0.25)
                        Image {
                            id: menuFav
                            anchors.centerIn: parent; width: 15; height: 15
                            sourceSize: Qt.size(32, 32)
                            source: menu.svc && win.views[menu.svc.id] ? win.views[menu.svc.id].icon : ""
                            visible: status === Image.Ready
                        }
                        Text { anchors.centerIn: parent; visible: !menuFav.visible; text: (menu.svc?.name ?? "?").charAt(0).toUpperCase(); color: win.brandColor(menu.svc); font.pixelSize: 12; font.bold: true }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Text { text: menu.svc?.name ?? ""; color: win.t.fg; font.pixelSize: 13; font.weight: Font.DemiBold; width: 170; elide: Text.ElideRight }
                        Text { text: win.hostOf(menu.svc?.url ?? ""); color: win.t.fgFaint; font.pixelSize: 11; width: 170; elide: Text.ElideRight }
                    }
                }
            }
            Sep {}
            MenuItem { label: win.tr("Recarregar", "Reload"); onPicked: win.viewAt(menu.idx)?.reload() }
            MenuItem { label: menu.svc?.muted ? win.tr("Ativar notificações", "Unmute notifications") : win.tr("Silenciar notificações", "Mute notifications"); onPicked: backend.setMuted(menu.svc.id, !menu.svc.muted) }
            MenuItem { label: menu.svc?.silent ? win.tr("Ativar som", "Turn sound on") : win.tr("Desativar som", "Turn sound off"); enabled: !(menu.svc?.muted ?? false); onPicked: backend.setSilent(menu.svc.id, !menu.svc.silent) }
            Sep {}
            // Cor da aba
            Item {
                width: parent.width; height: 40
                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    Repeater {
                        model: win.tabPalette
                        Rectangle {
                            required property string modelData
                            readonly property bool chosen: (menu.svc?.color ?? "") === modelData
                            width: 16; height: 16; radius: 8
                            color: modelData
                            border.width: chosen ? 2 : 0; border.color: win.t.fg
                            scale: swArea.containsMouse ? 1.2 : 1
                            Behavior on scale { NumberAnimation { duration: 90 } }
                            MouseArea { id: swArea; anchors.fill: parent; anchors.margins: -2; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { backend.setColor(menu.svc.id, parent.modelData); win.menuFor = "" } }
                        }
                    }
                }
            }
            MenuItem { visible: !!menu.svc?.color; label: win.tr("Cor automática", "Automatic color"); onPicked: backend.setColor(menu.svc.id, "") }
            Sep {}
            MenuItem { label: win.tr("Renomear", "Rename"); onPicked: Qt.callLater(win.startRename, menu.svc.id) }
            MenuItem { label: win.tr("Mover para a esquerda", "Move left"); enabled: menu.idx > 0; onPicked: { backend.move(menu.idx, menu.idx - 1); win.current = menu.idx - 1 } }
            MenuItem { label: win.tr("Mover para a direita", "Move right"); enabled: menu.idx < win.services.length - 1; onPicked: { backend.move(menu.idx, menu.idx + 1); win.current = menu.idx + 1 } }
            Sep {}
            MenuItem { label: win.tr("Remover…", "Remove…"); danger: true; onPicked: win.confirmRemove = menu.svc.id }
        }
    }
    component Sep: Item {
        width: parent.width; height: 9
        Rectangle { anchors.centerIn: parent; width: parent.width - 16; height: 1; color: win.t.s3 }
    }
    component ZoomBtn: Rectangle {
        id: zb
        property string label
        signal picked()
        width: 30; height: 30; radius: 15
        opacity: enabled ? 1 : 0.35
        color: zbArea.containsMouse && enabled ? win.t.s4 : "transparent"
        Text { anchors.centerIn: parent; text: zb.label; color: win.t.fg; font.pixelSize: 16 }
        MouseArea { id: zbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (zb.enabled) zb.picked() }
    }
    component MenuItem: Rectangle {
        id: mi
        property string label
        property bool danger: false
        signal picked()
        width: parent.width; height: 34; radius: 9
        opacity: enabled ? 1 : 0.4
        color: miArea.containsMouse && enabled ? win.t.s3 : "transparent"
        Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: mi.label; color: mi.danger ? win.t.red : win.t.fg; font.pixelSize: 13 }
        MouseArea { id: miArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (!mi.enabled) return; mi.picked(); win.menuFor = "" } }
    }

    // ---- Pedido de permissão de um site ----
    Rectangle {
        anchors.fill: parent
        z: 60
        visible: win.permQueue.length > 0
        color: Qt.rgba(0, 0, 0, 0.55)
        MouseArea { anchors.fill: parent }
        Dialog {
            visible: win.permQueue.length > 0
            width: 400
            Text {
                width: parent.width; wrapMode: Text.WordWrap
                text: (win.permQueue[0]?.who ?? "") + " " + win.tr("quer", "wants to") + " " + win.permLabel(win.permQueue[0]?.p?.permissionType)
                color: win.t.fg; font.pixelSize: 16; font.bold: true
            }
            Text {
                width: parent.width; wrapMode: Text.WordWrap
                text: win.tr("A resposta fica guardada para este site.", "Your answer is remembered for this site.")
                color: win.t.fgDim; font.pixelSize: 13
            }
            Row {
                anchors.right: parent.right; spacing: 8
                Btn { label: win.tr("Negar", "Deny"); onPicked: win.answerPermission(false) }
                Btn { label: win.tr("Permitir", "Allow"); primary: true; onPicked: win.answerPermission(true) }
            }
        }
    }

    // ---- Diálogos (renomear, remover, adicionar) ----
    Rectangle {
        anchors.fill: parent
        z: 50
        readonly property bool shown: win.confirmRemove !== "" || win.adding
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        color: Qt.rgba(0, 0, 0, 0.55)
        MouseArea { anchors.fill: parent; onClicked: { win.confirmRemove = ""; win.adding = false } }

        // Remover
        Dialog {
            visible: win.confirmRemove !== ""
            width: 380
            Text { text: win.tr("Remover este serviço?", "Remove this service?"); color: win.t.fg; font.pixelSize: 16; font.bold: true }
            Text { width: parent.width; wrapMode: Text.WordWrap; text: win.tr("Ele sai das abas. Você pode adicionar de novo depois (vai pedir o login de novo).", "It leaves the tabs. You can add it again later (you'll need to log in again)."); color: win.t.fgDim; font.pixelSize: 13 }
            Row {
                anchors.right: parent.right; spacing: 8
                Btn { label: win.tr("Cancelar", "Cancel"); onPicked: win.confirmRemove = "" }
                Btn { label: win.tr("Remover", "Remove"); danger: true; onPicked: { backend.removeService(win.confirmRemove); win.confirmRemove = ""; win.current = 0 } }
            }
        }
        // Adicionar
        Dialog {
            visible: win.adding
            width: Math.min(640, win.width - 80)
            Text { text: win.tr("Adicionar serviço", "Add a service"); color: win.t.fg; font.pixelSize: 18; font.bold: true }
            Flow {
                width: parent.width
                spacing: 8
                Repeater {
                    model: backend.catalog
                    Rectangle {
                        required property var modelData
                        readonly property color tone: win.brandColor({ url: modelData.url })
                        width: catRow.implicitWidth + 30; height: 36; radius: 18
                        color: catArea.containsMouse ? win.tint(tone, 0.22) : win.t.s2
                        border.color: catArea.containsMouse ? win.tint(tone, 0.55) : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Row {
                            id: catRow
                            anchors.centerIn: parent
                            spacing: 8
                            Rectangle { width: 8; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: parent.parent.tone }
                            Text { id: catText; text: parent.parent.modelData.name; color: win.t.fg; font.pixelSize: 13 }
                        }
                        MouseArea {
                            id: catArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { backend.addService(parent.modelData.name, parent.modelData.url); win.adding = false; win.current = win.services.length - 1 }
                        }
                    }
                }
            }
            Text { text: win.tr("Outro site", "Another site"); color: win.t.fgDim; font.pixelSize: 12; topPadding: 6 }
            Row {
                width: parent.width; spacing: 8
                Field { width: 150; TextInput { id: nameIn; anchors.fill: parent; anchors.margins: 10; color: win.t.fg; font.pixelSize: 13; verticalAlignment: TextInput.AlignVCenter; Text { visible: !parent.text; text: win.tr("Nome", "Name"); color: win.t.fgFaint; font: parent.font; anchors.verticalCenter: parent.verticalCenter } } }
                Field { width: parent.width - 150 - 8 - 110 - 8; TextInput { id: urlIn; anchors.fill: parent; anchors.margins: 10; color: win.t.fg; font.pixelSize: 13; verticalAlignment: TextInput.AlignVCenter; onAccepted: addBtn.picked(); Text { visible: !parent.text; text: "site.com"; color: win.t.fgFaint; font: parent.font; anchors.verticalCenter: parent.verticalCenter } } }
                Btn { id: addBtn; width: 110; label: win.tr("Adicionar", "Add"); primary: true; onPicked: { if (!urlIn.text) return; backend.addService(nameIn.text || urlIn.text.replace(/^https?:\/\//, "").split("/")[0], urlIn.text); nameIn.text = ""; urlIn.text = ""; win.adding = false; win.current = win.services.length - 1 } }
            }
        }
    }
    component Dialog: Rectangle {
        id: dlg
        default property alias content: col.data
        anchors.centerIn: parent
        onVisibleChanged: if (visible) dlgOpen.restart()
        ParallelAnimation {
            id: dlgOpen
            NumberAnimation { target: dlg; property: "scale"; from: 0.95; to: 1; duration: 200; easing.type: Easing.OutCubic }
            NumberAnimation { target: dlg; property: "opacity"; from: 0; to: 1; duration: 160 }
        }
        height: col.implicitHeight + 40
        radius: 22
        color: win.t.s1; border.color: win.t.s4
        MouseArea { anchors.fill: parent }
        Column { id: col; x: 20; y: 20; width: parent.width - 40; spacing: 14 }
    }
    component Field: Rectangle {
        width: parent.width; height: 40; radius: 12
        color: win.t.s2; border.color: win.t.s4
    }
    component Btn: Rectangle {
        id: b
        property string label
        property bool primary: false
        property bool danger: false
        signal picked()
        width: bt.implicitWidth + 30; height: 38; radius: 19
        color: b.danger ? win.t.red : b.primary ? win.t.accent : (bArea.containsMouse ? win.t.s4 : win.t.s3)
        Text { id: bt; anchors.centerIn: parent; text: b.label; color: b.primary || b.danger ? (Qt.colorEqual(win.t.accent, "#ffffff") && b.primary ? "#000000" : "#ffffff") : win.t.fg; font.pixelSize: 13; font.bold: true }
        MouseArea { id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.picked() }
    }

    // ---- Janelas das páginas no estilo do sistema ----
    // Menu do clique direito (copiar, colar…), avisos dos sites (alert/confirm/prompt,
    // "sair da página?"), login com senha do site e dicas do mouse. Antes eram as
    // janelas pretas e quadradas padrão do Qt. Uma cópia fica na janela principal
    // e outra em cada janelinha de login/foto.
    WebOverlay { id: overlay; z: 70 }
    component WebOverlay: Item {
        id: ov
        anchors.fill: parent
        // menu
        property var menuItems: []
        property real mx: 0
        property real my: 0
        property bool menuShown: false
        property var menuView: null
        // avisos (fila: um de cada vez)
        property var dq: []
        readonly property var cur: dq.length ? dq[0] : null
        // dica
        property string tip: ""
        property real tx: 0
        property real ty: 0
        property real menuW: 220
        TextMetrics { id: tmL; font.pixelSize: 13; font.bold: true }
        TextMetrics { id: tmK; font.pixelSize: 11 }

        function hostOf(u) { return String(u).replace(/^[a-z]+:\/\//i, "").replace(/[/:?#].*$/, "") }
        function act(view, a) { return () => view.triggerWebAction(a) }
        function contextMenu(r, view) {
            r.accepted = true
            const F = r.editFlags, C = ContextMenuRequest
            const it = []
            const sep = () => { if (it.length && !it[it.length - 1].sep) it.push({ sep: true }) }
            for (const w of (r.spellCheckerSuggestions ?? []).slice(0, 4))
                it.push({ label: w, bold: true, run: () => view.replaceMisspelledWord(w) })
            sep()
            const link = r.linkUrl.toString()
            if (link && !/^javascript:/i.test(link)) {
                it.push({ label: win.tr("Abrir link no navegador", "Open link in browser"), run: () => backend.openExternal(link) })
                it.push({ label: win.tr("Copiar endereço do link", "Copy link address"), run: act(view, WebEngineView.CopyLinkToClipboard) })
                sep()
            }
            if (r.mediaType === C.MediaTypeImage) {
                it.push({ label: win.tr("Copiar imagem", "Copy image"), run: act(view, WebEngineView.CopyImageToClipboard) })
                it.push({ label: win.tr("Salvar imagem", "Save image"), run: act(view, WebEngineView.DownloadImageToDisk) })
                sep()
            } else if (r.mediaType === C.MediaTypeVideo || r.mediaType === C.MediaTypeAudio) {
                it.push({ label: win.tr("Salvar mídia", "Save media"), run: act(view, WebEngineView.DownloadMediaToDisk) })
                sep()
            }
            if (r.isContentEditable) {
                it.push({ label: win.tr("Desfazer", "Undo"), key: "Ctrl+Z", enabled: !!(F & C.CanUndo), run: act(view, WebEngineView.Undo) })
                it.push({ label: win.tr("Refazer", "Redo"), key: "Ctrl+Shift+Z", enabled: !!(F & C.CanRedo), run: act(view, WebEngineView.Redo) })
                sep()
                it.push({ label: win.tr("Recortar", "Cut"), key: "Ctrl+X", enabled: !!(F & C.CanCut), run: act(view, WebEngineView.Cut) })
                it.push({ label: win.tr("Copiar", "Copy"), key: "Ctrl+C", enabled: !!(F & C.CanCopy), run: act(view, WebEngineView.Copy) })
                it.push({ label: win.tr("Colar", "Paste"), key: "Ctrl+V", enabled: !!(F & C.CanPaste), run: act(view, WebEngineView.Paste) })
                it.push({ label: win.tr("Colar sem formatação", "Paste as plain text"), key: "Ctrl+Shift+V", enabled: !!(F & C.CanPaste), run: act(view, WebEngineView.PasteAndMatchStyle) })
                sep()
                it.push({ label: win.tr("Selecionar tudo", "Select all"), key: "Ctrl+A", enabled: !!(F & C.CanSelectAll), run: act(view, WebEngineView.SelectAll) })
            } else if (r.selectedText) {
                const q = r.selectedText.trim()
                it.push({ label: win.tr("Copiar", "Copy"), key: "Ctrl+C", run: act(view, WebEngineView.Copy) })
                it.push({ label: win.tr("Pesquisar no Google: “", "Search Google for “") + (q.length > 22 ? q.slice(0, 22) + "…" : q) + "”",
                          run: () => backend.openExternal("https://www.google.com/search?q=" + encodeURIComponent(q)) })
                sep()
                it.push({ label: win.tr("Selecionar tudo", "Select all"), key: "Ctrl+A", run: act(view, WebEngineView.SelectAll) })
            } else if (!it.length) {
                it.push({ label: win.tr("Voltar", "Back"), enabled: view.canGoBack, run: act(view, WebEngineView.Back) })
                it.push({ label: win.tr("Recarregar", "Reload"), key: "Ctrl+R", run: act(view, WebEngineView.Reload) })
                sep()
                it.push({ label: win.tr("Selecionar tudo", "Select all"), key: "Ctrl+A", run: act(view, WebEngineView.SelectAll) })
            }
            while (it.length && it[it.length - 1].sep) it.pop()
            if (!it.length) return
            let w = 0
            for (const m of it) {
                if (m.sep) continue
                tmL.text = m.label; tmK.text = m.key ?? ""
                w = Math.max(w, tmL.advanceWidth + (m.key ? tmK.advanceWidth + 32 : 0) + 36)
            }
            menuW = Math.max(200, Math.min(360, Math.ceil(w)))
            const p = view.mapToItem(ov, r.position.x, r.position.y)
            menuItems = it; menuView = view; mx = p.x; my = p.y
            tip = ""
            menuShown = true
            menuBox.forceActiveFocus()
        }
        function closeMenu() {
            if (!menuShown) return
            menuShown = false
            menuView?.forceActiveFocus()
        }
        function jsDialog(r) {
            r.accepted = true
            dq = dq.concat([{ js: r, type: r.type, msg: r.message, def: r.defaultText, from: hostOf(r.securityOrigin) }])
            ov.Window.window?.show(); ov.Window.window?.raise()
        }
        function auth(r) {
            r.accepted = true
            dq = dq.concat([{ auth: r, realm: r.realm, from: r.proxyHost || hostOf(r.url) }])
            ov.Window.window?.show(); ov.Window.window?.raise()
        }
        function answer(ok) {
            const d = cur
            if (!d) return
            if (d.js) { if (ok) d.js.dialogAccept(field.text); else d.js.dialogReject() }
            else if (d.auth) { if (ok) d.auth.dialogAccept(userIn.text, passIn.text); else d.auth.dialogReject() }
            dq = dq.slice(1)
        }
        function tooltip(r, view) {
            r.accepted = true
            if (r.type === TooltipRequest.Hide || !r.text || menuShown) { tip = ""; return }
            const c = backend.cursorPos(), g = ov.mapFromGlobal(c.x, c.y)
            const p = (g.x >= 0 && g.y >= 0 && g.x <= ov.width && g.y <= ov.height) ? g : view.mapToItem(ov, r.x, r.y)
            tip = r.text; tx = p.x; ty = p.y
        }

        // ---- menu ----
        MouseArea {
            anchors.fill: parent
            visible: ov.menuShown
            acceptedButtons: Qt.AllButtons
            onPressed: ov.closeMenu()
            onWheel: ov.closeMenu()
        }
        Rectangle {
            id: menuBox
            visible: ov.menuShown
            focus: ov.menuShown
            Keys.onEscapePressed: ov.closeMenu()
            x: ov.mx + width + 8 > ov.width ? Math.max(8, ov.mx - width) : ov.mx
            y: ov.my + height + 8 > ov.height ? Math.max(8, ov.my - height) : ov.my
            width: ov.menuW
            height: ctxCol.implicitHeight + 12
            radius: 14
            color: win.t.s1; border.color: win.t.s4
            transformOrigin: Item.TopLeft
            onVisibleChanged: if (visible) ctxOpen.restart()
            ParallelAnimation {
                id: ctxOpen
                NumberAnimation { target: menuBox; property: "opacity"; from: 0; to: 1; duration: 130; easing.type: Easing.OutCubic }
                NumberAnimation { target: menuBox; property: "scale"; from: 0.95; to: 1; duration: 150; easing.type: Easing.OutCubic }
            }
            Rectangle { z: -1; anchors.fill: parent; anchors.topMargin: 6; anchors.leftMargin: 2; anchors.rightMargin: -2; anchors.bottomMargin: -8; radius: 16; color: Qt.rgba(0, 0, 0, 0.35) }
            Column {
                id: ctxCol
                x: 6; y: 6
                width: menuBox.width - 12
                Repeater {
                    model: ov.menuItems
                    Item {
                        id: row
                        required property var modelData
                        readonly property bool on: modelData.enabled ?? true
                        width: ctxCol.width
                        height: modelData.sep ? 9 : 32
                        implicitWidth: modelData.sep ? 0 : lab.implicitWidth + (keyLab.text ? keyLab.implicitWidth + 40 : 0) + 28
                        Rectangle { visible: !!row.modelData.sep; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: win.t.s3 }
                        Rectangle {
                            visible: !row.modelData.sep
                            anchors.fill: parent; radius: 9
                            color: rowArea.containsMouse && row.on ? win.t.s3 : "transparent"
                            opacity: row.on ? 1 : 0.4
                            Text {
                                id: lab
                                x: 12; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 24 - (keyLab.text ? keyLab.implicitWidth + 16 : 0)
                                elide: Text.ElideRight
                                text: row.modelData.label ?? ""
                                color: win.t.fg; font.pixelSize: 13; font.bold: !!row.modelData.bold
                            }
                            Text {
                                id: keyLab
                                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.key ?? ""
                                color: win.t.fgFaint; font.pixelSize: 11
                            }
                            MouseArea {
                                id: rowArea
                                anchors.fill: parent; hoverEnabled: true; cursorShape: row.on ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: { if (!row.on) return; const f = row.modelData.run; ov.closeMenu(); f() }
                            }
                        }
                    }
                }
            }
        }

        // ---- dica do mouse ----
        Rectangle {
            visible: ov.tip !== ""
            x: Math.max(8, Math.min(ov.tx, ov.width - width - 8))
            y: ov.ty + 22 + height > ov.height ? ov.ty - height - 8 : ov.ty + 22
            width: Math.min(360, tipT.implicitWidth + 22); height: tipT.implicitHeight + 12; radius: 9
            color: win.t.s2; border.color: win.t.s4
            Text { id: tipT; x: 11; y: 6; width: Math.min(338, implicitWidth); wrapMode: Text.WordWrap; text: ov.tip; color: win.t.fg; font.pixelSize: 12 }
        }

        // ---- avisos do site e login com senha ----
        Rectangle {
            anchors.fill: parent
            visible: ov.cur !== null
            color: Qt.rgba(0, 0, 0, 0.55)
            MouseArea { anchors.fill: parent }
            Dialog {
                id: jsDlg
                visible: ov.cur !== null
                width: Math.min(420, ov.width - 40)
                focus: visible
                onVisibleChanged: if (visible) { field.text = ov.cur?.def ?? ""; userIn.text = ""; passIn.text = ""; Qt.callLater(() => (ov.cur?.auth ? userIn : ov.cur?.type === JavaScriptDialogRequest.DialogTypePrompt ? field : jsDlg).forceActiveFocus()) }
                Keys.onEscapePressed: ov.answer(false)
                Keys.onReturnPressed: ov.answer(true)
                readonly property bool isUnload: ov.cur?.type === JavaScriptDialogRequest.DialogTypeBeforeUnload
                readonly property bool isAlert: ov.cur?.type === JavaScriptDialogRequest.DialogTypeAlert
                Text {
                    width: parent.width; wrapMode: Text.WordWrap
                    text: ov.cur?.auth ? win.tr("Entrar em ", "Sign in to ") + (ov.cur?.from ?? "")
                        : jsDlg.isUnload ? win.tr("Sair desta página?", "Leave this page?")
                        : ov.cur?.from ? ov.cur.from + win.tr(" diz", " says") : win.tr("Aviso da página", "This page says")
                    color: win.t.fg; font.pixelSize: 16; font.bold: true
                }
                Text {
                    width: parent.width; wrapMode: Text.WordWrap
                    visible: text !== ""
                    text: ov.cur?.auth ? (ov.cur?.realm ?? "")
                        : jsDlg.isUnload ? win.tr("O que você escreveu pode não ser salvo.", "Changes you made may not be saved.")
                        : (ov.cur?.msg ?? "")
                    color: win.t.fgDim; font.pixelSize: 13
                }
                Field {
                    visible: ov.cur?.type === JavaScriptDialogRequest.DialogTypePrompt && !ov.cur?.auth
                    TextInput { id: field; anchors.fill: parent; anchors.margins: 10; color: win.t.fg; font.pixelSize: 13; verticalAlignment: TextInput.AlignVCenter; onAccepted: ov.answer(true); Keys.onEscapePressed: ov.answer(false) }
                }
                Field {
                    visible: !!ov.cur?.auth
                    TextInput { id: userIn; anchors.fill: parent; anchors.margins: 10; color: win.t.fg; font.pixelSize: 13; verticalAlignment: TextInput.AlignVCenter; KeyNavigation.tab: passIn; Keys.onEscapePressed: ov.answer(false)
                        Text { visible: !parent.text; text: win.tr("Usuário", "Username"); color: win.t.fgFaint; font: parent.font; anchors.verticalCenter: parent.verticalCenter } }
                }
                Field {
                    visible: !!ov.cur?.auth
                    TextInput { id: passIn; anchors.fill: parent; anchors.margins: 10; color: win.t.fg; font.pixelSize: 13; verticalAlignment: TextInput.AlignVCenter; echoMode: TextInput.Password; onAccepted: ov.answer(true); Keys.onEscapePressed: ov.answer(false)
                        Text { visible: !parent.text; text: win.tr("Senha", "Password"); color: win.t.fgFaint; font: parent.font; anchors.verticalCenter: parent.verticalCenter } }
                }
                Row {
                    anchors.right: parent.right; spacing: 8
                    Btn { visible: !jsDlg.isAlert || !!ov.cur?.auth; label: jsDlg.isUnload ? win.tr("Ficar", "Stay") : win.tr("Cancelar", "Cancel"); onPicked: ov.answer(false) }
                    Btn { label: jsDlg.isUnload ? win.tr("Sair", "Leave") : ov.cur?.auth ? win.tr("Entrar", "Sign in") : "OK"; primary: true; onPicked: ov.answer(true) }
                }
            }
        }
    }
}
