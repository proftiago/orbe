// Seletor de emojis que nasce da ilha (SUPER + . ). Digite para buscar (nomes
// em inglês, da lista oficial do Unicode); as setas andam na grade, Enter ou
// clique escolhem. O emoji é digitado no app em que você estava (wtype) e
// também fica copiado. Os usados por último aparecem primeiro.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Item {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property string font: ShellState.uiFont
    readonly property int cols: 9
    readonly property int cell: 42
    readonly property int rows: 5

    width: cols * cell
    implicitWidth: width
    implicitHeight: col.implicitHeight

    // ---------- Dados ----------
    FileView {
        id: dataFile
        path: Quickshell.shellPath("services/emoji.json")
        blockLoading: true
        printErrors: false
    }
    FileView {
        id: recentFile
        path: Quickshell.statePath("emoji-recent.json")
        blockLoading: true
        printErrors: false
    }
    property var all: []
    property var recent: []
    Component.onCompleted: {
        try { all = JSON.parse(dataFile.text() || "[]") } catch (e) {}
        try { recent = JSON.parse(recentFile.text() || "[]") } catch (e) {}
    }

    readonly property var groups: [
        { id: "recent", tab: "🕘" }, { id: "smileys", tab: "😀" }, { id: "people", tab: "👋" },
        { id: "nature", tab: "🐻" }, { id: "food", tab: "🍔" }, { id: "travel", tab: "✈️" },
        { id: "activities", tab: "⚽" }, { id: "objects", tab: "💡" }, { id: "symbols", tab: "❤️" },
        { id: "flags", tab: "🏳️" }
    ]

    property string query: ""
    property int current: 0
    readonly property var results: {
        const q = query.trim().toLowerCase()
        if (q === "") {
            const rec = recent.map(e => all.find(x => x.e === e)).filter(x => x).map(x => Object.assign({}, x, { g: "recent" }))
            return rec.concat(all)
        }
        const words = q.split(/\s+/)
        const hits = all.filter(x => words.every(w => x.n.includes(w)))
        // Nomes que começam com a busca primeiro
        return hits.sort((a, b) => (b.n.startsWith(q) - a.n.startsWith(q)))
    }
    onResultsChanged: { current = 0; grid.positionViewAtBeginning() }
    readonly property var selected: results[current] ?? null

    onActiveChanged: {
        if (active) {
            search.text = ""
            query = ""
            current = 0
            grid.positionViewAtBeginning()
            focusLater.restart()
        }
    }
    Timer { id: focusLater; interval: 60; onTriggered: search.forceActiveFocus() }

    function pick(item) {
        if (!item) return
        recent = [item.e].concat(recent.filter(e => e !== item.e)).slice(0, 18)
        recentFile.setText(JSON.stringify(recent))
        closeRequested()
        // Espera a ilha fechar e o teclado voltar para o app antes de digitar
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | wl-copy; sleep 0.3; wtype -- "$1"', "sh", item.e])
    }
    function jumpTo(group) {
        const i = results.findIndex(x => x.g === group)
        if (i >= 0) { current = i; grid.positionViewAtIndex(i, GridView.Beginning) }
    }
    function move(dx, dy) {
        const n = results.length
        if (!n) return
        current = Math.max(0, Math.min(n - 1, current + dx + dy * cols))
    }

    property point lastMouse: Qt.point(-1, -1)

    ColumnLayout {
        id: col
        width: parent.width
        spacing: 10

        // Busca
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 44
            radius: 22
            color: ShellState.s0
            Text {
                id: glass
                x: 16; anchors.verticalCenter: parent.verticalCenter
                text: "󰞅"
                color: ShellState.textDim
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18
            }
            TextInput {
                id: search
                anchors.left: glass.right; anchors.leftMargin: 10
                anchors.right: parent.right; anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                color: ShellState.fg
                selectionColor: ShellState.s5
                font.family: root.font; font.pixelSize: 15
                clip: true
                onTextChanged: root.query = text
                Keys.onLeftPressed: e => { if (text === "" || cursorPosition === 0) root.move(-1, 0); else e.accepted = false }
                Keys.onRightPressed: e => { if (text === "" || cursorPosition === text.length) root.move(1, 0); else e.accepted = false }
                Keys.onUpPressed: root.move(0, -1)
                Keys.onDownPressed: root.move(0, 1)
                Keys.onReturnPressed: root.pick(root.selected)
                Keys.onEnterPressed: root.pick(root.selected)
                Keys.onEscapePressed: root.closeRequested()
                Text {
                    visible: search.text === ""
                    text: I18n.t("Buscar emoji")
                    color: ShellState.textFaint
                    font: search.font
                }
            }
        }

        // Categorias (só sem busca)
        Row {
            Layout.alignment: Qt.AlignHCenter
            visible: root.query === ""
            spacing: 2
            Repeater {
                model: root.groups.filter(g => g.id !== "recent" || root.recent.length)
                Rectangle {
                    required property var modelData
                    readonly property bool here: root.selected?.g === modelData.id
                    width: 36; height: 30; radius: 15
                    color: here ? ShellState.s4 : tabArea.containsMouse ? ShellState.s2 : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData.tab
                        font.family: "Noto Color Emoji"; font.pixelSize: 16
                        opacity: parent.here ? 1 : 0.6
                    }
                    MouseArea {
                        id: tabArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.jumpTo(parent.modelData.id); search.forceActiveFocus() }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.topMargin: 6; Layout.bottomMargin: 6
            visible: root.results.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: I18n.t("Nenhum emoji encontrado")
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 12
        }

        GridView {
            id: grid
            Layout.fillWidth: true
            Layout.preferredHeight: root.rows * root.cell
            visible: root.results.length > 0
            clip: true
            cellWidth: root.cell
            cellHeight: root.cell
            boundsBehavior: Flickable.StopAtBounds
            model: root.results
            currentIndex: root.current
            highlightMoveDuration: 90
            highlightFollowsCurrentItem: true
            highlight: Rectangle { radius: ShellState.rSm; color: "transparent"; border.width: 1.5; border.color: ShellState.accent }
            delegate: Item {
                id: cellItem
                required property var modelData
                required property int index
                width: root.cell; height: root.cell
                Text {
                    anchors.centerIn: parent
                    text: cellItem.modelData.e
                    font.family: "Noto Color Emoji"
                    font.pixelSize: 25
                    scale: cellArea.containsMouse ? 1.18 : 1
                    Behavior on scale { SpringAnimation { spring: 7; damping: ShellState.reduceMotion ? 1 : 0.35 } }
                }
                MouseArea {
                    id: cellArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: m => {
                        const p = mapToItem(root, m.x, m.y)
                        if (root.lastMouse.x >= 0 && (p.x !== root.lastMouse.x || p.y !== root.lastMouse.y)) root.current = cellItem.index
                        root.lastMouse = p
                    }
                    onClicked: root.pick(cellItem.modelData)
                }
            }
        }

        // Nome do emoji escolhido
        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            text: root.selected ? root.selected.n.charAt(0).toUpperCase() + root.selected.n.slice(1) : " "
            color: ShellState.textDim
            elide: Text.ElideRight
            font.family: root.font; font.pixelSize: 12
        }
    }
}
