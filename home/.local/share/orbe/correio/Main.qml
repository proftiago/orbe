// Orbe Correio: interface. Tudo pelo teclado (? mostra os atalhos), mas
// também funciona com o mouse. A lógica (Gmail, agenda, IA) fica em main.py.
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Controls.Basic
import QtWebEngine

Window {
    id: win
    width: 1240; height: 820
    minimumWidth: 760; minimumHeight: 520
    visible: !startHidden
    title: (unreadTotal > 0 ? "(" + unreadTotal + ") " : "") + "Orbe Correio"
    // vidro fosco: fundo translúcido; o Hyprland desfoca o que está atrás (regra vidro-fosco-apps)
    // vidro mais firme atrás do texto (antes 0.42: a leitura dependia do papel de parede)
    color: Qt.alpha(backend.theme.bg, light ? 0.84 : 0.62)
    readonly property bool light: luminance(backend.theme.bg) > 0.5

    // escuro: textos secundários mais claros (o fundo deixa ver o papel de parede);
    // claro: os cinzas do próprio tema (já com contraste), senão o texto some no papel
    readonly property var t: light ? backend.theme
                                   : Object.assign({}, backend.theme, { fgSoft: "#e8e8e8", fgDim: "#c2c2c2", fgFaint: "#a3a3a3", s5: "#8a8a8a" })
    readonly property color glass: light ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.28)
    // Fonte da interface = a da casca (Ajustes › Fontes); o corpo dos e-mails continua em Inter
    readonly property string ui: (backend.theme.uiFont ?? "") !== "" && Qt.fontFamilies().indexOf(backend.theme.uiFont) >= 0 ? backend.theme.uiFont
                               : Qt.fontFamilies().indexOf("Inter") >= 0 ? "Inter" : "Geist"
    readonly property color onAccent: luminance(t.accent) > 0.6 ? "#000000" : "#ffffff"
    function luminance(c) { const k = Qt.color(c); return 0.2126 * k.r + 0.7152 * k.g + 0.0722 * k.b }
    readonly property int unreadTotal: backend.peopleUnread
    function avColor(seed) {
        const p = ["#ff9f0a", "#64d2ff", "#30d158", "#bf5af2", "#ff6482", "#ffd60a", "#5e9bff", "#a78bfa", "#40c8e0", "#ff8a65"]
        let h = 0
        for (let i = 0; i < (seed || "").length; i++) h = (h * 31 + seed.charCodeAt(i)) >>> 0
        return p[h % p.length]
    }
    readonly property var pileOrder: ["home", "avisos", "noticias", "recibos", "depois"]
    function cyclePile(d) {
        const v = backend.view
        const cur = v.kind === "home" ? "home" : (v.key || "home")
        let i = pileOrder.indexOf(cur); if (i < 0) i = 0
        i = (i + d + pileOrder.length) % pileOrder.length
        goPile(pileOrder[i])
    }
    function goPile(k) { mode = "list"; sel = 0; if (k === "home") backend.goHome(); else backend.openPile(k) }

    // ---------- estado ----------
    property string mode: "list"            // list | thread
    property int sel: 0
    property var current: null              // conversa aberta (threadLoaded)
    property string summary: ""
    property bool summarizing: false
    property string pendingSend: ""         // envio esperando o "desfazer"
    property var lastDraft: null
    readonly property bool modal: review.open || composer.open || palette.open || snoozer.open || help.open || tabEditor.open || snipEditor.open || searchBox.activeFocus
    readonly property var selThread: backend.threads.length ? backend.threads[Math.min(sel, backend.threads.length - 1)] : null
    readonly property string targetId: mode === "thread" && current ? current.id : (selThread ? selThread.id : "")

    function clampSel() { sel = Math.max(0, Math.min(sel, backend.threads.length - 1)) }
    function openSel() {
        if (!selThread) return
        current = { id: selThread.id, subject: selThread.subject, html: "", participants: selThread.from, starred: selThread.starred, loading: true }
        curSender = { addr: selThread.senderAddr || "", name: selThread.senderName || "", papel: selThread.papel || "" }
        summary = ""
        mode = "thread"
        backend.openThread(selThread.id)
    }
    function back() { mode = "list"; current = null; summary = ""; list.forceActiveFocus() }
    function move(d) {
        if (!backend.threads.length) return
        sel = Math.max(0, Math.min(backend.threads.length - 1, sel + d))
        list.positionViewAtIndex(sel, ListView.Contain)
        if (mode === "thread") openSel()
    }
    // depois de arquivar/adiar na conversa: vai para a próxima (ou volta para a lista)
    function afterRemove() {
        if (mode === "thread") {
            Qt.callLater(() => { clampSel(); if (backend.threads.length) openSel(); else back() })
        } else clampSel()
    }
    function act(kind) {
        const id = targetId
        if (!id) return
        if (kind === "archive") leave(id, () => { backend.archive(id); afterRemove() })
        else if (kind === "trash") leave(id, () => { backend.trash(id); afterRemove() })
        else if (kind === "spam") { backend.spam(id); afterRemove() }
        else if (kind === "star") {
            const on = mode === "thread" && current ? !current.starred : !(selThread && selThread.starred)
            backend.setStar(id, on)
            if (current) { const c = Object.assign({}, current); c.starred = on; current = c }
        }
        else if (kind === "unread") { backend.setUnread(id, true); if (mode === "thread") back() }
        else if (kind === "read") backend.setUnread(id, false)
        else if (kind === "snooze") snoozer.show(id)
        else if (kind === "later") leave(id, () => { backend.replyLater(id); afterRemove() })
        else if (kind === "keep") leave(id, () => { backend.keep(id); afterRemove() })
        else if (kind === "resolved") { backend.doneLater(id); afterRemove() }
        else if (kind === "reply" || kind === "all" || kind === "forward") {
            if (mode !== "thread") { openSel(); pendingReply = kind } else backend.prepareReply(id, kind)
        }
    }
    property string pendingReply: ""
    property string pendingSnippet: ""
    property string leavingId: ""          // linha saindo (animação ao arquivar)
    property var curSender: ({ addr: "", name: "" })
    function tagColor(papel) {
        return papel === "aluno" ? t.green : papel === "responsavel" ? t.cyan : (papel || "").indexOf("interessado") === 0 ? t.orange : t.blue
    }
    // ações que tiram da lista: na lista, a linha desliza para fora antes
    function leave(id, fn) {
        if (mode === "list") { leavingId = id; leaveTimer.fn = fn; leaveTimer.restart() } else fn()
    }
    Timer { id: leaveTimer; interval: 170; property var fn: null; onTriggered: { win.leavingId = ""; if (fn) fn() } }

    // ---------- sinais do backend ----------
    Connections {
        target: backend
        function onThreadLoaded(d) {
            if (!win.current || win.current.id !== d.id) return
            win.current = d
            web.loadHtml(d.html, "https://orbe.correio/")
            if (win.pendingReply) { backend.prepareReply(d.id, win.pendingReply); win.pendingReply = "" }
        }
        function onThreadsChanged() { win.clampSel() }
        function onToast(text, canUndo) { toast.show(text, canUndo ? "undo" : "") }
        function onReplyReady(r) {
            composer.start(r)
            if (win.pendingSnippet) {
                const sn = backend.snippets.find(x => x.atalho === win.pendingSnippet)
                if (sn) composer.setBody(sn.texto)
                win.pendingSnippet = ""
            }
        }
        function onSendState(id, st) {
            if (st === "pendente") { win.pendingSend = id; toast.show("Enviando…", "send", backend.undoSeconds) }
            else if (id === win.pendingSend && st !== "pendente") {
                win.pendingSend = ""
                if (st === "cancelado") { toast.show("Envio cancelado. O rascunho voltou.", ""); if (win.lastDraft) composer.restore(win.lastDraft) }
                else if (st === "erro" && win.lastDraft) composer.restore(win.lastDraft)      // o aviso com o motivo vem do backend
            }
        }
        function onAiResult(kind, text, err) {
            if (kind === "resumo") { win.summarizing = false; win.summary = err ? "Não consegui resumir agora. Tente de novo em instantes." : text }
            else composer.aiDone(text, err)
        }
    }

    // ---------- atalhos (desligados com janela/caixa aberta) ----------
    component Hk: Shortcut { enabled: !win.modal && backend.loggedIn; context: Qt.WindowShortcut }
    Hk { sequences: ["J", "Down"]; onActivated: win.move(1) }
    Hk { sequences: ["K", "Up"]; onActivated: win.move(-1) }
    Hk { sequences: ["Return", "O"]; onActivated: if (win.mode === "list") win.openSel() }
    Hk { sequences: ["Escape", "U"]; onActivated: if (win.mode === "thread") win.back(); else if (backend.view.kind !== "home") win.goPile("home") }
    Hk { sequence: "L"; onActivated: win.act(backend.view.key === "depois" ? "resolved" : "later") }
    Hk { sequence: "B"; onActivated: win.act(backend.view.key === "guardados" ? "resolved" : "keep") }
    Hk { sequence: "P"; onActivated: win.goPile("porteiro") }
    Hk { sequence: "Space"; onActivated: if (win.mode === "list") review.start() }
    Hk { sequence: "Y"; enabled: !win.modal && backend.view.key === "porteiro"; onActivated: if (win.selThread) backend.acceptSender(win.selThread.senderAddr) }
    Hk { sequence: "N"; enabled: !win.modal && backend.view.key === "porteiro"; onActivated: if (win.selThread) backend.blockSender(win.selThread.senderAddr) }
    Hk { sequence: "E"; onActivated: win.act("archive") }
    Hk { sequence: "Shift+E"; onActivated: if (win.targetId) backend.unarchive(win.targetId) }
    Hk { sequences: ["#", "Shift+3", "Delete"]; onActivated: win.act("trash") }
    Hk { sequence: "!"; onActivated: win.act("spam") }
    Hk { sequence: "S"; onActivated: win.act("star") }
    Hk { sequence: "Shift+U"; onActivated: win.act("unread") }
    Hk { sequence: "Shift+I"; onActivated: win.act("read") }
    Hk { sequence: "H"; onActivated: win.act("snooze") }
    Hk { sequence: "R"; onActivated: win.act("reply") }
    Hk { sequence: "A"; onActivated: win.act("all") }
    Hk { sequence: "F"; onActivated: win.act("forward") }
    Hk { sequence: "C"; onActivated: composer.start({ mode: "new" }) }
    Hk { sequence: "Z"; onActivated: win.undo() }
    Hk { sequences: ["/", "Ctrl+F"]; onActivated: searchBox.forceActiveFocus() }
    Hk { sequence: "Tab"; onActivated: win.cyclePile(1) }
    Hk { sequence: "Shift+Tab"; onActivated: win.cyclePile(-1) }
    Hk { sequence: "1"; onActivated: win.goPile("home") }
    Hk { sequence: "2"; onActivated: win.goPile("avisos") }
    Hk { sequence: "3"; onActivated: win.goPile("noticias") }
    Hk { sequence: "4"; onActivated: win.goPile("recibos") }
    Hk { sequence: "5"; onActivated: win.goPile("depois") }
    Hk { sequence: "6"; onActivated: win.goPile("guardados") }
    Hk { sequence: "G,I"; onActivated: win.goPile("home") }
    Hk { sequence: "G,E"; onActivated: backend.gotoView("inbox") }
    Hk { sequence: "G,S"; onActivated: backend.gotoView("starred") }
    Hk { sequence: "G,T"; onActivated: backend.gotoView("sent") }
    Hk { sequence: "G,H"; onActivated: backend.gotoView("snoozed") }
    Hk { sequence: "G,R"; onActivated: backend.gotoView("noreply") }
    Hk { sequence: "G,A"; onActivated: backend.gotoView("all") }
    Hk { sequence: "G,D"; onActivated: backend.gotoView("drafts") }
    Hk { sequence: "G,L"; onActivated: backend.gotoView("trash") }
    Hk { sequence: "I"; onActivated: win.summarize() }
    Hk { sequence: "Shift+O"; onActivated: if (win.targetId) backend.openInGmail(win.targetId) }
    Hk { sequence: "Shift+R"; onActivated: backend.syncAll() }
    Hk { sequences: ["?", "Shift+/"]; onActivated: help.open = true }
    Shortcut { sequences: ["Ctrl+K"]; enabled: backend.loggedIn && !composer.open; onActivated: palette.show() }
    Shortcut { sequence: "Ctrl+W"; onActivated: win.visible = false }

    function markPapel(p) {
        const addr = mode === "thread" ? curSender.addr : (selThread ? selThread.senderAddr : "")
        if (addr) backend.setPapel(addr, p)
    }
    function undo() {
        if (pendingSend) { backend.cancelSend(pendingSend); return }
        backend.undo()
    }
    function summarize() {
        if (mode !== "thread" || !current || !backend.aiAvailable) return
        summarizing = true; summary = ""
        backend.aiSummary(current.id)
    }

    // ================================================================ LOGIN
    Item {
        anchors.fill: parent
        visible: !backend.loggedIn
        Column {
            anchors.centerIn: parent
            spacing: 18
            Image { anchors.horizontalCenter: parent.horizontalCenter; source: backend.iconUrl; sourceSize: Qt.size(160, 160); width: 96; height: 96 }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Orbe Correio"; color: t.fg; font.family: win.ui; font.pixelSize: 30; font.weight: Font.Bold }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter; width: 420; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                text: "E-mail rápido, feito para o teclado. Entre com a sua conta Google: o navegador vai abrir para você autorizar."
                color: t.fgDim; font.family: win.ui; font.pixelSize: 14; lineHeight: 1.3
            }
            Btn { anchors.horizontalCenter: parent.horizontalCenter; text: "Entrar com Google"; primary: true; onClicked: backend.login() }
        }
    }

    // ================================================================ APP
    Item {
        anchors.fill: parent
        visible: backend.loggedIn

        // ---------- cabeçalho (estilo D: título grande, quase nada em volta) ----------
        Item {
            id: topbar
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: win.mode === "thread" ? 4 : 112
            clip: true
            readonly property bool home: backend.view.kind === "home"

            IconBtn {
                id: homeBtn
                visible: !topbar.home && win.mode !== "thread"
                anchors { left: parent.left; leftMargin: 40; verticalCenter: titleCol.verticalCenter }
                glyph: "←"; tip: win.mode === "thread" ? "Voltar (Esc)" : "Para você (Esc)"
                onClicked: win.mode === "thread" ? win.back() : backend.goHome()
            }
            Column {
                id: titleCol
                visible: win.mode !== "thread"
                anchors { left: parent.left; leftMargin: topbar.home ? 96 : 84; top: parent.top; topMargin: 28 }
                spacing: 2
                Column {
                    spacing: 6
                    Text {
                        text: topbar.home ? backend.day.greeting : backend.view.title
                        color: t.fg; font.family: win.ui; font.pixelSize: 30; font.weight: Font.ExtraBold
                        font.letterSpacing: -0.6
                    }
                    Text {
                        text: topbar.home ? win.daySummary()
                              : backend.view.kind === "pile" && backend.view.key === "porteiro" ? "remetentes novos: aceite (Y) ou bloqueie (N)"
                              : backend.threads.length + (backend.threads.length === 1 ? " conversa" : " conversas")
                        color: t.fgDim; font.family: win.ui; font.pixelSize: 14
                    }
                }
            }
            Row {
                visible: win.mode !== "thread"
                anchors { right: parent.right; rightMargin: 40; top: parent.top; topMargin: 30 }
                spacing: 10
                Rectangle {
                    id: searchWrap
                    width: searchBox.activeFocus || searchBox.text ? 340 : 200; height: 36; radius: 10
                    color: searchBox.activeFocus ? t.s2 : "transparent"
                    border.width: 1; border.color: searchBox.activeFocus ? t.s5 : t.s3
                    Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    CampoTexto {
                        id: searchBox
                        anchors { left: parent.left; leftMargin: 6; right: kbdSlash.left; verticalCenter: parent.verticalCenter }
                        placeholderText: "Buscar"
                        placeholderTextColor: t.fgDim
                        color: t.fg; font.family: win.ui; font.pixelSize: 13
                        background: null
                        onAccepted: { backend.search(text); win.mode = "list"; win.sel = 0; list.forceActiveFocus() }
                        Keys.onEscapePressed: { text = ""; list.forceActiveFocus(); if (backend.view.kind === "search") backend.goHome() }
                    }
                    Kbd { id: kbdSlash; text: "/"; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } }
                }
                Rectangle {
                    height: 36; radius: 10; width: cmdRow.implicitWidth + 20
                    color: cmdMa.containsMouse ? t.s2 : "transparent"
                    border.width: 1; border.color: t.s3
                    Row { id: cmdRow; anchors.centerIn: parent; spacing: 8
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Comandos"; color: t.fgDim; font.family: win.ui; font.pixelSize: 13 }
                        Kbd { anchors.verticalCenter: parent.verticalCenter; text: "Ctrl K" } }
                    MouseArea { id: cmdMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: palette.show() }
                }
                Btn { id: composeBtn; text: "Escrever"; hint: "C"; primary: true; onClicked: composer.start({ mode: "new" }) }
                Rectangle {
                    id: avatar
                    width: 36; height: 36; radius: 18; color: t.s2
                    Text { anchors.centerIn: parent; text: (backend.displayName || backend.account || "?").charAt(0).toUpperCase(); color: t.fg; font.family: win.ui; font.weight: Font.Bold; font.pixelSize: 14 }
                    Rectangle { visible: backend.loading; anchors { right: parent.right; top: parent.top } width: 9; height: 9; radius: 5; color: t.blue }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: accountMenu.open = !accountMenu.open }
                }
            }
        }

        // ---------- lista ----------
        Item {
            id: listArea
            anchors { left: parent.left; right: parent.right; top: topbar.bottom; bottom: parent.bottom }
            visible: win.mode === "list"
            readonly property bool home: backend.view.kind === "home"
            readonly property bool screening: backend.view.kind === "pile" && backend.view.key === "porteiro"

            // porteiro: remetentes novos que não parecem gente
            Rectangle {
                id: screenerBar
                visible: listArea.home && backend.screener.length > 0
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 96; rightMargin: 96 }
                height: visible ? 50 : 0
                radius: 14; color: win.glass; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                Text {
                    id: scrText
                    anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                    textFormat: Text.StyledText
                    text: "<b>" + backend.screener.length + (backend.screener.length === 1 ? " remetente novo</b> quer falar com você" : " remetentes novos</b> querem falar com você")
                    color: t.fgSoft; font.family: win.ui; font.pixelSize: 13
                }
                Row {
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    Repeater {
                        model: backend.screener.slice(0, 3)
                        Rectangle {
                            required property var modelData
                            height: 30; radius: 8; color: t.s2; width: Math.min(220, sn.implicitWidth + 20)
                            Text { id: sn; anchors.centerIn: parent; width: parent.width - 20; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; text: modelData.name; color: t.fg; font.family: win.ui; font.pixelSize: 12 }
                        }
                    }
                    Btn { text: "Ver"; hint: "P"; onClicked: { backend.openPile("porteiro"); win.sel = 0 } }
                }
            }

            ListView {
                id: list
                anchors { left: parent.left; right: parent.right; top: screenerBar.bottom; bottom: pilesRow.top; topMargin: screenerBar.visible ? 10 : 0; leftMargin: 76; rightMargin: 76 }
                clip: true
                focus: true
                model: backend.threads
                currentIndex: win.sel
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                section.property: listArea.home ? "group" : ""
                section.delegate: Text {
                    required property string section
                    width: list.width
                    leftPadding: 20; topPadding: section === "Novos" ? 6 : 22; bottomPadding: 8
                    text: section.toUpperCase()
                    color: t.fgFaint; font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.6
                }
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool isSel: index === win.sel
                    readonly property bool bright: modelData.unread
                    width: list.width; height: 60
                    readonly property bool leaving: win.leavingId === modelData.id
                    opacity: leaving ? 0 : 1
                    transform: Translate { x: row.leaving ? 80 : 0; Behavior on x { NumberAnimation { duration: 170; easing.type: Easing.InCubic } } }
                    Behavior on opacity { NumberAnimation { duration: 170 } }
                    Rectangle {
                        anchors.fill: parent
                        radius: 14
                        color: row.isSel ? Qt.rgba(1, 1, 1, 0.09) : rowHover.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                        Rectangle { visible: row.isSel; width: 3; radius: 2; height: 26; color: t.fg; anchors { left: parent.left; leftMargin: 0; verticalCenter: parent.verticalCenter } }
                    }
                    Rectangle {
                        id: av
                        anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                        width: 30; height: 30; radius: 15
                        color: row.bright ? win.avColor(modelData.senderAddr || modelData.from) : t.s3
                        Text { anchors.centerIn: parent; text: (modelData.senderName || modelData.from || "?").replace(/^eu → /, "").charAt(0).toUpperCase(); color: row.bright ? "#000000" : t.fgSoft; font.family: win.ui; font.pixelSize: 13; font.weight: Font.Bold }
                    }
                    Row {
                        id: fromT
                        anchors { left: av.right; leftMargin: 18; verticalCenter: parent.verticalCenter }
                        width: Math.min(340, list.width * 0.3)
                        spacing: 8
                        Text {
                            width: Math.min(implicitWidth, fromT.width - (fc.visible ? fc.width + 8 : 0))
                            text: modelData.from + (modelData.count > 1 ? " · " + modelData.count : "")
                            elide: Text.ElideRight
                            color: row.bright ? t.fg : t.fgDim
                            font.family: win.ui; font.pixelSize: 15; font.weight: row.bright ? Font.DemiBold : Font.Normal
                        }
                        Rectangle {
                            id: fc
                            readonly property string label: modelData.tag ? modelData.tag : (modelData.firstContact === true && modelData.kind === "pessoa" ? "novo" : "")
                            visible: label !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            height: 20; radius: 6; width: Math.min(fct.implicitWidth + 12, 250)
                            color: Qt.alpha(win.tagColor(modelData.papel), 0.18)
                            Text { id: fct; anchors.centerIn: parent; width: Math.min(implicitWidth, 238); elide: Text.ElideRight; text: fc.label; color: win.tagColor(modelData.papel); font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
                        }
                    }
                    Text {
                        anchors { left: fromT.right; leftMargin: 18; right: meta.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        textFormat: Text.StyledText
                        elide: Text.ElideRight
                        color: row.bright ? t.fg : t.fgDim
                        text: (row.bright ? "<b>" + win.esc(modelData.subject) + "</b>" : win.esc(modelData.subject))
                              + "<font color='" + (row.bright ? t.fgFaint : t.s5) + "'>&nbsp;&nbsp;&nbsp;" + win.esc(modelData.snippet) + "</font>"
                        font.family: win.ui; font.pixelSize: 15
                    }
                    Row {
                        id: meta
                        anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                        spacing: 10
                        Row {
                            visible: listArea.screening
                            spacing: 6
                            anchors.verticalCenter: parent.verticalCenter
                            Btn { text: "Aceitar"; hint: "Y"; onClicked: backend.acceptSender(modelData.senderAddr) }
                            Btn { text: "Bloquear"; hint: "N"; onClicked: backend.blockSender(modelData.senderAddr) }
                        }
                        Row {
                            visible: rowHover.hovered && !listArea.screening
                            spacing: 2
                            anchors.verticalCenter: parent.verticalCenter
                            IconBtn { glyph: "✓"; tip: "Arquivar (E)"; small: true; onClicked: { win.sel = row.index; win.act("archive") } }
                            IconBtn { glyph: "↩"; tip: "Responder depois (L)"; small: true; onClicked: { win.sel = row.index; win.act("later") } }
                            IconBtn { glyph: "◷"; tip: "Adiar (H)"; small: true; onClicked: { win.sel = row.index; win.act("snooze") } }
                        }
                        Text { visible: modelData.reminder; text: "⏰"; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                        Text { visible: modelData.starred; text: "★"; color: t.yellow; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            visible: !rowHover.hovered && !listArea.screening
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.when
                            color: row.bright ? t.fgSoft : t.fgFaint
                            font.family: win.ui; font.pixelSize: 13; font.weight: row.bright ? Font.DemiBold : Font.Normal
                        }
                    }
                    // HoverHandler não "perde" o mouse para os botões de dentro (MouseArea perdia e piscava)
                    HoverHandler { id: rowHover }
                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        z: -1
                        onClicked: { win.sel = row.index; win.openSel() }
                    }
                }
            }
            // caixa zerada (tela principal)
            Column {
                anchors.centerIn: list
                visible: backend.threads.length === 0 && listArea.home && !backend.loading
                spacing: 14
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Tudo em dia"; color: t.fg; font.family: win.ui; font.pixelSize: 34; font.weight: Font.ExtraBold; font.letterSpacing: -0.6 }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: backend.resolvedToday > 0 ? "Você resolveu " + backend.resolvedToday + (backend.resolvedToday === 1 ? " conversa hoje" : " conversas hoje") : "Ninguém esperando resposta"
                    color: t.fgDim; font.family: win.ui; font.pixelSize: 15
                }
                Item { width: 1; height: 18 }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 460; height: wodCol.implicitHeight + 40; radius: 20
                    color: t.s1; border.width: 1; border.color: t.s3
                    Column {
                        id: wodCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
                        spacing: 6
                        Text { text: "WORD OF THE DAY"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.6 }
                        Text { text: backend.wordOfDay.word; color: t.fg; font.family: win.ui; font.pixelSize: 28; font.weight: Font.Bold }
                        Text { text: backend.wordOfDay.meaning; color: t.fgSoft; font.family: win.ui; font.pixelSize: 14 }
                        Text { width: parent.width; wrapMode: Text.WordWrap; text: "“" + backend.wordOfDay.example + "”"; color: t.fgDim; font.family: win.ui; font.pixelSize: 14; font.italic: true; topPadding: 6 }
                    }
                }
            }
            // vazio
            Column {
                anchors.centerIn: list
                visible: backend.threads.length === 0 && !(listArea.home && !backend.loading)
                spacing: 10
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: backend.loading ? "…" : "✦"; color: t.fgFaint; font.pixelSize: 40 }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: backend.loading ? "Carregando…" : backend.view.kind === "search" ? "Nada encontrado" : "Nada por aqui"
                    color: t.fgSoft; font.family: win.ui; font.pixelSize: 17; font.weight: Font.Medium
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: false
                    text: ""
                    color: t.fgFaint; font.family: win.ui; font.pixelSize: 13
                }
            }

            // pilhas (só na tela principal)
            Row {
                id: pilesRow
                visible: listArea.home
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 96; rightMargin: 96; bottomMargin: visible ? 28 : 0 }
                height: visible ? 72 : 0
                spacing: 12
                Repeater {
                    model: backend.piles
                    Rectangle {
                        required property var modelData
                        required property int index
                        width: (pilesRow.width - 4 * 12) / 5; height: 72; radius: 16
                        color: modelData.outline ? (pma.containsMouse ? win.glass : "transparent") : (pma.containsMouse ? Qt.rgba(0, 0, 0, 0.42) : win.glass)
                        border.width: 1; border.color: modelData.outline ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.08)
                        Column {
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 16 }
                            spacing: 4
                            Item {
                                width: parent.width; height: 20
                                Text { width: parent.width - pcount.width - 6; elide: Text.ElideRight; text: modelData.title; color: t.fg; font.family: win.ui; font.pixelSize: 14; font.weight: Font.DemiBold }
                                Row {
                                    id: pcount
                                    anchors.right: parent.right
                                    spacing: 6
                                    Rectangle { visible: modelData.unread > 0; width: 7; height: 7; radius: 4; color: t.blue; anchors.verticalCenter: parent.verticalCenter }
                                    Text { text: modelData.count; color: t.fgSoft; font.family: win.ui; font.pixelSize: 13 }
                                }
                            }
                            Text { width: parent.width; text: modelData.hint; elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 12 }
                        }
                        MouseArea { id: pma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { backend.openPile(modelData.key); win.sel = 0 } }
                    }
                }
            }
            // ação de pilha
            Btn {
                visible: backend.view.kind === "pile" && !listArea.screening && backend.threads.length > 0
                anchors { right: parent.right; rightMargin: 96; bottom: parent.bottom; bottomMargin: 24 }
                text: "Arquivar todos"
                onClicked: backend.archiveAllHere()
            }
        }

        // ---------- conversa ----------
        Item {
            id: threadView
            anchors { left: parent.left; right: parent.right; top: topbar.bottom; bottom: parent.bottom }
            visible: win.mode === "thread"

            Item {
                id: thHead
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: thCol.implicitHeight + 28
                IconBtn {
                    id: backBtn
                    anchors { left: parent.left; leftMargin: 18; top: parent.top; topMargin: 16 }
                    glyph: "←"; tip: "Voltar (Esc)"
                    onClicked: win.back()
                }
                Column {
                    id: thCol
                    anchors { left: backBtn.right; leftMargin: 12; right: actions.left; rightMargin: 16; top: parent.top; topMargin: 14 }
                    spacing: 4
                    Text {
                        width: parent.width
                        text: win.current ? win.current.subject : ""
                        color: t.fg; font.family: win.ui; font.pixelSize: 21; font.weight: Font.Bold
                        wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: win.current ? (win.current.participants || "") + (win.current.count > 1 ? "  ·  " + win.current.count + " mensagens" : "") : ""
                        color: t.fgDim; font.family: win.ui; font.pixelSize: 13; elide: Text.ElideRight
                    }
                }
                Row {
                    id: actions
                    anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 16 }
                    spacing: 6
                    Btn { text: "Responder"; hint: "R"; onClicked: win.act("reply") }
                    Btn { text: "Todos"; hint: "A"; onClicked: win.act("all") }
                    Btn { text: "Encaminhar"; hint: "F"; onClicked: win.act("forward") }
                    IconBtn { glyph: "✓"; tip: "Arquivar (E)"; onClicked: win.act("archive") }
                    IconBtn { glyph: "◷"; tip: "Adiar (H)"; onClicked: win.act("snooze") }
                    IconBtn { glyph: win.current && win.current.starred ? "★" : "☆"; tip: "Estrela (S)"; glyphColor: win.current && win.current.starred ? t.yellow : t.fgSoft; onClicked: win.act("star") }
                    IconBtn { visible: backend.aiAvailable; glyph: "✦"; tip: "Resumir com IA (I)"; onClicked: win.summarize() }
                }
            }
            // ficha do remetente
            Item {
                id: fichaBox
                readonly property var f: { backend.threads; return win.mode === "thread" && win.curSender.addr ? backend.fichaFor(win.curSender.addr, win.curSender.name) : ({}) }
                readonly property string papel: f.papel || win.curSender.papel || ""
                readonly property bool lead: papel.indexOf("interessado") === 0
                visible: win.mode === "thread" && win.curSender.addr !== "" && win.curSender.addr !== backend.account
                anchors { left: parent.left; right: parent.right; top: thHead.bottom; leftMargin: Math.max(28, (parent.width - 860) / 2 + 28); rightMargin: Math.max(28, (parent.width - 860) / 2 + 28) }
                height: visible ? 44 : 0
                Row {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    Rectangle {
                        visible: (fichaBox.f.tag || "") !== "" || fichaBox.lead
                        anchors.verticalCenter: parent.verticalCenter
                        height: 24; radius: 7; width: ftag.implicitWidth + 16
                        color: Qt.alpha(win.tagColor(fichaBox.papel), 0.18)
                        Text { id: ftag; anchors.centerIn: parent; text: fichaBox.f.tag || "interessado"; color: win.tagColor(fichaBox.papel); font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (fichaBox.f.linhas || []).join("  ·  ")
                        color: t.fgDim; font.family: win.ui; font.pixelSize: 13
                    }
                }
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Btn { visible: fichaBox.lead; text: "Responder com experimental"; onClicked: { win.pendingSnippet = "experimental"; win.act("reply") } }
                    Btn { visible: fichaBox.lead; text: "Cadastrar no Gestão"; onClicked: backend.leadToGestao(win.current.id) }
                    Btn { visible: fichaBox.papel === "" || fichaBox.papel === "interessado?"; text: "É aluno"; onClicked: backend.setPapel(win.curSender.addr, "aluno") }
                    Btn { visible: fichaBox.papel === "" || fichaBox.papel === "interessado?"; text: "É responsável"; onClicked: backend.setPapel(win.curSender.addr, "responsavel") }
                    Btn { visible: fichaBox.papel === ""; text: "Interessado"; onClicked: backend.setPapel(win.curSender.addr, "interessado") }
                }
            }
            // resumo da IA
            Rectangle {
                id: sumBox
                anchors { left: parent.left; right: parent.right; top: fichaBox.bottom; leftMargin: Math.max(28, (parent.width - 860) / 2 + 28); rightMargin: Math.max(28, (parent.width - 860) / 2 + 28) }
                visible: win.summarizing || win.summary !== ""
                height: visible ? sumText.implicitHeight + 28 : 0
                radius: 14
                color: Qt.alpha(t.blue, 0.12)
                border.width: 1; border.color: Qt.alpha(t.blue, 0.35)
                Text {
                    id: sumText
                    anchors { left: parent.left; right: closeSum.left; top: parent.top; margins: 14 }
                    text: win.summarizing ? "✦  Resumindo…" : "✦  " + win.summary
                    color: t.fg; font.family: win.ui; font.pixelSize: 14; wrapMode: Text.WordWrap; lineHeight: 1.25
                }
                IconBtn { id: closeSum; small: true; glyph: "×"; anchors { right: parent.right; rightMargin: 8; top: parent.top; topMargin: 8 } onClicked: win.summary = "" }
            }
            WebEngineView {
                id: web
                anchors { left: parent.left; right: parent.right; top: sumBox.visible ? sumBox.bottom : fichaBox.bottom; bottom: parent.bottom; topMargin: sumBox.visible ? 4 : 0 }
                backgroundColor: "transparent"
                settings.javascriptCanOpenWindows: false
                settings.localContentCanAccessRemoteUrls: true
                settings.focusOnNavigationEnabled: false
                onNavigationRequested: req => {
                    const u = req.url.toString()
                    if (u.startsWith("https://orbe.correio/anexo/")) {
                        req.reject()
                        const p = u.substring(27).split("/")
                        backend.attachment(p[0], p[1], p.slice(2).join("/"), true)
                    } else if (req.navigationType === WebEngineNavigationRequest.LinkClickedNavigation) {
                        req.reject()
                        backend.openExternal(u)
                    }
                }
                onContextMenuRequested: r => pageMenu.abrir(r, web)
                onTooltipRequested: r => pageMenu.dica(r, web)
                onNewWindowRequested: req => {
                    const u = req.requestedUrl.toString()
                    if (u.startsWith("https://orbe.correio/anexo/")) {
                        const p = u.substring(27).split("/")
                        backend.attachment(p[0], p[1], p.slice(2).join("/"), true)
                    } else backend.openExternal(u)
                }
            }
            Text {
                anchors.centerIn: web
                visible: win.current && win.current.loading === true
                text: "Abrindo…"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 14
            }
        }
    }

    function daySummary() {
        const n = backend.peopleUnread
        let s = n > 0 ? n + (n === 1 ? " pessoa esperando" : " pessoas esperando") : "ninguém esperando"
        const up = backend.day.upcoming || []
        if (up.length) s += "  ·  " + (up.length === 1 ? "1 compromisso hoje, " : up.length + " compromissos hoje, ") + up.map(e => e.time).join(" e ")
        else if (backend.day.eventsToday > 0) s += "  ·  agenda de hoje concluída"
        return s
    }
    function esc(s) { return (s || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }

    // ================================================================ COMPONENTES
    component Btn: Rectangle {
        id: b
        property string text
        property string hint: ""
        property bool primary: false
        signal clicked()
        height: 34; radius: 10
        width: bl.implicitWidth + (hint ? bh.width + 8 : 0) + 26
        color: primary ? (bma.containsMouse ? Qt.lighter(t.accent, 0.9) : t.accent) : (bma.containsMouse ? t.s3 : t.s2)
        Behavior on color { ColorAnimation { duration: 120 } }
        Text {
            id: bl
            anchors { left: parent.left; leftMargin: 13; verticalCenter: parent.verticalCenter }
            text: b.text
            color: b.primary ? win.onAccent : t.fg
            font.family: win.ui; font.pixelSize: 14; font.weight: Font.DemiBold
        }
        Rectangle {
            id: bh
            visible: b.hint !== ""
            anchors { left: bl.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
            height: 18; width: Math.max(18, bht.implicitWidth + 8); radius: 5
            color: b.primary ? Qt.alpha(win.onAccent, 0.12) : t.s4
            Text { id: bht; anchors.centerIn: parent; text: b.hint; color: b.primary ? win.onAccent : t.fgDim; font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
        }
        MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
    component Kbd: Rectangle {
        property alias text: kt.text
        height: 20; radius: 5; width: kt.implicitWidth + 12
        color: t.s2
        Text { id: kt; anchors.centerIn: parent; color: t.fgSoft; font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
    }
    component IconBtn: Rectangle {
        id: ib
        property string glyph
        property string tip: ""
        property bool small: false
        property color glyphColor: t.fgSoft
        signal clicked()
        width: small ? 28 : 34; height: width; radius: small ? 8 : 10
        color: ima.containsMouse ? t.s3 : "transparent"
        Text { anchors.centerIn: parent; text: ib.glyph; color: ib.glyphColor; font.pixelSize: ib.small ? 14 : 17; font.family: win.ui }
        MouseArea { id: ima; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked() }
        ToolTip {
            visible: ib.tip !== "" && ima.containsMouse
            delay: 500
            text: ib.tip
            padding: 0
            contentItem: Text { leftPadding: 10; rightPadding: 10; topPadding: 6; bottomPadding: 6; text: ib.tip; color: t.fg; font.family: win.ui; font.pixelSize: 12 }
            background: Rectangle { radius: 9; color: t.s2; border.width: 1; border.color: t.s4 }
        }
    }
    component Field: CampoTexto {
        color: t.fg; font.family: win.ui; font.pixelSize: 14
        placeholderTextColor: t.fgFaint
        selectByMouse: true
        background: Rectangle { radius: 10; color: t.s2; border.width: parent.activeFocus ? 1 : 0; border.color: t.s5 }
        leftPadding: 12; rightPadding: 12; topPadding: 9; bottomPadding: 9
    }
    component Sheet: Rectangle {
        id: ov
        property bool open: false
        default property alias content: card.data
        property alias card: card
        property int cardWidth: 560
        anchors.fill: parent
        color: Qt.alpha("#000000", 0.45)
        visible: opacity > 0
        opacity: open ? 1 : 0
        z: 50
        Behavior on opacity { NumberAnimation { duration: 140 } }
        MouseArea { anchors.fill: parent; onClicked: ov.open = false }
        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.14
            width: Math.min(ov.cardWidth, parent.width - 40)
            height: childrenRect.height
            radius: 18
            color: t.s1
            border.width: 1; border.color: t.s3
            scale: ov.open ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }
        }
    }

    // ---------- menu da conta ----------
    Rectangle {
        id: accountMenu
        property bool open: false
        visible: open
        z: 60
        anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 56 }
        width: 290; height: amCol.implicitHeight + 16; radius: 14
        color: t.s1; border.width: 1; border.color: t.s3
        Column {
            id: amCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            spacing: 2
            Text { leftPadding: 10; topPadding: 6; bottomPadding: 6; text: backend.displayName + "\n" + backend.account; color: t.fgSoft; font.family: win.ui; font.pixelSize: 13; lineHeight: 1.2 }
            MenuRow { text: "Editar abas"; onClicked: { accountMenu.open = false; tabEditor.show() } }
            MenuRow { text: "Respostas prontas"; onClicked: { accountMenu.open = false; snipEditor.show() } }
            MenuRow { text: "Atalhos do teclado   ?"; onClicked: { accountMenu.open = false; help.open = true } }
            MenuRow { text: "Abrir no Gmail"; onClicked: { accountMenu.open = false; backend.openExternal("https://mail.google.com/") } }
            MenuRow { text: backend.soundsOn ? "Sons: ligados" : "Sons: desligados"; onClicked: backend.setSounds(!backend.soundsOn) }
            MenuRow { text: "Sair da conta"; danger: true; onClicked: { accountMenu.open = false; backend.logout() } }
        }
    }
    component MenuRow: Rectangle {
        id: mr
        property string text
        property bool danger: false
        signal clicked()
        width: parent ? parent.width : 200; height: 34; radius: 8
        color: mrma.containsMouse ? t.s3 : "transparent"
        Text { anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } text: mr.text; color: mr.danger ? t.red : t.fg; font.family: win.ui; font.pixelSize: 14 }
        MouseArea { id: mrma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mr.clicked() }
    }

    // ================================================================ ESCREVER
    Rectangle {
        id: composer
        property bool open: false
        property string mode: "new"
        property string threadId: ""
        property var files: []
        property int remindDays: 0
        property bool showCc: false
        property bool aiBusy: false
        property bool scheduling: false
        z: 40
        visible: open
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 20; bottomMargin: 20 }
        width: Math.min(680, parent.width - 40)
        height: Math.min(parent.height - 100, 600)
        radius: 18
        color: t.s1
        border.width: 1; border.color: t.s4

        // ---- rascunho: guardado enquanto escreve (por conversa), volta ao reabrir;
        // fechar (Esc/×) nunca perde o texto
        readonly property string draftKey: (mode === "new" || mode === "forward" || !threadId) ? mode : "t:" + threadId
        property string beforeAi: ""            // o texto antes da IA (para "Voltar ao meu texto")
        function hasText() { return body.text.trim() !== "" || (mode === "new" && (toF.text.trim() !== "" || subjF.text.trim() !== "")) }
        function saveNow() { if (open || hasText()) backend.saveDraft(draftKey, hasText() ? JSON.stringify(draft(0)) : "") }
        Timer { id: draftSave; interval: 1200; onTriggered: composer.saveNow() }
        function start(r) {
            mode = r.mode || "new"
            threadId = r.threadId || ""
            toF.text = r.to || ""
            ccF.text = r.cc || ""
            bccF.text = ""
            showCc = (r.cc || "") !== ""
            subjF.text = r.subject || ""
            body.text = ""
            files = []
            remindDays = 0
            aiPrompt.visible = false
            scheduling = false
            beforeAi = ""
            open = true
            // havia um rascunho desta conversa: volta para ele
            const saved = backend.loadDraft(draftKey)
            if (saved) { try { const d = JSON.parse(saved); if ((d.body || "").trim() !== "" || (d.to || "") !== "") { restore(d); toast.show("Rascunho recuperado", ""); return } } catch (e) {} }
            if (mode === "new" || mode === "forward") toF.forceActiveFocus(); else body.forceActiveFocus()
        }
        function restore(d) {
            mode = d.mode; threadId = d.threadId || ""; toF.text = d.to; ccF.text = d.cc; bccF.text = d.bcc
            showCc = d.cc !== "" || d.bcc !== ""; subjF.text = d.subject; body.text = d.body; files = d.files; remindDays = d.remindDays
            open = true; body.forceActiveFocus()
        }
        function draft(when) {
            return { mode: mode, threadId: threadId, to: toF.text, cc: ccF.text, bcc: bccF.text, subject: subjF.text,
                     body: body.text, files: files, remindDays: remindDays, when: when || 0 }
        }
        function send(when) {
            const d = draft(when)
            const id = backend.send(d)
            if (id === "") return
            win.lastDraft = d
            draftSave.stop(); backend.saveDraft(draftKey, "")     // enviado: o rascunho guardado sai (se falhar, volta)
            beforeAi = ""
            open = false
            list.forceActiveFocus()
        }
        function close() {
            draftSave.stop()
            if (hasText()) { saveNow(); toast.show("Rascunho guardado · abra a conversa de novo para continuar", "") }
            else backend.saveDraft(draftKey, "")
            open = false; list.forceActiveFocus()
        }
        function setBody(txt) {
            body.text = txt
            const k = txt.indexOf("["), e = k >= 0 ? txt.indexOf("]", k) : -1
            body.forceActiveFocus()
            if (k >= 0 && e > k) body.select(k, e + 1); else body.cursorPosition = txt.length
        }
        function aiDone(text, err) {
            aiBusy = false
            aiPrompt.visible = false
            if (err) { toast.show("A IA não respondeu agora. Seu texto continua aí.", ""); body.forceActiveFocus(); return }
            beforeAi = body.text                    // dá para voltar ao seu texto (faixa acima do corpo)
            body.text = text
            body.forceActiveFocus()
        }

        Shortcut { sequences: ["Ctrl+Return", "Ctrl+Enter"]; enabled: composer.open; onActivated: composer.send(0) }
        Shortcut { sequences: ["Ctrl+Shift+Return", "Ctrl+Shift+Enter"]; enabled: composer.open; onActivated: { composer.scheduling = true; schedF.forceActiveFocus() } }
        Shortcut { sequence: "Ctrl+J"; enabled: composer.open && backend.aiAvailable; onActivated: { aiPrompt.visible = true; aiPrompt.forceActiveFocus() } }
        Shortcut { sequence: "Ctrl+Shift+R"; enabled: composer.open; onActivated: composer.remindDays = ({0: 1, 1: 3, 3: 7, 7: 0})[composer.remindDays] }
        Shortcut { sequence: "Ctrl+Shift+A"; enabled: composer.open; onActivated: composer.attach() }
        Shortcut { sequence: "Escape"; enabled: composer.open && !snipPop.visible && !sugPop.visible; onActivated: composer.close() }

        function attach() { backend.pickFiles() }
        Connections { target: backend; function onFilesPicked(f) { composer.files = composer.files.concat(f) } }

        Text {
            id: compTitle
            anchors { left: parent.left; leftMargin: 20; top: parent.top; topMargin: 16 }
            text: ({ new: "Nova mensagem", reply: "Responder", all: "Responder a todos", forward: "Encaminhar" })[composer.mode]
            color: t.fg; font.family: win.ui; font.pixelSize: 15; font.weight: Font.Bold
        }
        IconBtn { anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 10 } glyph: "×"; tip: "Fechar (Esc)"; onClicked: composer.close() }

        Column {
            id: hdrs
            anchors { left: parent.left; right: parent.right; top: compTitle.bottom; margins: 16; topMargin: 12 }
            spacing: 8
            Row {
                width: parent.width; spacing: 8
                Field {
                    id: toF
                    width: parent.width - ccToggle.width - 8
                    placeholderText: "Para"
                    onTextEdited: sugPop.update(toF)
                    KeyNavigation.tab: composer.showCc ? ccF : subjF
                    Keys.onDownPressed: sugPop.step(1)
                    Keys.onUpPressed: sugPop.step(-1)
                    Keys.onReturnPressed: event => { if (sugPop.visible) sugPop.pick(); else event.accepted = false }
                }
                Btn { id: ccToggle; text: "Cc/Cco"; onClicked: composer.showCc = !composer.showCc }
            }
            Field { id: ccF; visible: composer.showCc; width: parent.width; placeholderText: "Cc"; onTextEdited: sugPop.update(ccF); Keys.onReturnPressed: event => { if (sugPop.visible) sugPop.pick(); else event.accepted = false } }
            Field { id: bccF; visible: composer.showCc; width: parent.width; placeholderText: "Cco"; onTextEdited: sugPop.update(bccF); Keys.onReturnPressed: event => { if (sugPop.visible) sugPop.pick(); else event.accepted = false } }
            Field { id: subjF; width: parent.width; placeholderText: "Assunto"; KeyNavigation.tab: body; Keys.onReturnPressed: body.forceActiveFocus() }
        }

        Rectangle {
            id: bodyBox
            anchors { left: parent.left; right: parent.right; top: hdrs.bottom; bottom: footer.top; margins: 16; topMargin: 10; bottomMargin: 10 }
            radius: 12; color: t.s2
            // depois da IA: faixa para voltar ao texto que você tinha escrito
            Row {
                z: 2
                visible: composer.beforeAi !== ""
                anchors { right: parent.right; top: parent.top; margins: 8 }
                spacing: 6
                Btn { text: "Voltar ao meu texto"; onClicked: { body.text = composer.beforeAi; composer.beforeAi = ""; body.forceActiveFocus() } }
                Btn { text: "Manter a da IA"; onClicked: composer.beforeAi = "" }
            }
            ScrollView {
                anchors.fill: parent
                anchors.margins: 4
                AreaTexto {
                    id: body
                    objectName: "composeBody"
                    wrapMode: TextArea.Wrap
                    color: t.fg; font.family: win.ui; font.pixelSize: 15
                    placeholderText: composer.mode === "new" ? "Escreva…   ( ; para respostas prontas · Ctrl+J para a IA )" : "Escreva a resposta…   ( ; respostas prontas · Ctrl+J IA )"
                    placeholderTextColor: t.fgFaint
                    selectByMouse: true
                    background: null
                    onTextChanged: { snipPop.update(); if (composer.open) draftSave.restart() }
                    onCursorPositionChanged: snipPop.update()
                    Keys.onPressed: event => {
                        if (!snipPop.visible) return
                        if (event.key === Qt.Key_Down) { snipPop.step(1); event.accepted = true }
                        else if (event.key === Qt.Key_Up) { snipPop.step(-1); event.accepted = true }
                        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { snipPop.insert(); event.accepted = true }
                        else if (event.key === Qt.Key_Escape) { snipPop.dismissed = body.cursorPosition; snipPop.update(); event.accepted = true }
                    }
                }
            }
            // linha da IA
            Field {
                id: aiPrompt
                visible: false
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
                placeholderText: composer.aiBusy ? "✦ Escrevendo…" : "✦ O que dizer? (ex.: aceito, mas só às 15h) · Enter"
                enabled: !composer.aiBusy
                background: Rectangle { radius: 10; color: t.s3; border.width: 1; border.color: Qt.alpha(t.blue, 0.5) }
                onAccepted: {
                    composer.aiBusy = true
                    backend.aiDraft(composer.mode === "new" || composer.mode === "forward" ? "" : composer.threadId, text, body.text)
                    text = ""          // a linha continua à vista com "✦ Escrevendo…" até a IA responder
                }
                Keys.onEscapePressed: { visible = false; body.forceActiveFocus() }
            }
        }

        // rodapé
        Item {
            id: footer
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
            height: footCol.implicitHeight
            Column {
                id: footCol
                width: parent.width
                spacing: 8
                Flow {
                    width: parent.width; spacing: 6
                    visible: composer.files.length > 0
                    Repeater {
                        model: composer.files
                        Rectangle {
                            required property string modelData
                            required property int index
                            height: 28; radius: 8; color: t.s3; width: fl.implicitWidth + 36
                            Text { id: fl; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } text: "📎 " + modelData.split("/").pop(); color: t.fg; font.family: win.ui; font.pixelSize: 13 }
                            Text { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } text: "×"; color: t.fgDim
                                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: { const f = composer.files.slice(); f.splice(index, 1); composer.files = f } } }
                        }
                    }
                }
                Row {
                    visible: composer.scheduling
                    spacing: 8
                    Field {
                        id: schedF
                        width: 260
                        placeholderText: "Quando? amanhã 8h, sexta 14:30, 25/11 9h"
                        onAccepted: { const w = backend.parseWhen(text); if (w > 0) { composer.send(w); text = "" } }
                        Keys.onEscapePressed: { composer.scheduling = false; body.forceActiveFocus() }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property int w: backend.parseWhen(schedF.text)
                        text: schedF.text === "" ? "" : w > 0 ? "→ " + backend.describeWhen(w) : "não entendi a data"
                        color: w > 0 ? t.fgSoft : t.red; font.family: win.ui; font.pixelSize: 13
                    }
                }
                Row {
                    width: parent.width
                    spacing: 8
                    Btn { text: "Enviar"; hint: "Ctrl+↵"; primary: true; onClicked: composer.send(0) }
                    Btn { text: "Enviar depois"; onClicked: { composer.scheduling = !composer.scheduling; if (composer.scheduling) schedF.forceActiveFocus() } }
                    Btn {
                        text: composer.remindDays ? "⏰ Lembrar em " + composer.remindDays + "d" : "⏰ Lembrar"
                        onClicked: composer.remindDays = ({0: 1, 1: 3, 3: 7, 7: 0})[composer.remindDays]
                        ToolTip.visible: false
                    }
                    IconBtn { glyph: "📎"; tip: "Anexar (Ctrl+Shift+A)"; onClicked: composer.attach() }
                    IconBtn { visible: backend.aiAvailable; glyph: "✦"; tip: "Escrever com IA (Ctrl+J)"; onClicked: { aiPrompt.visible = true; aiPrompt.forceActiveFocus() } }
                }
            }
        }

        // sugestões de contatos
        Rectangle {
            id: sugPop
            property var items: []
            property int idx: 0
            property var field: null
            visible: items.length > 0 && field !== null && field.activeFocus
            z: 5
            x: field ? field.mapToItem(composer, 0, 0).x : 0
            y: field ? field.mapToItem(composer, 0, field.height + 4).y : 0
            width: field ? field.width : 300
            height: sugCol.implicitHeight + 8
            radius: 10; color: t.s3; border.width: 1; border.color: t.s4
            function token(f) { const parts = f.text.split(","); return parts[parts.length - 1].trim() }
            function update(f) { field = f; const tk = token(f); items = tk.length >= 1 ? backend.suggest(tk) : []; idx = 0 }
            function step(d) { if (items.length) idx = (idx + d + items.length) % items.length }
            function pick() {
                if (!field || !items.length) return
                const parts = field.text.split(",")
                parts[parts.length - 1] = " " + items[idx].label
                field.text = parts.join(",").replace(/^\s+/, "") + ", "
                items = []
            }
            Column {
                id: sugCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                Repeater {
                    model: sugPop.items
                    Rectangle {
                        required property var modelData
                        required property int index
                        width: parent.width; height: 30; radius: 7
                        color: index === sugPop.idx ? t.s5 : "transparent"
                        Text { anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } text: modelData.label; color: t.fg; font.family: win.ui; font.pixelSize: 13; elide: Text.ElideRight; width: parent.width - 20 }
                        MouseArea { anchors.fill: parent; onClicked: { sugPop.idx = index; sugPop.pick() } }
                    }
                }
            }
        }

        // respostas prontas (;atalho)
        Rectangle {
            id: snipPop
            property var items: []
            property int idx: 0
            property int start: -1
            property int dismissed: -1
            visible: items.length > 0 && body.activeFocus
            z: 5
            x: bodyBox.x + 16
            y: Math.min(bodyBox.y + body.cursorRectangle.y + 34, composer.height - height - 70)
            width: 380
            height: snipCol.implicitHeight + 8
            radius: 10; color: t.s3; border.width: 1; border.color: t.s4
            function update() {
                const pos = body.cursorPosition
                const before = body.text.substring(0, pos)
                const m = before.match(/(^|\s);([\w\-áéíóúãõç]*)$/i)
                if (!m || dismissed === pos) { items = []; start = -1; return }
                start = pos - m[2].length - 1
                const q = m[2].toLowerCase()
                items = backend.snippets.filter(s => s.atalho.indexOf(q) >= 0 || s.texto.toLowerCase().indexOf(q) >= 0).slice(0, 6)
                idx = Math.min(idx, Math.max(0, items.length - 1))
            }
            function step(d) { if (items.length) idx = (idx + d + items.length) % items.length }
            function insert() {
                if (!items.length || start < 0) return
                const s = items[idx]
                const pos = body.cursorPosition
                body.remove(start, pos)
                body.insert(start, s.texto)
                items = []
                // pula para o primeiro [campo] para completar
                const k = body.text.indexOf("[", start)
                const e = k >= 0 ? body.text.indexOf("]", k) : -1
                if (k >= 0 && e > k && k < start + s.texto.length) body.select(k, e + 1)
            }
            Column {
                id: snipCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                Repeater {
                    model: snipPop.items
                    Rectangle {
                        required property var modelData
                        required property int index
                        width: parent.width; height: 44; radius: 7
                        color: index === snipPop.idx ? t.s5 : "transparent"
                        Column {
                            anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            Text { text: ";" + modelData.atalho; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Text { width: parent.width; text: modelData.texto.replace(/\n/g, " "); color: t.fgDim; font.family: win.ui; font.pixelSize: 12; elide: Text.ElideRight }
                        }
                        MouseArea { anchors.fill: parent; onClicked: { snipPop.idx = index; snipPop.insert(); body.forceActiveFocus() } }
                    }
                }
            }
        }
    }

    // ================================================================ PALETA (Ctrl+K)
    Sheet {
        id: palette
        cardWidth: 600
        property var all: []
        property int idx: 0
        readonly property var shown: {
            const q = palQ.text.toLowerCase().trim()
            if (!q) return all
            return all.filter(c => (c.label + " " + (c.keys || "")).toLowerCase().indexOf(q) >= 0)
        }
        function show() {
            const c = [
                { label: "Escrever e-mail", keys: "C", run: () => composer.start({ mode: "new" }) },
                { label: "Responder", keys: "R", run: () => win.act("reply") },
                { label: "Responder a todos", keys: "A", run: () => win.act("all") },
                { label: "Encaminhar", keys: "F", run: () => win.act("forward") },
                { label: "Arquivar", keys: "E", run: () => win.act("archive") },
                { label: "Adiar…", keys: "H", run: () => win.act("snooze") },
                { label: "Responder depois", keys: "L", run: () => win.act("later") },
                { label: "Guardar para consulta", keys: "B", run: () => win.act("keep") },
                { label: "Ir para Para você", keys: "1", run: () => win.goPile("home") },
                { label: "Abrir Avisos", keys: "2", run: () => win.goPile("avisos") },
                { label: "Abrir Notícias", keys: "3", run: () => win.goPile("noticias") },
                { label: "Abrir Recibos", keys: "4", run: () => win.goPile("recibos") },
                { label: "Abrir Responder depois", keys: "5", run: () => win.goPile("depois") },
                { label: "Abrir Guardados", keys: "6", run: () => win.goPile("guardados") },
                { label: "Abrir Porteiro (remetentes novos)", keys: "P", run: () => win.goPile("porteiro") },
                { label: "Arquivar todos desta pilha", keys: "", run: () => backend.archiveAllHere() },
                { label: "Revisar um por um", keys: "Espaço", run: () => review.start() },
                { label: "Marcar remetente como aluno", keys: "", run: () => win.markPapel("aluno") },
                { label: "Marcar remetente como responsável", keys: "", run: () => win.markPapel("responsavel") },
                { label: "Marcar remetente como interessado", keys: "", run: () => win.markPapel("interessado") },
                { label: "Tirar marcação do remetente", keys: "", run: () => win.markPapel("") },
                { label: "Responder com a aula experimental", keys: "", run: () => { win.pendingSnippet = "experimental"; win.act("reply") } },
                { label: "Cadastrar remetente no Gestão", keys: "", run: () => win.targetId && backend.leadToGestao(win.targetId) },
                { label: backend.soundsOn ? "Desligar sons" : "Ligar sons", keys: "", run: () => backend.setSounds(!backend.soundsOn) },
                { label: "Aceitar este remetente (sempre em Para você)", keys: "Y", run: () => win.selThread && backend.acceptSender(win.selThread.senderAddr) },
                { label: "Bloquear este remetente", keys: "N", run: () => win.selThread && backend.blockSender(win.selThread.senderAddr) },
                { label: "Estrela", keys: "S", run: () => win.act("star") },
                { label: "Marcar como não lido", keys: "Shift+U", run: () => win.act("unread") },
                { label: "Mover para a lixeira", keys: "#", run: () => win.act("trash") },
                { label: "Marcar como spam", keys: "!", run: () => win.act("spam") },
                { label: "Marcar como importante", keys: "", run: () => win.targetId && backend.setImportant(win.targetId, true) },
                { label: "Lembrar se ninguém responder em 3 dias", keys: "", run: () => win.targetId && backend.remindIfNoReply(win.targetId, 3) },
                { label: "Cancelar lembrete desta conversa", keys: "", run: () => win.targetId && backend.cancelReminder(win.targetId) },
                { label: "Resumir conversa com IA", keys: "I", run: () => win.summarize() },
                { label: "Abrir no Gmail", keys: "Shift+O", run: () => win.targetId && backend.openInGmail(win.targetId) },
                { label: "Desfazer", keys: "Z", run: () => win.undo() },
                { label: "Buscar", keys: "/", run: () => searchBox.forceActiveFocus() },
                { label: "Atualizar", keys: "Shift+R", run: () => backend.syncAll() },
                { label: "Editar abas", keys: "", run: () => tabEditor.show() },
                { label: "Respostas prontas", keys: "", run: () => snipEditor.show() },
                { label: "Atalhos do teclado", keys: "?", run: () => help.open = true },
            ]
            backend.tabs.forEach((tb, i) => c.push({ label: "Busca salva: " + tb.name, keys: "", run: () => { backend.selectTab(i); win.back() } }))
            const vk = { inbox: "G I", starred: "G S", sent: "G T", snoozed: "G H", noreply: "G R", all: "G A", drafts: "G D", trash: "G L", spam: "" }
            backend.views.forEach(v => c.push({ label: "Ir para " + v.title, keys: vk[v.key] || "", run: () => { backend.gotoView(v.key); win.back() } }))
            backend.scheduled.forEach(s => c.push({ label: "Cancelar envio agendado: " + s.subject + " (" + s.when + ")", keys: "", run: () => backend.cancelSend(s.id) }))
            all = c; idx = 0; palQ.text = ""; open = true; palQ.forceActiveFocus()
        }
        function runSel() {
            const c = shown[idx]
            open = false
            list.forceActiveFocus()
            if (c) c.run()
        }
        Column {
            width: palette.card.width
            Field {
                id: palQ
                width: parent.width
                placeholderText: "Digite um comando…"
                font.pixelSize: 16
                background: Rectangle { color: "transparent" }
                leftPadding: 20; topPadding: 18; bottomPadding: 14
                onTextChanged: palette.idx = 0
                Keys.onDownPressed: palette.idx = Math.min(palette.shown.length - 1, palette.idx + 1)
                Keys.onUpPressed: palette.idx = Math.max(0, palette.idx - 1)
                Keys.onReturnPressed: palette.runSel()
                Keys.onEscapePressed: { palette.open = false; list.forceActiveFocus() }
            }
            Rectangle { width: parent.width; height: 1; color: t.s3 }
            ListView {
                id: palList
                width: parent.width
                height: Math.min(contentHeight, 420) + 12
                topMargin: 6; bottomMargin: 6
                clip: true
                model: palette.shown
                currentIndex: palette.idx
                onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    x: 6; width: palList.width - 12; height: 38; radius: 9
                    color: index === palette.idx ? t.s3 : "transparent"
                    Text { anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter } text: modelData.label; color: t.fg; font.family: win.ui; font.pixelSize: 14; elide: Text.ElideRight; width: parent.width - 120 }
                    Text { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: modelData.keys; color: t.fgDim; font.family: win.ui; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: palette.idx = index; onClicked: palette.runSel() }
                }
            }
        }
    }

    // ================================================================ ADIAR (H)
    Sheet {
        id: snoozer
        cardWidth: 440
        property string tid: ""
        property var opts: []
        function show(id) { tid = id; opts = backend.snoozeOptions(); snzQ.text = ""; open = true; snzQ.forceActiveFocus() }
        function pick(ts) { open = false; backend.snooze(tid, ts); list.forceActiveFocus(); if (!review.open) win.afterRemove() }
        Column {
            width: snoozer.card.width
            padding: 8
            Text { leftPadding: 14; topPadding: 10; bottomPadding: 8; text: "Adiar até…"; color: t.fg; font.family: win.ui; font.pixelSize: 16; font.weight: Font.Bold }
            Repeater {
                model: snoozer.opts
                Rectangle {
                    required property var modelData
                    required property int index
                    width: snoozer.card.width - 16; height: 40; radius: 9
                    color: sma.containsMouse ? t.s3 : "transparent"
                    Rectangle { anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } width: 22; height: 22; radius: 6; color: t.s4
                        Text { anchors.centerIn: parent; text: index + 1; color: t.fgSoft; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold } }
                    Text { anchors { left: parent.left; leftMargin: 46; verticalCenter: parent.verticalCenter } text: modelData.label; color: t.fg; font.family: win.ui; font.pixelSize: 14 }
                    Text { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: modelData.hint; color: t.fgDim; font.family: win.ui; font.pixelSize: 13 }
                    MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; onClicked: snoozer.pick(modelData.time) }
                }
            }
            Item { width: 1; height: 6 }
            Field {
                id: snzQ
                x: 8; width: snoozer.card.width - 32
                placeholderText: "ou escreva: amanhã 14h, sexta 9:30, 3 dias"
                Keys.onPressed: event => {
                    if (text === "" && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                        const i = event.key - Qt.Key_1
                        if (i < snoozer.opts.length) { snoozer.pick(snoozer.opts[i].time); event.accepted = true }
                    }
                }
                onAccepted: { const w = backend.parseWhen(text); if (w > 0) snoozer.pick(w) }
                Keys.onEscapePressed: { snoozer.open = false; list.forceActiveFocus() }
            }
            Text {
                leftPadding: 16; topPadding: 6; bottomPadding: 10
                readonly property int w: backend.parseWhen(snzQ.text)
                text: snzQ.text === "" ? "Teclas 1 a " + snoozer.opts.length + " escolhem direto" : w > 0 ? "→ " + backend.describeWhen(w) : "não entendi a data"
                color: snzQ.text !== "" && w <= 0 ? t.red : t.fgDim; font.family: win.ui; font.pixelSize: 13
            }
        }
    }

    // ================================================================ AJUDA (?)
    Sheet {
        id: help
        cardWidth: 760
        Shortcut { sequence: "Escape"; enabled: help.open; onActivated: help.open = false }
        Column {
            width: help.card.width
            padding: 22
            spacing: 14
            Text { text: "Atalhos do teclado"; color: t.fg; font.family: win.ui; font.pixelSize: 19; font.weight: Font.Bold }
            Grid {
                columns: 2; columnSpacing: 40; rowSpacing: 7
                Repeater {
                    model: [
                        ["J / K", "próxima / anterior"], ["Enter", "abrir conversa"],
                        ["Esc", "voltar (até \"Para você\")"], ["Tab · 1–6", "Para você e as pilhas"],
                        ["L", "responder depois"], ["B", "guardar para consulta"],
                        ["P", "porteiro (remetentes novos)"], ["Y / N", "aceitar / bloquear remetente"],
                        ["Espaço", "revisar um por um"], ["Ctrl+K", "marcar aluno / responsável"],
                        ["E", "arquivar (Shift+E desfaz arquivar)"], ["H", "adiar"],
                        ["R / A / F", "responder / todos / encaminhar"], ["C", "escrever"],
                        ["S", "estrela"], ["Shift+U", "marcar como não lido"],
                        ["#", "lixeira"], ["!", "spam"],
                        ["Z", "desfazer (inclusive envio)"], ["/", "buscar (operadores do Gmail)"],
                        ["Ctrl+K", "todos os comandos"], ["I", "resumir com IA"],
                        ["G I · G E · G S · G T", "para você · entrada toda · estrela · enviados"], ["G H · G R · G A", "adiados · sem resposta · todos"],
                        ["Ctrl+Enter", "enviar"], ["Ctrl+Shift+Enter", "enviar depois"],
                        ["; atalho", "resposta pronta"], ["Ctrl+J", "escrever com IA"],
                        ["Ctrl+Shift+R", "lembrar se não responderem"], ["Ctrl+Shift+A", "anexar"],
                    ]
                    Row {
                        required property var modelData
                        spacing: 12
                        Rectangle { width: 130; height: 24; radius: 6; color: t.s3
                            Text { anchors.centerIn: parent; text: modelData[0]; color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold } }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: modelData[1]; color: t.fgSoft; font.family: win.ui; font.pixelSize: 13; width: 200; elide: Text.ElideRight }
                    }
                }
            }
        }
    }

    // ================================================================ EDITAR ABAS
    Sheet {
        id: tabEditor
        cardWidth: 720
        property var rows: []
        function show() { rows = backend.tabs.map(t => ({ name: t.name, q: t.q, notify: t.notify })); open = true }
        Shortcut { sequence: "Escape"; enabled: tabEditor.open; onActivated: tabEditor.open = false }
        Column {
            width: tabEditor.card.width
            padding: 20
            spacing: 10
            Text { text: "Abas da caixa de entrada"; color: t.fg; font.family: win.ui; font.pixelSize: 18; font.weight: Font.Bold }
            Text { width: tabEditor.card.width - 40; wrapMode: Text.WordWrap; text: "Cada aba é uma busca do Gmail (ex.: in:inbox from:escola.com, in:inbox label:Alunos). O sino avisa quando chega e-mail novo nela."; color: t.fgDim; font.family: win.ui; font.pixelSize: 13 }
            Repeater {
                id: terep
                model: tabEditor.rows
                Row {
                    required property var modelData
                    required property int index
                    spacing: 8
                    Field { width: 150; text: modelData.name; onTextEdited: tabEditor.rows[index].name = text }
                    Field { width: tabEditor.card.width - 40 - 150 - 96 - 24; text: modelData.q; onTextEdited: tabEditor.rows[index].q = text }
                    IconBtn { glyph: modelData.notify ? "🔔" : "🔕"; tip: "Avisar e-mail novo"; onClicked: { const r = tabEditor.rows.slice(); r[index].notify = !r[index].notify; tabEditor.rows = r } }
                    IconBtn { glyph: "×"; tip: "Remover"; onClicked: { const r = tabEditor.rows.slice(); r.splice(index, 1); tabEditor.rows = r } }
                }
            }
            Row {
                spacing: 8
                Btn { text: "+ Nova aba"; onClicked: { const r = tabEditor.rows.slice(); r.push({ name: "Nova", q: "in:inbox ", notify: false }); tabEditor.rows = r } }
                Btn { text: "Padrão"; onClicked: { backend.resetTabs(); tabEditor.open = false } }
                Item { width: 20; height: 1 }
                Btn { text: "Salvar"; primary: true; onClicked: { backend.setTabs(tabEditor.rows); tabEditor.open = false } }
            }
        }
    }

    // ================================================================ RESPOSTAS PRONTAS
    Sheet {
        id: snipEditor
        cardWidth: 720
        property int cur: -1
        function show() { cur = -1; skey.text = ""; stext.text = ""; open = true }
        Shortcut { sequence: "Escape"; enabled: snipEditor.open; onActivated: snipEditor.open = false }
        Column {
            width: snipEditor.card.width
            padding: 20
            spacing: 10
            Text { text: "Respostas prontas"; color: t.fg; font.family: win.ui; font.pixelSize: 18; font.weight: Font.Bold }
            Text { text: "No e-mail, digite ; e o atalho (ex.: ;horarios). Partes entre [colchetes] ficam selecionadas para você completar."; color: t.fgDim; font.family: win.ui; font.pixelSize: 13; width: snipEditor.card.width - 40; wrapMode: Text.WordWrap }
            Flow {
                width: snipEditor.card.width - 40; spacing: 6
                Repeater {
                    model: backend.snippets
                    Rectangle {
                        required property var modelData
                        required property int index
                        height: 30; radius: 8; width: sl.implicitWidth + 22
                        color: snipEditor.cur === index ? t.fg : t.s3
                        Text { id: sl; anchors.centerIn: parent; text: ";" + modelData.atalho; color: snipEditor.cur === index ? t.bg : t.fg; font.family: win.ui; font.pixelSize: 13 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { snipEditor.cur = index; skey.text = modelData.atalho; stext.text = modelData.texto } }
                    }
                }
            }
            Field { id: skey; width: 220; placeholderText: "atalho (ex.: horarios)" }
            Rectangle {
                width: snipEditor.card.width - 40; height: 160; radius: 10; color: t.s2
                ScrollView { anchors.fill: parent; anchors.margins: 4
                    AreaTexto { id: stext; wrapMode: TextArea.Wrap; color: t.fg; font.family: win.ui; font.pixelSize: 14; background: null; placeholderText: "Texto da resposta"; placeholderTextColor: t.fgFaint } }
            }
            Row {
                spacing: 8
                Btn { text: "Salvar"; primary: true; onClicked: { backend.saveSnippet(skey.text, stext.text); snipEditor.cur = -1; skey.text = ""; stext.text = "" } }
                Btn { text: "Novo"; onClicked: { snipEditor.cur = -1; skey.text = ""; stext.text = ""; skey.forceActiveFocus() } }
                Btn { visible: skey.text !== ""; text: "Apagar"; onClicked: { backend.deleteSnippet(skey.text); snipEditor.cur = -1; skey.text = ""; stext.text = "" } }
            }
        }
    }

    // ================================================================ REVISAR (Espaço)
    Rectangle {
        id: review
        property bool open: false
        property int total: 0
        property int done: 0
        property int skipped: 0
        property var queue: []          // ids na ordem de quando começou (não muda no meio)
        property int pos: 0
        readonly property var cur: {
            if (!open) return null
            const th = backend.threads
            for (let i = pos; i < queue.length; i++) {
                const x = th.find(t => t.id === queue[i])
                if (x) return x
            }
            return null
        }
        readonly property var f: cur ? backend.fichaFor(cur.senderAddr || "", cur.senderName || "") : ({})
        function start() {
            if (backend.view.kind !== "home") backend.goHome()
            // só quem está esperando (não lidos) primeiro; se não houver, todos da tela
            const unread = backend.threads.filter(t => t.unread).map(t => t.id)
            queue = unread.length ? unread : backend.threads.map(t => t.id)
            pos = 0; total = queue.length; done = 0; skipped = 0; open = true
        }
        function advance() { if (cur) pos = queue.indexOf(cur.id) + 1 }
        function step(kind) {
            if (!cur) return
            const id = cur.id
            advance()
            if (kind === "skip") { skipped += 1; return }
            done += 1
            if (kind === "archive") backend.archive(id)
            else if (kind === "later") backend.replyLater(id)
        }
        function snooze() { if (!cur) return; const id = cur.id; advance(); done += 1; snoozer.show(id) }
        function openCur(reply) {
            if (!cur) return
            win.sel = Math.max(0, backend.threads.findIndex(t => t.id === cur.id))
            open = false
            win.openSel()
            if (reply) win.pendingReply = "reply"
        }
        anchors.fill: parent
        z: 45
        visible: opacity > 0
        opacity: open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        color: Qt.alpha(t.bg, 0.55)
        MouseArea { anchors.fill: parent }

        Shortcut { sequences: ["Escape", "Q"]; enabled: review.open && !snoozer.open; onActivated: review.open = false }
        Shortcut { sequence: "E"; enabled: review.open && !snoozer.open && review.cur !== null; onActivated: review.step("archive") }
        Shortcut { sequence: "L"; enabled: review.open && !snoozer.open && review.cur !== null; onActivated: review.step("later") }
        Shortcut { sequences: ["J", "Space"]; enabled: review.open && !snoozer.open && review.cur !== null; onActivated: review.step("skip") }
        Shortcut { sequence: "H"; enabled: review.open && !snoozer.open && review.cur !== null; onActivated: review.snooze() }
        Shortcut { sequence: "R"; enabled: review.open && !snoozer.open && review.cur !== null; onActivated: review.openCur(true) }
        Shortcut { sequence: "Return"; enabled: review.open && !snoozer.open && review.cur !== null; onActivated: review.openCur(false) }

        // progresso
        Column {
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 40; leftMargin: 96; rightMargin: 96 }
            spacing: 10
            Item {
                width: parent.width; height: 22
                Text { text: "Revisar"; color: t.fg; font.family: win.ui; font.pixelSize: 18; font.weight: Font.Bold }
                Text { anchors.right: parent.right; text: review.cur ? (review.queue.indexOf(review.cur.id) + 1) + " de " + review.total : "fim"; color: t.fgDim; font.family: win.ui; font.pixelSize: 14 }
            }
            Rectangle {
                width: parent.width; height: 4; radius: 2; color: t.s2
                Rectangle { height: parent.height; radius: 2; color: t.fg; width: parent.width * (review.total ? Math.min(1, (review.cur ? review.queue.indexOf(review.cur.id) : review.total) / review.total) : 1); Behavior on width { NumberAnimation { duration: 250 } } }
            }
        }
        // cartão
        Rectangle {
            visible: review.cur !== null
            anchors.centerIn: parent
            width: Math.min(820, parent.width - 120); height: cardCol.implicitHeight + 64
            radius: 26; color: t.s1; border.width: 1; border.color: t.s3
            Column {
                id: cardCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 32 }
                spacing: 14
                Row {
                    spacing: 14
                    Rectangle {
                        width: 48; height: 48; radius: 24
                        color: win.avColor(review.cur ? (review.cur.senderAddr || review.cur.from) : "")
                        Text { anchors.centerIn: parent; text: review.cur ? (review.cur.senderName || review.cur.from || "?").charAt(0).toUpperCase() : ""; color: "#000"; font.family: win.ui; font.pixelSize: 20; font.weight: Font.Bold }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Text { text: review.cur ? review.cur.from : ""; color: t.fg; font.family: win.ui; font.pixelSize: 17; font.weight: Font.DemiBold }
                        Row {
                            spacing: 8
                            Rectangle {
                                visible: review.cur && review.cur.tag !== ""
                                height: 20; radius: 6; width: rtag.implicitWidth + 12
                                color: Qt.alpha(win.tagColor(review.cur ? review.cur.papel : ""), 0.18)
                                Text { id: rtag; anchors.centerIn: parent; text: review.cur ? review.cur.tag : ""; color: win.tagColor(review.cur ? review.cur.papel : ""); font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
                            }
                            Text { text: review.cur ? review.cur.when : ""; color: t.fgDim; font.family: win.ui; font.pixelSize: 13 }
                        }
                    }
                }
                Text { width: parent.width; wrapMode: Text.WordWrap; text: review.cur ? review.cur.subject : ""; color: t.fg; font.family: win.ui; font.pixelSize: 26; font.weight: Font.Bold; lineHeight: 1.1 }
                Text { width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 4; elide: Text.ElideRight; text: review.cur ? review.cur.snippet : ""; color: t.fgSoft; font.family: win.ui; font.pixelSize: 16; lineHeight: 1.3 }
                Text { visible: (review.f.linhas || []).length > 0; width: parent.width; text: (review.f.linhas || []).join("  ·  "); color: t.fgDim; font.family: win.ui; font.pixelSize: 13 }
                Item { width: 1; height: 8 }
                Flow {
                    width: parent.width; spacing: 8
                    Btn { text: "Arquivar"; hint: "E"; onClicked: review.step("archive") }
                    Btn { text: "Responder depois"; hint: "L"; onClicked: review.step("later") }
                    Btn { text: "Adiar"; hint: "H"; onClicked: review.snooze() }
                    Btn { text: "Responder"; hint: "R"; primary: true; onClicked: review.openCur(true) }
                    Btn { text: "Abrir"; hint: "↵"; onClicked: review.openCur(false) }
                    Btn { text: "Pular"; hint: "J"; onClicked: review.step("skip") }
                }
            }
        }
        // fim
        Column {
            visible: review.cur === null
            anchors.centerIn: parent
            spacing: 12
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Pronto!"; color: t.fg; font.family: win.ui; font.pixelSize: 40; font.weight: Font.ExtraBold }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: review.done + (review.done === 1 ? " conversa resolvida" : " conversas resolvidas") + (review.skipped ? " · " + review.skipped + " para depois" : ""); color: t.fgDim; font.family: win.ui; font.pixelSize: 16 }
            Text { anchors.horizontalCenter: parent.horizontalCenter; topPadding: 20; text: backend.wordOfDay.word + " — " + backend.wordOfDay.meaning; color: t.fgSoft; font.family: win.ui; font.pixelSize: 15 }
            Btn { anchors.horizontalCenter: parent.horizontalCenter; text: "Voltar"; hint: "Esc"; onClicked: review.open = false }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 30 }
            text: "Esc sai do modo revisar"
            color: t.fgFaint; font.family: win.ui; font.pixelSize: 12
        }
    }

    // ================================================================ AVISO (toast)
    Rectangle {
        id: toast
        property string kind: ""
        property int secs: 0
        z: 70
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - (shown ? height + 24 : -10)
        property bool shown: false
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        width: toastRow.implicitWidth + 32; height: 44; radius: 22
        color: t.fg
        function show(text, kind, secs) {
            toastText.text = text; toast.kind = kind; toast.secs = secs || 0
            shown = true
            // tempo de ler: avisos longos (erros com o motivo) ficam mais na tela
            hide.interval = kind === "send" ? (secs || 10) * 1000 : kind === "undo" ? 6000 : Math.max(3500, Math.min(9000, text.length * 75))
            hide.restart()
        }
        Timer { id: hide; onTriggered: toast.shown = false }
        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 14
            Text { id: toastText; anchors.verticalCenter: parent.verticalCenter; color: t.bg; font.family: win.ui; font.pixelSize: 14; font.weight: Font.Medium }
            Text {
                visible: toast.kind === "undo" || toast.kind === "send"
                anchors.verticalCenter: parent.verticalCenter
                text: "Desfazer  Z"
                color: t.blue; font.family: win.ui; font.pixelSize: 14; font.weight: Font.Bold
                MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { win.undo(); toast.shown = false } }
            }
            Text {
                visible: toast.kind === "send"
                anchors.verticalCenter: parent.verticalCenter
                text: "Enviar já"
                color: Qt.alpha(t.bg, 0.72); font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold
                MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { backend.sendNow(win.pendingSend); toast.shown = false } }
            }
        }
    }

    // ================================================================ MENUS DE TEXTO E DO E-MAIL
    // Clique direito nos campos (copiar, colar…) e no e-mail aberto, e a dica do mouse,
    // no visual do Correio. Antes eram os menus/dicas quadrados padrão do Qt.
    component CampoTexto: TextField { id: ctf; ContextMenu.menu: MenuTexto { alvo: ctf } }
    component AreaTexto: TextArea { id: cta; ContextMenu.menu: MenuTexto { alvo: cta } }
    component MenuTexto: Menu {
        id: mt
        property var alvo: null
        readonly property bool senha: alvo && alvo.echoMode !== undefined && alvo.echoMode !== TextInput.Normal
        readonly property bool temSel: alvo ? alvo.selectedText.length > 0 : false
        readonly property bool soLeitura: alvo ? alvo.readOnly : true
        padding: 6
        background: Rectangle { implicitWidth: 230; radius: 14; color: t.s1; border.width: 1; border.color: t.s3 }
        LinhaMenu { text: "Desfazer"; atalho: "Ctrl+Z"; enabled: !!mt.alvo && mt.alvo.canUndo && !mt.soLeitura; onTriggered: mt.alvo.undo() }
        LinhaMenu { text: "Refazer"; atalho: "Ctrl+Shift+Z"; enabled: !!mt.alvo && mt.alvo.canRedo && !mt.soLeitura; onTriggered: mt.alvo.redo() }
        DivisorMenu {}
        LinhaMenu { text: "Recortar"; atalho: "Ctrl+X"; enabled: mt.temSel && !mt.soLeitura && !mt.senha; onTriggered: mt.alvo.cut() }
        LinhaMenu { text: "Copiar"; atalho: "Ctrl+C"; enabled: mt.temSel && !mt.senha; onTriggered: mt.alvo.copy() }
        LinhaMenu { text: "Colar"; atalho: "Ctrl+V"; enabled: !!mt.alvo && mt.alvo.canPaste && !mt.soLeitura; onTriggered: mt.alvo.paste() }
        LinhaMenu { text: "Apagar"; enabled: mt.temSel && !mt.soLeitura; onTriggered: mt.alvo.remove(mt.alvo.selectionStart, mt.alvo.selectionEnd) }
        DivisorMenu {}
        LinhaMenu { text: "Selecionar tudo"; atalho: "Ctrl+A"; enabled: !!mt.alvo && mt.alvo.length > 0; onTriggered: mt.alvo.selectAll() }
    }
    component LinhaMenu: MenuItem {
        id: lm
        property string atalho: ""
        implicitWidth: 218; implicitHeight: 32
        padding: 0
        opacity: enabled ? 1 : 0.4
        contentItem: Item {
            Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: lm.text; color: t.fg; font.family: win.ui; font.pixelSize: 13 }
            Text { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: lm.atalho; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
        }
        background: Rectangle { radius: 8; color: lm.highlighted && lm.enabled ? t.s3 : "transparent" }
    }
    component DivisorMenu: MenuSeparator {
        padding: 0; topPadding: 4; bottomPadding: 4
        contentItem: Rectangle { implicitWidth: 200; implicitHeight: 1; color: t.s3 }
    }
    Item {
        id: pageMenu
        anchors.fill: parent
        z: 90
        property var itens: []
        property bool aberto: false
        property real mx: 0
        property real my: 0
        property var view: null
        property string tip: ""
        property real tx: 0
        property real ty: 0
        function abrir(r, v) {
            r.accepted = true
            const W = WebEngineView, it = []
            const link = r.linkUrl.toString(), sel = (r.selectedText || "").trim()
            const anexo = link.startsWith("https://orbe.correio/anexo/")
            if (link && !anexo && !/^(javascript|mailto):/i.test(link)) {
                it.push({ label: "Abrir link no navegador", run: () => backend.openExternal(link) })
                it.push({ label: "Copiar link", run: () => v.triggerWebAction(W.CopyLinkToClipboard) })
            } else if (link.startsWith("mailto:")) {
                it.push({ label: "Copiar endereço de e-mail", run: () => backend.copyText(link.replace(/^mailto:/i, "").split("?")[0]) })
            }
            if (r.mediaType === ContextMenuRequest.MediaTypeImage) {
                if (it.length) it.push({ sep: true })
                it.push({ label: "Copiar imagem", run: () => v.triggerWebAction(W.CopyImageToClipboard) })
                it.push({ label: "Salvar imagem", run: () => v.triggerWebAction(W.DownloadImageToDisk) })
            }
            if (sel) {
                if (it.length) it.push({ sep: true })
                it.push({ label: "Copiar", key: "Ctrl+C", run: () => v.triggerWebAction(W.Copy) })
                const q = sel.length > 22 ? sel.slice(0, 22) + "…" : sel
                it.push({ label: "Pesquisar no Google: “" + q + "”", run: () => backend.openExternal("https://www.google.com/search?q=" + encodeURIComponent(sel)) })
            }
            if (it.length) it.push({ sep: true })
            it.push({ label: "Selecionar tudo", key: "Ctrl+A", run: () => v.triggerWebAction(W.SelectAll) })
            const p = v.mapToItem(pageMenu, r.position.x, r.position.y)
            itens = it; view = v; mx = p.x; my = p.y; tip = ""; aberto = true
            pmBox.forceActiveFocus()
        }
        function fechar() { aberto = false }
        function dica(r, v) {
            r.accepted = true
            if (r.type === TooltipRequest.Hide || !r.text || aberto) { tip = ""; return }
            const c = backend.cursorPos(), g = pageMenu.mapFromGlobal(c.x, c.y)
            const p = (g.x > 0 && g.y > 0 && g.x < width && g.y < height) ? g : v.mapToItem(pageMenu, r.x, r.y)
            tip = r.text; tx = p.x; ty = p.y
        }
        MouseArea { anchors.fill: parent; visible: pageMenu.aberto; acceptedButtons: Qt.AllButtons; onPressed: pageMenu.fechar(); onWheel: pageMenu.fechar() }
        Rectangle {
            id: pmBox
            visible: pageMenu.aberto
            focus: pageMenu.aberto
            Keys.onEscapePressed: pageMenu.fechar()
            x: pageMenu.mx + width + 8 > pageMenu.width ? Math.max(8, pageMenu.mx - width) : pageMenu.mx
            y: pageMenu.my + height + 8 > pageMenu.height ? Math.max(8, pageMenu.my - height) : pageMenu.my
            width: 260; height: pmCol.implicitHeight + 12
            radius: 14
            color: t.s1; border.width: 1; border.color: t.s3
            Rectangle { z: -1; anchors.fill: parent; anchors.topMargin: 6; anchors.leftMargin: 2; anchors.rightMargin: -2; anchors.bottomMargin: -8; radius: 16; color: Qt.rgba(0, 0, 0, 0.3) }
            Column {
                id: pmCol
                x: 6; y: 6; width: parent.width - 12
                Repeater {
                    model: pageMenu.itens
                    Item {
                        id: pr
                        required property var modelData
                        width: pmCol.width; height: modelData.sep ? 9 : 32
                        Rectangle { visible: !!pr.modelData.sep; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: t.s3 }
                        Rectangle {
                            visible: !pr.modelData.sep
                            anchors.fill: parent; radius: 8
                            color: prA.containsMouse ? t.s3 : "transparent"
                            Text { x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 24 - (prK.text ? prK.implicitWidth + 12 : 0); elide: Text.ElideRight; text: pr.modelData.label ?? ""; color: t.fg; font.family: win.ui; font.pixelSize: 13 }
                            Text { id: prK; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: pr.modelData.key ?? ""; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                            MouseArea { id: prA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { const f = pr.modelData.run; pageMenu.fechar(); f() } }
                        }
                    }
                }
            }
        }
        Rectangle {
            visible: pageMenu.tip !== ""
            x: Math.max(8, Math.min(pageMenu.tx, pageMenu.width - width - 8))
            y: pageMenu.ty + 22 + height > pageMenu.height ? pageMenu.ty - height - 8 : pageMenu.ty + 22
            width: Math.min(360, pmTip.implicitWidth + 22); height: pmTip.implicitHeight + 12; radius: 9
            color: t.s2; border.width: 1; border.color: t.s4
            Text { id: pmTip; x: 11; y: 6; width: Math.min(338, implicitWidth); wrapMode: Text.WordWrap; text: pageMenu.tip; color: t.fg; font.family: win.ui; font.pixelSize: 12 }
        }
    }
}
