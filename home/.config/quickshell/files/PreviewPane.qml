// Painel de informações (à direita): miniatura grande, nome, tipo, tamanho,
// datas e, para textos, o começo do conteúdo. Sem seleção, mostra a pasta.
import QtQuick
import QtQuick.Layouts
import "../services"

Rectangle {
    id: pane
    property var fm
    color: Finder.s0
    readonly property var e: fm.focusEntry
    readonly property var many: fm.selectedList.length > 1 ? fm.selectedList : null

    property string peek: ""
    property var meta: ({})
    onEChanged: {
        peek = ""
        meta = {}
        if (e && e.path.startsWith("/") && !e.app) {
            const want = e.path
            fm.request("meta", { path: want }, m => { if (pane.e?.path === want) pane.meta = m }, () => {})
        }
        if (e && !e.dir && e.path.startsWith("/") && /^(text\/|application\/(json|xml|javascript|x-shellscript|toml|x-yaml))/.test(e.type))
            fm.request("peek", { path: e.path }, t => { if (pane.e && t !== null) pane.peek = t }, () => {})
    }

    Rectangle { width: 1; height: parent.height; color: Finder.s1 }

    Flickable {
        anchors.fill: parent
        anchors.margins: 18
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: col
            width: parent.width
            spacing: 12

            FileIcon {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                size: 180
                e: pane.many ? pane.many[0] : pane.e ?? { dir: true, icon: ["folder"], name: pane.fm.listing.name, path: pane.fm.path }
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 3
                text: pane.many ? pane.many.length + I18n.t(" itens selecionados") : pane.e ? pane.fm.label(pane.e) : pane.fm.title
                color: Finder.fg; font.family: pane.fm.font; font.pixelSize: 16; font.bold: true
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: pane.many ? pane.fm.human(pane.many.filter(x => !x.dir).reduce((a, x) => a + x.size, 0))
                    : pane.e ? pane.fm.kind(pane.e) + (pane.e.dir ? "" : " · " + pane.fm.human(pane.e.size)) : pane.fm.entries.length + (pane.fm.entries.length === 1 ? " item" : I18n.t(" itens"))
                color: Finder.text2; font.family: pane.fm.font; font.pixelSize: 12
            }

            // Detalhes
            Rectangle {
                visible: pane.e !== null && !pane.many
                Layout.fillWidth: true
                Layout.topMargin: 6
                implicitHeight: info.implicitHeight + 24
                radius: ShellState.rLg
                color: Finder.s1
                GridLayout {
                    id: info
                    x: 14; y: 12
                    width: parent.width - 28
                    columns: 2; columnSpacing: 12; rowSpacing: 8
                    component K: Text { color: Finder.text3; font.family: pane.fm.font; font.pixelSize: 12 }
                    component V: Text { Layout.fillWidth: true; elide: Text.ElideMiddle; color: Finder.fg; font.family: pane.fm.font; font.pixelSize: 12 }
                    K { text: I18n.t("Criado"); visible: !!pane.meta.ctime }
                    V { text: pane.meta.ctime ? pane.fm.when(pane.meta.ctime) : ""; visible: !!pane.meta.ctime }
                    K { text: I18n.t("Modificado") }
                    V { text: pane.e ? pane.fm.when(pane.e.mtime) : "" }
                    K { text: I18n.t("Último acesso"); visible: !!pane.meta.atime }
                    V { text: pane.meta.atime ? pane.fm.when(pane.meta.atime) : ""; visible: !!pane.meta.atime }
                    K { text: I18n.t("Dimensões"); visible: !!pane.meta.dims }
                    V { text: pane.meta.dims ?? ""; visible: !!pane.meta.dims }
                    K { text: I18n.t("Duração"); visible: !!pane.meta.duration }
                    V { text: pane.meta.duration ?? ""; visible: !!pane.meta.duration }
                    K { text: I18n.t("Páginas"); visible: !!pane.meta.pages }
                    V { text: pane.meta.pages ?? ""; visible: !!pane.meta.pages }
                    K { text: I18n.t("Etiquetas"); visible: (pane.e?.tags ?? []).length > 0 }
                    TagDots { visible: (pane.e?.tags ?? []).length > 0; tags: pane.e?.tags ?? []; ring: "transparent" }
                    K { text: I18n.t("Onde"); visible: pane.fm.searching || pane.fm.listing.trash }
                    V {
                        visible: pane.fm.searching || pane.fm.listing.trash
                        text: pane.e ? (pane.e.origPath || pane.e.path).replace(pane.fm.home, "~").replace(/\/[^/]*$/, "") : ""
                    }
                }
            }

            // Começo de um arquivo de texto
            Rectangle {
                visible: pane.peek !== ""
                Layout.fillWidth: true
                implicitHeight: Math.min(peekText.implicitHeight + 24, 320)
                radius: ShellState.rLg
                color: Finder.s1
                clip: true
                Text {
                    id: peekText
                    x: 12; y: 12
                    width: parent.width - 24
                    text: pane.peek
                    wrapMode: Text.WrapAnywhere
                    color: Finder.fgSoft; font.family: "monospace"; font.pixelSize: 12
                }
            }

            RowLayout {
                visible: pane.e !== null && !pane.fm.listing.trash
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                spacing: 8
                Repeater {
                    // Ações rápidas (Finder): girar e criar PDF para imagens; senão Abrir; e "Mais…"
                    model: pane.e?.image ? [["󰑥", I18n.t("Girar"), () => pane.fm.rotateSel(-90)], ["󰏫", I18n.t("Marcação"), () => pane.fm.markup(pane.e)], ["󰧺", I18n.t("Sem fundo"), () => pane.fm.removeBg()]]
                         : [["󰕄", I18n.t("Abrir"), () => pane.fm.openItem(pane.e)], ["󰋼", I18n.t("Informações"), () => pane.fm.askInfo()]]
                    Rectangle {
                        required property var modelData
                        implicitWidth: btnRow.implicitWidth + 22; implicitHeight: 30; radius: 8
                        color: bArea.containsMouse ? Finder.s4 : Finder.s2
                        Row {
                            id: btnRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text { text: modelData[0]; color: Finder.fg; font.family: pane.fm.iconFont; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                            Text { text: modelData[1]; color: Finder.fg; font.family: pane.fm.font; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea { id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: modelData[2]() }
                    }
                }
            }
        }
    }
}
