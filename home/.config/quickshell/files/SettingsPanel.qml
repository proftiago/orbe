// Ajustes do Arquivos (Ctrl+,), como os Ajustes do Finder: Geral, Barra
// lateral e Avançado.
import QtQuick
import QtQuick.Layouts
import "../services"
import "../kit"

Item {
    id: sp
    property var fm
    visible: fm.settingsOpen
    z: 84
    property string tab: "general"

    Rectangle { anchors.fill: parent; color: Finder.bg; opacity: 0.45 }
    MouseArea { anchors.fill: parent; onPressed: sp.fm.settingsOpen = false }

    component Check: Item {
        id: ck
        property string label
        property bool on: false
        signal toggled()
        width: parent ? parent.width : 200; height: 28
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16; radius: 4
            color: ck.on ? Finder.accent : "transparent"
            border.width: ck.on ? 0 : 1.5; border.color: Finder.text3
            Text { anchors.centerIn: parent; visible: ck.on; text: "󰄬"; color: Finder.accentText; font.family: sp.fm.iconFont; font.pixelSize: 12 }
        }
        Text { x: 26; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 26; elide: Text.ElideRight; text: ck.label; color: Finder.fg; font.family: sp.fm.font; font.pixelSize: 13 }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ck.toggled() }
    }
    component Seg: Flow {
        id: sg
        property var options: []
        property var value
        signal picked(var v)
        width: parent ? parent.width : 300
        spacing: 4
        Repeater {
            model: sg.options
            Rectangle {
                required property var modelData
                readonly property bool sel: sg.value === modelData[0]
                width: segT.implicitWidth + 20; height: 26; radius: 7
                color: sel ? Finder.accent : segA.containsMouse ? Qt.alpha(Finder.fg, 0.1) : Qt.alpha(Finder.fg, 0.06)
                Text { id: segT; anchors.centerIn: parent; text: parent.modelData[1]; color: parent.sel ? Finder.accentText : Finder.fg; font.family: sp.fm.font; font.pixelSize: 12 }
                MouseArea { id: segA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sg.picked(parent.modelData[0]) }
            }
        }
    }
    component Label: Text { color: Finder.text2; font.family: sp.fm.font; font.pixelSize: 12; font.weight: Font.DemiBold; topPadding: 8 }

    function sideToggle(k) { const h = Object.assign({}, fm.sidebarHide); if (h[k]) delete h[k]; else h[k] = true; fm.setPref("sidebarHide", h) }
    function place(icon) { return fm.places.places.find(p => p.icon === icon)?.path }

    Rectangle {
        anchors.centerIn: parent
        width: 460
        height: Math.min(parent.height - 60, col.implicitHeight + 40)
        radius: 18
        color: Finder.light ? Qt.rgba(0.98, 0.98, 0.98, 0.99) : Qt.rgba(0.15, 0.15, 0.16, 0.99)
        border.width: 1; border.color: Qt.alpha(Finder.fg, 0.12)
        MouseArea { anchors.fill: parent }
        Flickable {
            anchors.fill: parent; anchors.margins: 20
            contentHeight: col.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: col
                width: parent.width
                spacing: 4
                Item {
                    width: parent.width; height: 30
                    Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Ajustes do Arquivos"); color: Finder.fg; font.family: sp.fm.font; font.pixelSize: 16; font.weight: Font.Bold }
                    Text {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "󰅖"; color: Finder.text2; font.family: sp.fm.iconFont; font.pixelSize: 17
                        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: sp.fm.settingsOpen = false }
                    }
                }
                // Abas
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    bottomPadding: 6
                    Repeater {
                        model: [["general", "󰒓", I18n.t("Geral")], ["tags", "󰓹", I18n.t("Etiquetas")], ["sidebar", "󰞘", I18n.t("Barra lateral")], ["advanced", "󰒔", I18n.t("Avançado")]]
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: sp.tab === modelData[0]
                            width: 92; height: 52; radius: 10
                            color: sel ? Qt.alpha(Finder.fg, 0.12) : tA.containsMouse ? Qt.alpha(Finder.fg, 0.06) : "transparent"
                            Column {
                                anchors.centerIn: parent; spacing: 2
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[1]; color: parent.parent.sel ? Finder.accent : Finder.text2; font.family: sp.fm.iconFont; font.pixelSize: 20 }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[2]; color: Finder.fg; font.family: sp.fm.font; font.pixelSize: 12 }
                            }
                            MouseArea { id: tA; anchors.fill: parent; hoverEnabled: true; onClicked: sp.tab = modelData[0] }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Qt.alpha(Finder.fg, 0.08) }

                // ---- Geral ----
                Column {
                    width: parent.width; spacing: 4
                    visible: sp.tab === "general"
                    Label { text: I18n.t("Novas janelas e abas (Ctrl+N) mostram:") }
                    Seg {
                        options: [["", sp.fm.home.split("/").pop()], ["recent:", I18n.t("Recentes")], [sp.place("folder-documents"), I18n.t("Documentos")],
                                  [sp.place("folder-download"), I18n.t("Downloads")], [sp.place("user-desktop"), I18n.t("Área de trabalho")]].filter(o => o[0] !== undefined)
                        value: sp.fm.newWindowPath; onPicked: v => sp.fm.setPref("newWindowPath", v)
                    }
                    Label { text: I18n.t("Teclado") }
                    Check { label: I18n.t("Enter renomeia, Ctrl+↓ abre (como no Mac)"); on: sp.fm.enterRenames; onToggled: sp.fm.setPref("enterRenames", !sp.fm.enterRenames) }
                    Label { text: I18n.t("Janela") }
                    Check { label: I18n.t("Mostrar barra lateral (Ctrl+Alt+S)"); on: sp.fm.showSidebar; onToggled: sp.fm.setPref("showSidebar", !sp.fm.showSidebar) }
                    Check { label: I18n.t("Mostrar barra de abas sempre (Ctrl+Shift+T)"); on: sp.fm.showTabBar; onToggled: sp.fm.setPref("showTabBar", !sp.fm.showTabBar) }
                    Check { label: I18n.t("Mostrar barra de caminho (Ctrl+Alt+P)"); on: sp.fm.showPathBar; onToggled: sp.fm.setPref("showPathBar", !sp.fm.showPathBar) }
                    Check { label: I18n.t("Mostrar barra de status (Ctrl+/)"); on: sp.fm.showStatusBar; onToggled: sp.fm.setPref("showStatusBar", !sp.fm.showStatusBar) }
                    Check { label: I18n.t("Mostrar painel de prévia (Ctrl+Shift+P)"); on: sp.fm.showPreview; onToggled: sp.fm.showPreview = !sp.fm.showPreview }
                }
                // ---- Etiquetas: renomear, mudar cor, criar, apagar ----
                Column {
                    width: parent.width; spacing: 2
                    visible: sp.tab === "tags"
                    Label { text: I18n.t("Clique no nome para renomear. As criadas por você podem mudar de cor e ser apagadas.") ; width: parent.width; wrapMode: Text.Wrap }
                    Repeater {
                        model: sp.fm.tagNames
                        Item {
                            required property string modelData
                            width: parent.width; height: 32
                            Rectangle { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; radius: 7; color: Finder.tagColor(parent.modelData) }
                            Text {
                                x: 28; anchors.verticalCenter: parent.verticalCenter
                                text: sp.fm.tagLabel(parent.modelData); color: Finder.fg; font.family: sp.fm.font; font.pixelSize: 13
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { sp.fm.settingsOpen = false; sp.fm.dialogData = { id: parent.parent.modelData, name: sp.fm.tagLabel(parent.parent.modelData) }; sp.fm.dialog = "tagname" } }
                            }
                            Text {
                                visible: parent.modelData.startsWith("c:")
                                anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                                text: "󰆴"; color: Finder.red; font.family: sp.fm.iconFont; font.pixelSize: 15
                                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: sp.fm.deleteTag(parent.parent.modelData) }
                            }
                        }
                    }
                    Rectangle {
                        width: ntT.implicitWidth + 28; height: 30; radius: 8
                        color: ntA.containsMouse ? Qt.alpha(Finder.fg, 0.14) : Qt.alpha(Finder.fg, 0.08)
                        Text { id: ntT; anchors.centerIn: parent; text: I18n.t("+ Nova etiqueta"); color: Finder.fg; font.family: sp.fm.font; font.pixelSize: 13 }
                        MouseArea { id: ntA; anchors.fill: parent; hoverEnabled: true; onClicked: { sp.fm.settingsOpen = false; sp.fm.dialogData = { id: "", name: "" }; sp.fm.dialog = "tagname" } }
                    }
                }
                // ---- Barra lateral ----
                Column {
                    width: parent.width; spacing: 0
                    visible: sp.tab === "sidebar"
                    Label { text: I18n.t("Mostrar estes itens na barra lateral:") }
                    Repeater {
                        model: [["airdrop", I18n.t("Celular (Ponte)")], ["recent", I18n.t("Recentes")], ["apps", I18n.t("Aplicativos")], ["home", sp.fm.home.split("/").pop()],
                                ["desktop", I18n.t("Área de trabalho")], ["documents", I18n.t("Documentos")], ["downloads", I18n.t("Downloads")],
                                ["pictures", I18n.t("Imagens")], ["music", I18n.t("Músicas")], ["videos", I18n.t("Vídeos")], ["projects", I18n.t("Projetos")],
                                ["cloud", I18n.t("Nuvem (Google Drive)")], ["computer", I18n.t("Computador")], ["drives", I18n.t("Discos e pendrives")],
                                ["network", I18n.t("Rede")], ["trash", I18n.t("Lixeira")], ["tags", I18n.t("Etiquetas")]]
                        Check {
                            required property var modelData
                            label: modelData[1]; on: !sp.fm.sidebarHide[modelData[0]]
                            onToggled: sp.sideToggle(modelData[0])
                        }
                    }
                }
                // ---- Avançado ----
                Column {
                    width: parent.width; spacing: 4
                    visible: sp.tab === "advanced"
                    Label { text: I18n.t("Arquivos") }
                    Check { label: I18n.t("Mostrar todas as extensões de arquivo"); on: sp.fm.showExtensions; onToggled: sp.fm.setPref("showExtensions", !sp.fm.showExtensions) }
                    Check { label: I18n.t("Avisar antes de mudar uma extensão"); on: sp.fm.warnExtension; onToggled: sp.fm.setPref("warnExtension", !sp.fm.warnExtension) }
                    Check { label: I18n.t("Avisar antes de esvaziar a Lixeira"); on: sp.fm.warnEmptyTrash; onToggled: sp.fm.setPref("warnEmptyTrash", !sp.fm.warnEmptyTrash) }
                    Check { label: I18n.t("Apagar da Lixeira o que está lá há mais de 30 dias"); on: sp.fm.purgeTrash; onToggled: sp.fm.setPref("purgeTrash", !sp.fm.purgeTrash) }
                    Check { label: I18n.t("Manter pastas no topo ao ordenar por nome"); on: sp.fm.foldersFirst; onToggled: sp.fm.setPref("foldersFirst", !sp.fm.foldersFirst) }
                    Label { text: I18n.t("Ao fazer uma busca:") }
                    Seg {
                        options: [["computer", I18n.t("Buscar neste computador")], ["folder", I18n.t("Buscar na pasta atual")]]
                        value: sp.fm.searchScope; onPicked: v => sp.fm.searchScope = v
                    }
                }
            }
        }
    }
}
