// Visualização Galeria: prévia grande do item escolhido e uma faixa de
// miniaturas embaixo (setas passam de um para o outro), como no Finder.
import QtQuick
import QtQuick.Layouts
import "../services"

Item {
    id: gal
    property var fm
    property var menu
    property var root
    readonly property var e: fm.focusEntry ?? fm.entries[0] ?? null
    Component.onCompleted: if (!fm.focusEntry && fm.entries.length) fm.selectIndex(0)

    // Prévia grande
    Item {
        id: stage
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.bottom: strip.top
        anchors.margins: 20
        FileIcon {
            id: big
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -28
            size: Math.max(64, Math.min(stage.width, stage.height - 80))
            e: gal.e
            visible: gal.e !== null
        }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            spacing: 4
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, stage.width - 60); elide: Text.ElideMiddle
                    text: gal.e?.name ?? ""
                    color: ShellState.fg; font.family: gal.fm.font; font.pixelSize: 16; font.bold: true
                }
                TagDots {
                    anchors.verticalCenter: parent.verticalCenter
                    tags: gal.e?.tags ?? []
                    size: 11
                    ring: "transparent"
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: gal.e ? gal.fm.kind(gal.e) + (gal.e.dir ? "" : "  ·  " + gal.fm.human(gal.e.size)) + "  ·  " + gal.fm.when(gal.e.mtime) : ""
                color: ShellState.textDim; font.family: gal.fm.font; font.pixelSize: 12
            }
        }
        MouseArea {
            anchors.fill: big
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onDoubleClicked: gal.fm.openItem(gal.e)
            onClicked: m => { if (m.button === Qt.RightButton && gal.e) gal.menu.openAt(gal.e, mapToItem(gal.root, m.x, m.y)) }
        }
    }

    // Faixa de miniaturas
    ListView {
        id: strip
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 12
        height: 92
        orientation: ListView.Horizontal
        spacing: 6
        clip: true
        model: gal.fm.entries
        boundsBehavior: Flickable.StopAtBounds
        Connections { target: gal.fm; function onEnsureVisible(i) { strip.positionViewAtIndex(i, ListView.Contain) } }
        delegate: Rectangle {
            id: th
            required property var modelData
            readonly property bool sel: gal.fm.isSel(modelData)
            width: 84; height: 84; radius: ShellState.rMd
            color: sel ? Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.18) : m2.containsMouse ? ShellState.s1 : "transparent"
            border.width: sel ? 2 : 0; border.color: ShellState.accent
            FileIcon { anchors.centerIn: parent; size: 64; e: th.modelData }
            ItemMouse { id: m2; anchors.fill: parent; e: th.modelData; fm: gal.fm; menu: gal.menu; root: gal.root }
            FolderDrop { anchors.fill: parent; e: th.modelData; fm: gal.fm; root: gal.root }
        }
    }
}
