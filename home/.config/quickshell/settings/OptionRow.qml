// Uma opção do app de Configurações: nome, valor e o controle certo para o
// tipo (interruptor, controle deslizante ou escolha). Opções mudadas no app
// ganham um ponto na cor de destaque e o botão de voltar ao padrão.
import QtQuick
import QtQuick.Layouts
import "../services"

Item {
    id: row
    property var opt
    property var app

    readonly property bool numeric: ["int", "float", "gap", "alpha", "offsety"].includes(opt.type)
    readonly property bool isChoice: opt.type === "choice"
    readonly property bool longChoice: isChoice && (opt.choices?.length ?? 0) > 4
    property bool listOpen: false
    property string filter: ""

    implicitHeight: col.implicitHeight + 28

    ColumnLayout {
        id: col
        x: 20; y: 14
        width: parent.width - 40
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            // Mudado no app (fica salvo no settings.lua)
            Rectangle {
                visible: row.opt.custom
                implicitWidth: 6; implicitHeight: 6; radius: 3
                color: ShellState.accent
            }
            Text {
                Layout.fillWidth: true
                text: row.opt.label
                color: ShellState.fg
                font.family: row.app.font; font.pixelSize: 14
                elide: Text.ElideRight
            }
            Text {
                visible: row.numeric || (row.isChoice && !row.longChoice && false)
                text: row.app.fmt(row.opt, row.opt.value)
                color: ShellState.textDim
                font.family: row.app.font; font.pixelSize: 13
            }
            // Voltar ao valor dos módulos
            Text {
                visible: row.opt.custom
                text: "󰑐"
                color: resetArea.containsMouse ? ShellState.fg : ShellState.textFaint
                font.family: row.app.iconFont; font.pixelSize: 16
                MouseArea {
                    id: resetArea
                    anchors.fill: parent; anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.app.resetOption(row.opt.key)
                }
            }
            // Interruptor (sim/não)
            Rectangle {
                visible: row.opt.type === "bool"
                implicitWidth: 48; implicitHeight: 28
                radius: 14
                color: row.opt.value ? ShellState.accent : ShellState.s4
                Behavior on color { ColorAnimation { duration: 150 } }
                Rectangle {
                    width: 22; height: 22; radius: 11
                    anchors.verticalCenter: parent.verticalCenter
                    x: row.opt.value ? parent.width - width - 3 : 3
                    color: row.opt.value ? ShellState.onAccent : ShellState.textDim
                    Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.app.setOption(row.opt, !row.opt.value)
                }
            }
            // Escolha longa: mostra o atual e abre a lista
            Text {
                visible: row.longChoice
                text: row.app.choiceLabel(row.opt) + "  󰅀"
                color: ShellState.textDim
                font.family: row.app.font; font.pixelSize: 13
                MouseArea {
                    anchors.fill: parent; anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { row.listOpen = !row.listOpen; row.filter = "" }
                }
            }
        }

        // Controle deslizante estilo Material 3: trilho grosso + marcador vertical
        Item {
            id: slider
            visible: row.numeric
            Layout.fillWidth: true
            implicitHeight: 28
            readonly property real min: row.opt.min ?? 0
            readonly property real max: row.opt.max ?? 1
            readonly property real step: row.opt.step ?? 1
            readonly property real frac: Math.max(0, Math.min(1, ((row.opt.value ?? 0) - min) / (max - min)))

            Rectangle {   // parte ativa
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, slider.frac * slider.width - 6)
                height: 16; radius: 8
                color: ShellState.accent
            }
            Rectangle {   // parte inativa
                anchors.verticalCenter: parent.verticalCenter
                x: slider.frac * slider.width + 6
                width: Math.max(0, slider.width - x)
                height: 16; radius: 8
                color: ShellState.s4
            }
            Rectangle {   // marcador
                anchors.verticalCenter: parent.verticalCenter
                x: slider.frac * slider.width - width / 2
                width: 4; height: drag.pressed ? 32 : 28; radius: 2
                color: ShellState.accent
                Behavior on height { NumberAnimation { duration: 100 } }
            }
            MouseArea {
                id: drag
                anchors.fill: parent
                anchors.topMargin: -6; anchors.bottomMargin: -6
                cursorShape: Qt.PointingHandCursor
                preventStealing: true
                function valueAt(mx) {
                    const f = Math.max(0, Math.min(1, mx / width))
                    const raw = slider.min + f * (slider.max - slider.min)
                    const v = Math.round(raw / slider.step) * slider.step
                    return Math.round(Math.max(slider.min, Math.min(slider.max, v)) * 1000) / 1000
                }
                function apply(mx) {
                    const v = valueAt(mx)
                    if (v !== row.opt.value) row.app.setOption(row.opt, v)
                }
                onPressed: m => apply(m.x)
                onPositionChanged: m => { if (pressed) apply(m.x) }
                onWheel: w => {
                    const v = Math.max(slider.min, Math.min(slider.max, (row.opt.value ?? 0) + (w.angleDelta.y > 0 ? slider.step : -slider.step)))
                    row.app.setOption(row.opt, Math.round(v * 1000) / 1000)
                }
            }
        }

        // Escolha curta: botões lado a lado
        Row {
            visible: row.isChoice && !row.longChoice
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: row.isChoice && !row.longChoice ? row.opt.choices : []
                Rectangle {
                    required property var modelData
                    readonly property bool sel: String(row.opt.value) === String(modelData[0])
                    width: chipText.implicitWidth + 28; height: 34; radius: 17
                    color: sel ? ShellState.accent : chipArea.containsMouse ? ShellState.s3 : ShellState.s2
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        id: chipText
                        anchors.centerIn: parent
                        text: parent.modelData[1]
                        color: parent.sel ? ShellState.onAccent : ShellState.fg
                        font.family: row.app.font; font.pixelSize: 12; font.bold: parent.sel
                    }
                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: row.app.setOption(row.opt, parent.modelData[0])
                    }
                }
            }
        }

        // Escolha longa: lista com busca
        ColumnLayout {
            visible: row.longChoice && row.listOpen
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 38; radius: 19
                color: ShellState.s0
                Text {
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    text: "󰍉"
                    color: ShellState.textFaint
                    font.family: row.app.iconFont; font.pixelSize: 15
                }
                TextInput {
                    anchors.fill: parent
                    anchors.leftMargin: 38; anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    color: ShellState.fg
                    font.family: row.app.font; font.pixelSize: 13
                    clip: true
                    onTextChanged: row.filter = text.toLowerCase()
                    onVisibleChanged: if (visible) forceActiveFocus()
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 220)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: row.longChoice ? row.opt.choices.filter(c => !row.filter || c[1].toLowerCase().includes(row.filter) || c[0].includes(row.filter)) : []
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: String(row.opt.value) === String(modelData[0])
                    width: ListView.view.width; height: 36; radius: ShellState.rSm
                    color: itArea.containsMouse ? ShellState.s2 : "transparent"
                    Text {
                        x: 12; anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData[1]
                        color: parent.sel ? ShellState.accent : ShellState.fg
                        font.family: row.app.font; font.pixelSize: 13; font.bold: parent.sel
                    }
                    MouseArea {
                        id: itArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { row.app.setOption(row.opt, parent.modelData[0]); row.listOpen = false }
                    }
                }
            }
        }
    }
}
