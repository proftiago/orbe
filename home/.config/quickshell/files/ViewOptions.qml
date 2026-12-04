// Opções de Visualização (Ctrl+J), como a janelinha do Finder: valem para a
// pasta aberta (cada pasta lembra as suas) e "Usar como padrão" leva para todas.
import QtQuick
import QtQuick.Layouts
import "../services"
import "../kit"

Item {
    id: vo
    property var fm
    visible: fm.viewOptions
    z: 80

    MouseArea { anchors.fill: parent; onPressed: vo.fm.viewOptions = false }

    component Check: Item {
        id: ck
        property string label
        property bool on: false
        signal toggled()
        width: parent ? parent.width : 200; height: 26
        Rectangle {
            id: box
            anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16; radius: 4
            color: ck.on ? Finder.accent : "transparent"
            border.width: ck.on ? 0 : 1.5; border.color: Finder.text3
            Text { anchors.centerIn: parent; visible: ck.on; text: "󰄬"; color: Finder.accentText; font.family: vo.fm.iconFont; font.pixelSize: 12 }
        }
        Text { x: 26; anchors.verticalCenter: parent.verticalCenter; text: ck.label; color: Finder.fg; font.family: vo.fm.font; font.pixelSize: 13 }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ck.toggled() }
    }
    component Slider: Item {
        id: sl
        property real from: 0
        property real to: 100
        property real value: 0
        property real step: 1
        signal moved(real v)
        width: parent ? parent.width : 200; height: 22
        readonly property real f: (value - from) / (to - from)
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.alpha(Finder.fg, 0.15) }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: sl.f * parent.width; height: 4; radius: 2; color: Finder.accent }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; x: sl.f * (parent.width - 16); width: 16; height: 16; radius: 8; color: "white"; border.width: 1; border.color: Qt.alpha("black", 0.15) }
        MouseArea {
            anchors.fill: parent
            function set(mx) { const v = sl.from + Math.max(0, Math.min(1, mx / width)) * (sl.to - sl.from); sl.moved(Math.round(v / sl.step) * sl.step) }
            onPressed: m => set(m.x)
            onPositionChanged: m => { if (pressed) set(m.x) }
        }
    }
    component Seg: Row {
        id: sg
        property var options: []             // [[valor, rótulo], ...]
        property var value
        signal picked(var v)
        spacing: 4
        Repeater {
            model: sg.options
            Rectangle {
                required property var modelData
                readonly property bool sel: sg.value === modelData[0]
                width: segT.implicitWidth + 18; height: 24; radius: 7
                color: sel ? Finder.accent : segA.containsMouse ? Qt.alpha(Finder.fg, 0.1) : Qt.alpha(Finder.fg, 0.06)
                Text { id: segT; anchors.centerIn: parent; text: parent.modelData[1]; color: parent.sel ? Finder.accentText : Finder.fg; font.family: vo.fm.font; font.pixelSize: 12 }
                MouseArea { id: segA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sg.picked(parent.modelData[0]) }
            }
        }
    }
    component Label: Text { color: Finder.text2; font.family: vo.fm.font; font.pixelSize: 12; font.weight: Font.DemiBold; topPadding: 6 }

    Rectangle {
        id: card
        anchors.right: parent.right; anchors.rightMargin: 16
        y: 60
        width: 300
        height: Math.min(parent.height - 80, body.implicitHeight + 32)
        radius: 16
        color: Finder.light ? Qt.rgba(0.98, 0.98, 0.98, 0.98) : Qt.rgba(0.15, 0.15, 0.16, 0.98)
        border.width: 1; border.color: Qt.alpha(Finder.fg, 0.12)
        MouseArea { anchors.fill: parent }
        Flickable {
            anchors.fill: parent; anchors.margins: 16
            contentHeight: body.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: body
                width: parent.width
                spacing: 6
                Item {
                    width: parent.width; height: 26
                    Text { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 30; elide: Text.ElideRight; text: vo.fm.title; color: Finder.fg; font.family: vo.fm.font; font.pixelSize: 14; font.weight: Font.Bold }
                    Text {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "󰅖"; color: Finder.text2; font.family: vo.fm.iconFont; font.pixelSize: 16
                        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: vo.fm.viewOptions = false }
                    }
                }
                Label { text: I18n.t("Visualização") }
                Seg {
                    options: [["icons", I18n.t("Ícones")], ["list", I18n.t("Lista")], ["columns", I18n.t("Colunas")], ["gallery", I18n.t("Galeria")]]
                    value: vo.fm.viewMode; onPicked: v => vo.fm.viewMode = v
                }
                Label { text: I18n.t("Agrupar por") }
                Flow {
                    width: parent.width; spacing: 4
                    Seg {
                        options: [["none", I18n.t("Nenhum")], ["kind", I18n.t("Tipo")], ["mtime", I18n.t("Modificação")], ["size", I18n.t("Tamanho")]]
                        value: vo.fm.groupBy; onPicked: v => vo.fm.groupBy = v
                    }
                    Seg {
                        options: [["ctime", I18n.t("Criação")], ["atime", I18n.t("Última abertura")], ["tags", I18n.t("Etiquetas")], ["name", I18n.t("Nome")]]
                        value: vo.fm.groupBy; onPicked: v => vo.fm.groupBy = v
                    }
                }
                Label { text: I18n.t("Ordenar por") }
                Flow {
                    width: parent.width; spacing: 4
                    Seg {
                        options: [["name", I18n.t("Nome")], ["type", I18n.t("Tipo")], ["mtime", I18n.t("Modificação")], ["size", I18n.t("Tamanho")]]
                        value: vo.fm.sortKey; onPicked: v => { if (vo.fm.sortKey === v) vo.fm.sortAsc = !vo.fm.sortAsc; else vo.fm.sortKey = v }
                    }
                    Seg {
                        options: [["ctime", I18n.t("Criação")], ["atime", I18n.t("Última abertura")], ["tags", I18n.t("Etiquetas")]]
                        value: vo.fm.sortKey; onPicked: v => { if (vo.fm.sortKey === v) vo.fm.sortAsc = !vo.fm.sortAsc; else vo.fm.sortKey = v }
                    }
                }
                Check { label: I18n.t("Ordem decrescente"); on: !vo.fm.sortAsc; onToggled: vo.fm.sortAsc = !vo.fm.sortAsc }

                // ---- Ícones ----
                Column {
                    width: parent.width; spacing: 6
                    visible: vo.fm.viewMode === "icons"
                    Label { text: I18n.t("Tamanho do ícone: ") + vo.fm.iconSize + " × " + vo.fm.iconSize }
                    Slider { from: 32; to: 256; step: 8; value: vo.fm.iconSize; onMoved: v => vo.fm.iconSize = v }
                    Label { text: I18n.t("Espaçamento da grade") }
                    Slider { from: 0; to: 80; step: 4; value: vo.fm.gridSpacing; onMoved: v => vo.fm.setPref("gridSpacing", v) }
                    Label { text: I18n.t("Posição do nome") }
                    Seg { options: [[false, I18n.t("Embaixo")], [true, I18n.t("À direita")]]; value: vo.fm.labelRight; onPicked: v => vo.fm.setPref("labelRight", v) }
                }
                // ---- Lista ----
                Column {
                    width: parent.width; spacing: 2
                    visible: vo.fm.viewMode === "list"
                    Label { text: I18n.t("Mostrar colunas") }
                    Repeater {
                        model: [["mtime", I18n.t("Data de modificação")], ["ctime", I18n.t("Data de criação")], ["atime", I18n.t("Data da última abertura")],
                                ["size", I18n.t("Tamanho")], ["type", I18n.t("Tipo")], ["tags", I18n.t("Etiquetas")]]
                        Check {
                            required property var modelData
                            label: modelData[1]; on: vo.fm.listCols.includes(modelData[0])
                            onToggled: { const l = vo.fm.listCols.slice(); const i = l.indexOf(modelData[0]); if (i >= 0) l.splice(i, 1); else l.push(modelData[0]); vo.fm.setPref("listCols", l) }
                        }
                    }
                    Check { label: I18n.t("Calcular todos os tamanhos"); on: vo.fm.calcAllSizes; onToggled: vo.fm.setPref("calcAllSizes", !vo.fm.calcAllSizes) }
                }
                Label { text: I18n.t("Tamanho do texto") }
                Seg { options: [[10, "10"], [11, "11"], [12, "12"], [13, "13"], [14, "14"], [16, "16"]]; value: vo.fm.textSize; onPicked: v => vo.fm.setPref("textSize", v) }
                Item { width: 1; height: 4 }
                Check { label: I18n.t("Mostrar informações do item"); on: vo.fm.showItemInfo; onToggled: vo.fm.setPref("showItemInfo", !vo.fm.showItemInfo) }
                Check { label: I18n.t("Mostrar prévia do ícone"); on: vo.fm.showIconPreview; onToggled: vo.fm.setPref("showIconPreview", !vo.fm.showIconPreview) }
                Check { label: I18n.t("Mostrar arquivos ocultos"); on: vo.fm.showHidden; onToggled: vo.fm.showHidden = !vo.fm.showHidden }
                Item { width: 1; height: 6 }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: defT.implicitWidth + 30; height: 30; radius: 8
                    color: defA.containsMouse ? Qt.alpha(Finder.fg, 0.14) : Qt.alpha(Finder.fg, 0.08)
                    Text { id: defT; anchors.centerIn: parent; text: I18n.t("Usar como padrão"); color: Finder.fg; font.family: vo.fm.font; font.pixelSize: 13 }
                    MouseArea { id: defA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: vo.fm.useAsDefaults() }
                }
            }
        }
    }
}
