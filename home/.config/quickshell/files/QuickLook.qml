// "Olhar rápido" (barra de espaço, como no macOS): o arquivo grande por cima
// de tudo; setas passam para o próximo, espaço/Esc fecham.
import QtQuick
import "../services"

Item {
    id: ql
    property var fm
    visible: opacity > 0
    opacity: fm.quickLook && fm.focusEntry ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 160 } }
    z: 80
    readonly property var e: fm.focusEntry

    property string peek: ""
    onEChanged: {
        peek = ""
        if (ql.fm.quickLook && e && !e.dir && /^(text\/|application\/(json|xml|javascript|x-shellscript|toml|x-yaml))/.test(e.type))
            fm.request("peek", { path: e.path, limit: 20000 }, t => { if (t !== null) ql.peek = t }, () => {})
    }
    Connections { target: ql.fm; function onQuickLookChanged() { if (ql.fm.quickLook) ql.eChanged() } }

    Rectangle { anchors.fill: parent; color: ShellState.bg; opacity: 0.75 }
    MouseArea { anchors.fill: parent; onClicked: ql.fm.quickLook = false }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: parent.width * 0.78; height: parent.height * 0.82
        radius: 28
        color: ShellState.s0
        border.width: 1; border.color: ShellState.s2
        scale: ql.fm.quickLook ? 1 : 0.94
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }          // clique no cartão não fecha

        // Cabeçalho
        Text {
            x: 24; y: 18
            width: parent.width - 180; elide: Text.ElideMiddle
            text: ql.e?.name ?? ""
            color: ShellState.fg; font.family: ql.fm.font; font.pixelSize: 15; font.bold: true
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 16; y: 12
            spacing: 6
            Rectangle {
                width: openRow.implicitWidth + 24; height: 32; radius: 16
                color: oArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent
                Row { id: openRow; anchors.centerIn: parent; spacing: 6
                    Text { text: "󰕄"; color: ShellState.onAccent; font.family: ql.fm.iconFont; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: I18n.t("Abrir"); color: ShellState.onAccent; font.family: ql.fm.font; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea { id: oArea; anchors.fill: parent; hoverEnabled: true; onClicked: { ql.fm.quickLook = false; ql.fm.openItem(ql.e) } }
            }
            Rectangle {
                width: 32; height: 32; radius: 16
                color: cArea.containsMouse ? ShellState.s4 : ShellState.s2
                Text { anchors.centerIn: parent; text: "󰅖"; color: ShellState.fg; font.family: ql.fm.iconFont; font.pixelSize: 15 }
                MouseArea { id: cArea; anchors.fill: parent; hoverEnabled: true; onClicked: ql.fm.quickLook = false }
            }
        }

        // Conteúdo: foto em tamanho grande, texto, ou miniatura/ícone
        Item {
            anchors.fill: parent
            anchors.topMargin: 58; anchors.margins: 24
            Image {
                anchors.fill: parent
                visible: (ql.e?.image ?? false) && status === Image.Ready
                source: ql.fm.quickLook && ql.e?.image ? "file://" + ql.e.path : ""
                sourceSize: Qt.size(width * 1.5, height * 1.5)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            Flickable {
                anchors.fill: parent
                visible: ql.peek !== ""
                contentHeight: peekText.implicitHeight
                clip: true
                Text {
                    id: peekText
                    width: parent.width
                    text: ql.peek
                    wrapMode: Text.WrapAnywhere
                    color: ShellState.fgSoft; font.family: "monospace"; font.pixelSize: 13
                }
            }
            Column {
                anchors.centerIn: parent
                visible: !(ql.e?.image ?? false) && ql.peek === ""
                spacing: 14
                FileIcon { anchors.horizontalCenter: parent.horizontalCenter; size: Math.min(320, card.height * 0.5); e: ql.e }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: ql.e ? ql.fm.kind(ql.e) + (ql.e.dir ? "" : "  ·  " + ql.fm.human(ql.e.size)) + "  ·  " + ql.fm.when(ql.e.mtime) : ""
                    color: ShellState.textDim; font.family: ql.fm.font; font.pixelSize: 13
                }
            }
        }
    }
}
