// Página Atalhos: os atalhos do binds.lua agrupados pelas seções dele.
// Clique num atalho para gravar uma combinação nova: os atalhos do Hyprland
// ficam desligados (submapa sem atalhos) enquanto você aperta as teclas. Esc
// cancela — e funciona mesmo se o app travar, porque o próprio Hyprland trata
// o Esc no submapa. Atalhos gerados em laço (workspaces) e de mouse são fixos.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 16

    property var list: []
    property var capturing: null        // atalho sendo gravado
    property string heldMods: ""        // modificadores apertados agora (mostra ao vivo)

    function reload() { lister.running = true }
    Component.onCompleted: reload()

    Process {
        id: lister
        command: ["python3", page.app.script, "binds"]
        stdout: StdioCollector {
            onStreamFinished: { try { page.list = JSON.parse(text) } catch (e) { page.list = [] } }
        }
    }
    readonly property var sections: {
        const out = []
        for (const b of list) {
            let s = out.find(x => x.title === b.section)
            if (!s) { s = { title: b.section || I18n.t("Outros"), items: [] }; out.push(s) }
            s.items.push(b)
        }
        return out
    }

    // ---------- Gravação ----------
    function hypr(lua) {
        Quickshell.execDetached(["hyprctl", "dispatch", "(function() " + lua + " return hl.dsp.exec_cmd(\"true\") end)()"])
    }
    function startCapture(b) {
        if (!b.editable || capturing) return
        capturing = b
        heldMods = ""
        // Submapa sem atalhos; o Esc volta ao normal e avisa o app
        hypr('hl.define_submap("qs-capture", function() hl.bind("Escape", hl.dsp.exec_cmd([[hyprctl dispatch \'hl.dsp.submap("reset")\'; qs ipc call settings cancelCapture]])) end) hl.dispatch(hl.dsp.submap("qs-capture"))')
        catcher.forceActiveFocus()
        captureTimeout.restart()
    }
    function stopCapture() {
        if (!capturing) return
        capturing = null
        heldMods = ""
        captureTimeout.stop()
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.submap("reset")'])
    }
    Timer { id: captureTimeout; interval: 20000; onTriggered: page.stopCapture() }

    function modsOf(m) {
        const out = []
        if (m & Qt.MetaModifier) out.push("SUPER")
        if (m & Qt.ControlModifier) out.push("CTRL")
        if (m & Qt.AltModifier) out.push("ALT")
        if (m & Qt.ShiftModifier) out.push("SHIFT")
        return out
    }
    // Tecla do Qt → nome do Hyprland (xkb). null = só modificador
    readonly property var special: ({
        [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return", [Qt.Key_Space]: "space", [Qt.Key_Tab]: "Tab",
        [Qt.Key_Backspace]: "BackSpace", [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert",
        [Qt.Key_Home]: "Home", [Qt.Key_End]: "End", [Qt.Key_PageUp]: "Prior", [Qt.Key_PageDown]: "Next",
        [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
        [Qt.Key_Print]: "Print", [Qt.Key_Comma]: "comma", [Qt.Key_Period]: "period", [Qt.Key_Minus]: "minus",
        [Qt.Key_Equal]: "equal", [Qt.Key_Slash]: "slash", [Qt.Key_Backslash]: "backslash",
        [Qt.Key_Semicolon]: "semicolon", [Qt.Key_Apostrophe]: "apostrophe", [Qt.Key_BracketLeft]: "bracketleft",
        [Qt.Key_BracketRight]: "bracketright", [Qt.Key_QuoteLeft]: "grave", [Qt.Key_Less]: "less",
        [Qt.Key_Greater]: "greater", [Qt.Key_Colon]: "colon", [Qt.Key_Question]: "question",
        [Qt.Key_Ccedilla]: "ccedilla",
        // Shift + número dá o símbolo; o Hyprland usa o número
        [Qt.Key_Exclam]: "1", [Qt.Key_At]: "2", [Qt.Key_NumberSign]: "3", [Qt.Key_Dollar]: "4",
        [Qt.Key_Percent]: "5", [Qt.Key_Ampersand]: "7", [Qt.Key_Asterisk]: "8",
        [Qt.Key_ParenLeft]: "9", [Qt.Key_ParenRight]: "0",
        [Qt.Key_VolumeUp]: "XF86AudioRaiseVolume", [Qt.Key_VolumeDown]: "XF86AudioLowerVolume",
        [Qt.Key_VolumeMute]: "XF86AudioMute", [Qt.Key_MediaPlay]: "XF86AudioPlay",
        [Qt.Key_MediaTogglePlayPause]: "XF86AudioPlay", [Qt.Key_MediaNext]: "XF86AudioNext",
        [Qt.Key_MediaPrevious]: "XF86AudioPrev", [Qt.Key_MonBrightnessUp]: "XF86MonBrightnessUp",
        [Qt.Key_MonBrightnessDown]: "XF86MonBrightnessDown"
    })
    function keyName(k) {
        if ([Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Shift, Qt.Key_AltGr].includes(k)) return null
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k)
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(k)
        if (k >= Qt.Key_F1 && k <= Qt.Key_F24) return "F" + (k - Qt.Key_F1 + 1)
        return special[k] ?? ""
    }

    Item {
        id: catcher
        focus: page.capturing !== null
        Keys.onPressed: e => {
            if (!page.capturing) return
            e.accepted = true
            if (e.key === Qt.Key_Escape) { page.stopCapture(); return }
            const name = page.keyName(e.key)
            page.heldMods = page.modsOf(e.modifiers).join(" + ")
            if (name === null) return
            if (name === "") { page.app.showToast(I18n.t("Essa tecla não pode ser usada em atalhos")); return }
            const combo = page.modsOf(e.modifiers).concat([name]).join(" + ")
            const b = page.capturing
            page.stopCapture()
            if (combo === b.combo) return
            page.app.setBind(b, combo, page.reload)
        }
        Keys.onReleased: e => { if (page.capturing) page.heldMods = page.modsOf(e.modifiers).join(" + ") }
    }

    Text {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        text: I18n.t("Clique num atalho e aperte a combinação nova. Esc cancela.")
        color: ShellState.textDim
        font.family: page.app.font; font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    Repeater {
        model: page.sections
        ColumnLayout {
            id: sec
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.leftMargin: 8
                text: sec.modelData.title
                color: ShellState.accent
                font.family: page.app.font; font.pixelSize: 13; font.bold: true
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: rows.implicitHeight
                radius: ShellState.rMd
                color: ShellState.s1
                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                clip: true
                Column {
                    id: rows
                    width: parent.width
                    Repeater {
                        model: sec.modelData.items
                        Rectangle {
                            id: bindRow
                            required property var modelData
                            required property int index
                            readonly property bool isCap: page.capturing !== null && page.capturing.line === modelData.line
                            width: rows.width
                            height: 56
                            color: rowArea.containsMouse && modelData.editable ? ShellState.s2 : "transparent"
                            Rectangle {   // separador
                                visible: bindRow.index > 0
                                x: 20; width: parent.width - 40; height: 1
                                color: ShellState.s2
                            }
                            Column {
                                x: 20; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - keys.width - 60
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: bindRow.modelData.label
                                    color: bindRow.modelData.editable ? ShellState.fg : ShellState.textDim
                                    font.family: page.app.font; font.pixelSize: 14
                                }
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    visible: text !== ""
                                    text: bindRow.modelData.note || (!bindRow.modelData.editable ? I18n.t("Fixo no binds.lua") : "")
                                    color: ShellState.textFaint
                                    font.family: page.app.font; font.pixelSize: 12
                                }
                            }
                            // Teclas como "teclinhas"; gravando: pulsa
                            Row {
                                id: keys
                                anchors.right: parent.right; anchors.rightMargin: 20
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4
                                Repeater {
                                    model: bindRow.isCap ? [page.heldMods ? page.heldMods + " + …" : I18n.t("Aperte as teclas…")]
                                                         : bindRow.modelData.combo.split(" + ")
                                    Rectangle {
                                        required property string modelData
                                        width: kText.implicitWidth + 16; height: 28; radius: ShellState.rXs
                                        color: bindRow.isCap ? ShellState.accent : ShellState.s2
                                        border.width: bindRow.isCap ? 0 : 1
                                        border.color: ShellState.s4
                                        SequentialAnimation on opacity {
                                            running: bindRow.isCap; loops: Animation.Infinite
                                            onRunningChanged: if (!running) parent.opacity = 1
                                            NumberAnimation { to: 0.55; duration: 600 } NumberAnimation { to: 1; duration: 600 }
                                        }
                                        Text {
                                            id: kText
                                            anchors.centerIn: parent
                                            text: parent.modelData.replace("mouse:272", I18n.t("Clique esq.")).replace("mouse:273", I18n.t("Clique dir."))
                                                  .replace("mouse_down", I18n.t("Rolar ↓")).replace("mouse_up", I18n.t("Rolar ↑"))
                                            color: bindRow.isCap ? ShellState.onAccent : ShellState.fg
                                            font.family: page.app.font; font.pixelSize: 12
                                        }
                                    }
                                }
                            }
                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: bindRow.modelData.editable ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (bindRow.isCap) page.stopCapture()
                                    else if (bindRow.modelData.mouse) page.app.showToast(I18n.t("Atalhos de mouse ainda não podem ser gravados aqui"))
                                    else page.startCapture(bindRow.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
