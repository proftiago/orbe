// Página Textos rápidos: ":" + nome na busca escreve o texto no app aberto
// (services/Snippets.qml). {data} e {hora} viram a data e a hora do momento.
import QtQuick
import QtQuick.Layouts
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property int editing: -2          // -2 nenhum, -1 novo, ≥0 índice
    property string draftKey: ""
    property string draftText: ""
    function edit(i) {
        editing = i
        draftKey = i >= 0 ? Snippets.list[i].key : ""
        draftText = i >= 0 ? Snippets.list[i].text : ""
    }
    function commit() {
        if (draftKey.trim() && draftText.length) Snippets.set(editing, draftKey, draftText)
        editing = -2
    }

    Card {
        Text {
            Layout.fillWidth: true
            text: I18n.t("Na busca (Super + Espaço), digite dois-pontos e o nome, como :email, e aperte Enter: o texto é escrito no app que estava aberto. Use {data} e {hora} para a data e a hora do momento.")
            color: ShellState.textDim
            wrapMode: Text.WordWrap
            font.family: ShellState.uiFont; font.pixelSize: 13
        }
    }

    Card {
        title: I18n.t("Seus textos")
        Repeater {
            model: Snippets.list
            ColumnLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 10
                Rectangle { visible: index > 0; Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
                // Linha normal
                RowLayout {
                    visible: page.editing !== index
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        Layout.preferredWidth: 110
                        text: ":" + modelData.key
                        color: ShellState.accent
                        elide: Text.ElideRight
                        font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.text.replace(/\n/g, " ↵ ")
                        color: ShellState.fgSoft
                        elide: Text.ElideRight
                        font.family: ShellState.uiFont; font.pixelSize: 13
                    }
                    IconBtn { glyph: "󰏫"; onClicked: page.edit(index) }
                    IconBtn { glyph: "󰩹"; onClicked: Snippets.remove(index) }
                }
                Editor { visible: page.editing === index }
            }
        }
        Text {
            visible: Snippets.list.length === 0 && page.editing !== -1
            text: I18n.t("Nenhum texto ainda")
            color: ShellState.textDim
            font.family: ShellState.uiFont; font.pixelSize: 13
        }
        Editor { visible: page.editing === -1 }
        PillButton {
            visible: page.editing === -2
            label: I18n.t("Adicionar texto")
            icon: "󰐕"
            onActivated: page.edit(-1)
        }
    }

    component IconBtn: Rectangle {
        id: ib
        property string glyph
        signal clicked()
        implicitWidth: 32; implicitHeight: 32; radius: 16
        color: ibArea.containsMouse ? ShellState.s4 : "transparent"
        Text { anchors.centerIn: parent; text: ib.glyph; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
        MouseArea { id: ibArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked() }
    }

    // Edição: nome + texto (várias linhas)
    component Editor: ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        onVisibleChanged: if (visible) keyInput.forceActiveFocus()
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 40; radius: 20
            color: ShellState.s2
            Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: ":"; color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
            TextInput {
                id: keyInput
                anchors.fill: parent; anchors.leftMargin: 26; anchors.rightMargin: 16
                verticalAlignment: TextInput.AlignVCenter
                text: page.draftKey
                onTextChanged: page.draftKey = text
                color: ShellState.fg
                font.family: ShellState.uiFont; font.pixelSize: 14
                KeyNavigation.tab: textInput
                Text { anchors.verticalCenter: parent.verticalCenter; visible: !keyInput.text; text: I18n.t("nome (ex.: pix)"); color: ShellState.textFaint; font: keyInput.font }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.max(80, textInput.contentHeight + 24); radius: ShellState.rLg
            color: ShellState.s2
            TextEdit {
                id: textInput
                anchors.fill: parent; anchors.margins: 12; anchors.leftMargin: 16
                text: page.draftText
                onTextChanged: page.draftText = text
                wrapMode: TextEdit.Wrap
                color: ShellState.fg
                selectionColor: ShellState.s5
                font.family: ShellState.uiFont; font.pixelSize: 14
                Text { visible: !textInput.text; text: I18n.t("o texto que será escrito"); color: ShellState.textFaint; font: textInput.font }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            PillButton { label: I18n.t("Cancelar"); onActivated: page.editing = -2 }
            PillButton { label: I18n.t("Salvar"); primary: true; enabled: page.draftKey.trim() !== "" && page.draftText !== ""; onActivated: page.commit() }
        }
    }
}
