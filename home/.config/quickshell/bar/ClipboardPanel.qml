// Histórico da área de transferência que nasce da ilha (SUPER + Shift + V).
// Usa o cliphist (que já guarda textos e imagens). Digite para filtrar;
// ↑/↓ escolhem, Enter copia e fecha, Delete apaga o item, Esc fecha.
// Imagens aparecem em miniatura (cache em ~/.cache/quickshell-clip).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../services"
import "../kit"

Item {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string thumbDir: Quickshell.env("HOME") + "/.cache/quickshell-clip"
    readonly property int rowH: 48
    readonly property int maxRows: 5

    width: 420
    implicitWidth: width
    implicitHeight: col.implicitHeight

    // ---------- Itens ----------
    // { id, text, image, info } — `line` é a linha original do cliphist
    property var items: []
    property string query: ""
    property int current: 0
    property bool confirmClear: false
    property int thumbVersion: 0   // muda quando as miniaturas ficam prontas

    readonly property var results: {
        const q = query.trim().toLowerCase()
        return q === "" ? items : items.filter(i => i.text.toLowerCase().includes(q))
    }
    onResultsChanged: current = Math.min(current, Math.max(0, results.length - 1))

    onActiveChanged: {
        if (active) {
            search.text = ""
            query = ""
            current = 0
            confirmClear = false
            lister.running = true
            focusLater.restart()
        }
    }
    Timer { id: focusLater; interval: 60; onTriggered: search.forceActiveFocus() }

    Process {
        id: lister
        command: ["sh", "-c", "cliphist list | head -n 80"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t")
                    if (tab < 0) continue
                    const id = line.slice(0, tab), body = line.slice(tab + 1)
                    // Imagem: "[[ binary data 12 KiB png 800x600 ]]"
                    const m = body.match(/^\[\[ binary data (.+?) (png|jpe?g|webp|gif|bmp) (\d+x\d+) \]\]$/)
                    out.push(m ? { id: id, line: line, image: true, text: I18n.t("Imagem") + " · " + m[3].replace("x", "×"), info: m[1] }
                               : { id: id, line: line, image: false, text: body.trim(), info: "" })
                }
                root.items = out
                thumbs.running = true
            }
        }
    }
    // Gera as miniaturas que faltam (só das imagens)
    Process {
        id: thumbs
        command: ["sh", "-c", `
            mkdir -p "$1"; shift
            for l in "$@"; do
                id=\${l%%\t*}
                [ -s "$D/$id.png" ] || printf '%s\n' "$l" | cliphist decode > "$D/$id.png" 2>/dev/null
            done`.replace(/\$D/g, root.thumbDir), "sh", root.thumbDir].concat(root.items.filter(i => i.image).map(i => i.line))
        onExited: root.thumbVersion++
    }

    function copy(item) {
        if (!item) return
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | cliphist decode | wl-copy', "sh", item.line])
        closeRequested()
    }
    function remove(item) {
        if (!item) return
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | cliphist delete', "sh", item.line])
        items = items.filter(i => i.id !== item.id)
    }
    function clearAll() {
        if (!confirmClear) { confirmClear = true; disarm.restart(); return }
        Quickshell.execDetached(["cliphist", "wipe"])
        items = []
        confirmClear = false
    }
    Timer { id: disarm; interval: 3000; onTriggered: root.confirmClear = false }

    property point lastMouse: Qt.point(-1, -1)

    // ---------- Layout ----------
    ColumnLayout {
        id: col
        width: parent.width
        spacing: 10

        // Busca + limpar tudo
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 44
            radius: 22
            color: ShellState.s0

            Text {
                id: glass
                x: 16; anchors.verticalCenter: parent.verticalCenter
                text: "󰅌"
                color: ShellState.textDim
                font.family: root.iconFont; font.pixelSize: 18
            }
            TextInput {
                id: search
                anchors.left: glass.right; anchors.leftMargin: 10
                anchors.right: clearBtn.left; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                color: ShellState.fg
                selectionColor: ShellState.s5
                font.family: root.font; font.pixelSize: 15
                clip: true
                onTextChanged: root.query = text

                Keys.onDownPressed: root.current = Math.min(root.results.length - 1, root.current + 1)
                Keys.onUpPressed: root.current = Math.max(0, root.current - 1)
                Keys.onReturnPressed: root.copy(root.results[root.current])
                Keys.onEnterPressed: root.copy(root.results[root.current])
                Keys.onDeletePressed: root.remove(root.results[root.current])
                Keys.onEscapePressed: root.closeRequested()

                Text {
                    visible: search.text === ""
                    text: I18n.t("Buscar no histórico")
                    color: ShellState.textFaint
                    font: search.font
                }
            }
            Rectangle {
                id: clearBtn
                anchors.right: parent.right; anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                visible: root.items.length > 0
                width: root.confirmClear ? clearLabel.implicitWidth + 24 : 32
                height: 32; radius: 16
                color: root.confirmClear ? ShellState.red : clearArea.containsMouse ? ShellState.s4 : "transparent"
                Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Kit.durFast } }
                Text {
                    id: clearLabel
                    anchors.centerIn: parent
                    text: root.confirmClear ? I18n.t("Apagar tudo?") : "󰩹"
                    color: root.confirmClear || clearArea.containsMouse ? ShellState.fg : ShellState.textDim
                    font.family: root.confirmClear ? root.font : root.iconFont
                    font.pixelSize: root.confirmClear ? 12 : 17
                }
                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clearAll()
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.topMargin: 6; Layout.bottomMargin: 6
            visible: root.results.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: root.items.length === 0 ? I18n.t("Nada copiado ainda") : I18n.t("Nada encontrado")
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 12
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(root.results.length, root.maxRows) * root.rowH
            visible: root.results.length > 0
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.results
            currentIndex: root.current
            highlightMoveDuration: 120
            highlightFollowsCurrentItem: true
            highlight: Rectangle { radius: ShellState.rMd; color: "transparent"; border.width: 1.5; border.color: ShellState.accent }

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                width: list.width
                height: root.rowH

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 12

                    // Miniatura (imagem) ou ícone de texto
                    ClippingRectangle {
                        Layout.preferredWidth: row.modelData.image ? 52 : 28
                        Layout.preferredHeight: row.modelData.image ? 34 : 28
                        radius: row.modelData.image ? 7 : 14
                        color: ShellState.s2
                        Text {
                            anchors.centerIn: parent
                            visible: !row.modelData.image
                            text: /^https?:\/\//.test(row.modelData.text) ? "󰌹" : "󰦨"
                            color: ShellState.textDim
                            font.family: root.iconFont; font.pixelSize: 14
                        }
                        Image {
                            anchors.fill: parent
                            visible: row.modelData.image
                            source: row.modelData.image ? "file://" + root.thumbDir + "/" + row.modelData.id + ".png?v=" + root.thumbVersion : ""
                            sourceSize.width: 104
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.text.replace(/\s+/g, " ")
                            color: ShellState.fg
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            font.family: root.font; font.pixelSize: 13
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: row.modelData.info !== ""
                            text: row.modelData.info
                            color: ShellState.textDim
                            font.family: root.font; font.pixelSize: 12
                        }
                    }
                    // Apagar (aparece na linha escolhida)
                    Rectangle {
                        Layout.preferredWidth: 28; Layout.preferredHeight: 28
                        radius: ShellState.rMd
                        opacity: root.current === row.index ? 1 : 0
                        color: delArea.containsMouse ? ShellState.s4 : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            color: delArea.containsMouse ? ShellState.fg : ShellState.textDim
                            font.family: root.iconFont; font.pixelSize: 14
                        }
                        MouseArea {
                            id: delArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.remove(row.modelData)
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    z: -1
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: m => {
                        const p = mapToItem(root, m.x, m.y)
                        if (root.lastMouse.x >= 0 && (p.x !== root.lastMouse.x || p.y !== root.lastMouse.y)) root.current = row.index
                        root.lastMouse = p
                    }
                    onClicked: root.copy(row.modelData)
                }
            }
        }
    }
}
