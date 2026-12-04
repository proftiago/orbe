// Menu de clique direito. As ações mudam conforme o alvo: pasta, arquivo,
// arquivo compactado, vários itens, lixeira ou o vazio da pasta.
import QtQuick
import "../services"

Item {
    id: cm
    property var fm
    property var target: null           // entrada clicada (null = a pasta)
    property point at
    property bool shown: false
    visible: shown
    z: 90

    readonly property bool multi: fm.selectedList.length > 1
    readonly property bool isArchive: target && !target.dir && /\.(zip|tar|tgz|txz|tbz2|gz|xz|bz2|zst|7z|rar)$/i.test(target.name)

    function openAt(e, pos) { target = e; at = pos; shown = true }
    function close() { shown = false }
    function act(fn) { close(); fn() }

    readonly property var items: {
        const f = fm, t = target
        if (f.listing.trash) return t ? [
            ["󰦛", I18n.t("Restaurar"), "", () => f.restoreSel()],
            ["󰆴", I18n.t("Apagar definitivamente"), "Shift+Del", () => f.askDelete(f.selectedList), true]
        ] : [["󰆴", I18n.t("Esvaziar lixeira"), "", () => f.askDelete("all"), true]]
        if (!t) return [
            ["󰉗", I18n.t("Nova pasta"), "Ctrl+Shift+N", () => f.newFolder()],
            ["󰈔", I18n.t("Novo arquivo de texto"), "", () => f.request("newfile", { dir: f.path }, p => { f.pendingRename = p; f.reload() })],
            ["󰆒", I18n.t("Colar"), "Ctrl+V", () => f.paste()],
            null,
            ["󰆍", I18n.t("Abrir no terminal"), "", () => f.openTerminal(f.path)],
            ["󰓎", f.favorites.includes(f.path) ? I18n.t("Tirar dos favoritos") : I18n.t("Adicionar aos favoritos"), "", () => f.toggleFavorite(f.path)],
            ["󰈉", f.showHidden ? I18n.t("Esconder ocultos") : I18n.t("Mostrar ocultos"), "Ctrl+H", () => f.showHidden = !f.showHidden],
            null,
            ["󰋼", I18n.t("Propriedades da pasta"), "Ctrl+I", () => f.askInfo()]
        ]
        const out = []
        out.push(["󰕄", I18n.t("Abrir"), "Enter", () => f.openSelected()])
        if (!multi && !t.dir) out.push(["󰕄", I18n.t("Abrir com..."), "", () => f.askOpenWith(t)])
        if (!multi && t.dir) {
            out.push(["󰓩", I18n.t("Abrir em nova aba"), I18n.t("Clique do meio"), () => f.newTab(t.path)])
            out.push(["󰆍", I18n.t("Abrir no terminal"), "", () => f.openTerminal(t.path)])
            out.push(["󰓎", f.favorites.includes(t.path) ? I18n.t("Tirar dos favoritos") : I18n.t("Adicionar aos favoritos"), "", () => f.toggleFavorite(t.path)])
        }
        out.push(null)
        out.push(["󰆐", I18n.t("Recortar"), "Ctrl+X", () => f.copySel(true)])
        out.push(["󰆏", I18n.t("Copiar"), "Ctrl+C", () => f.copySel(false)])
        if (!multi && t.dir) out.push(["󰆒", I18n.t("Colar dentro"), "", () => f.paste(t.path)])
        if (!multi) out.push(["󰏫", I18n.t("Renomear"), "F2", () => f.askRename(t)])
        out.push(null)
        out.push(["󰗄", I18n.t("Compactar..."), "", () => f.askCompress()])
        if (!multi && isArchive) out.push(["󰈔", I18n.t("Ver conteúdo"), "Enter", () => f.openArchive(t.path)])
        const archives = f.selectedList.filter(e => !e.dir && f.archiveRe.test(e.path))
        if (archives.length && archives.length === f.selectedList.length) {
            out.push(["󰗅", archives.length > 1 ? I18n.t("Extrair aqui (todos)") : I18n.t("Extrair aqui"), "", () => archives.forEach(a => f.extract(a.path))])
            if (!multi) out.push(["󰉖", I18n.t("Extrair para…"), "", () => f.extractTo(t.path)])
        }
        out.push(null)
        out.push(["󰩺", I18n.t("Mover para a lixeira"), "Del", () => f.trashSel(), true])
        out.push(["󰋼", I18n.t("Propriedades"), "Ctrl+I", () => f.askInfo()])
        return out
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: cm.close()
    }

    Rectangle {
        id: box
        x: Math.min(cm.at.x, cm.width - width - 8)
        y: Math.min(cm.at.y, cm.height - height - 8)
        width: 260
        height: col.implicitHeight + 12
        radius: ShellState.rLg
        color: ShellState.s1
        border.width: 1; border.color: ShellState.s3
        opacity: cm.shown ? 1 : 0
        scale: cm.shown ? 1 : 0.96
        transformOrigin: Item.TopLeft
        Behavior on opacity { NumberAnimation { duration: 90 } }

        Column {
            id: col
            x: 6; y: 6
            width: parent.width - 12
            // Etiquetas coloridas (como no Finder): toque marca/desmarca
            Item {
                id: tagRow
                visible: cm.target !== null && !cm.fm.listing.trash
                width: col.width
                height: visible ? 40 : 0
                readonly property var targets: cm.fm.selectedList.length ? cm.fm.selectedList : (cm.target ? [cm.target] : [])
                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Repeater {
                        model: cm.fm.tagNames
                        Rectangle {
                            required property string modelData
                            readonly property bool on: tagRow.targets.length > 0 && tagRow.targets.every(e => (e.tags ?? []).includes(modelData))
                            width: 22; height: 22; radius: 11
                            color: tagDots.palette[modelData]
                            scale: tArea.containsMouse ? 1.15 : 1
                            Behavior on scale { NumberAnimation { duration: 100 } }
                            border.width: on ? 2 : 0
                            border.color: ShellState.fg
                            Text {
                                anchors.centerIn: parent
                                visible: parent.on
                                text: "󰄬"
                                color: ShellState.fg
                                font.family: cm.fm.iconFont; font.pixelSize: 12
                            }
                            MouseArea {
                                id: tArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { cm.fm.toggleTag(tagRow.targets, parent.modelData); cm.close() }
                            }
                        }
                    }
                }
                TagDots { id: tagDots; visible: false }   // só para usar a paleta
            }
            Repeater {
                model: cm.items
                Item {
                    required property var modelData
                    width: col.width
                    height: modelData ? 36 : 9
                    Rectangle { visible: !parent.modelData; anchors.centerIn: parent; width: parent.width - 20; height: 1; color: ShellState.s3 }
                    Rectangle {
                        visible: parent.modelData !== null
                        anchors.fill: parent
                        radius: ShellState.rMd
                        color: mArea.containsMouse ? (parent.modelData?.[4] ? Qt.alpha(ShellState.red, 0.22) : ShellState.s3) : "transparent"
                        Text {
                            x: 12; anchors.verticalCenter: parent.verticalCenter
                            text: parent.parent.modelData?.[0] ?? ""
                            color: parent.parent.modelData?.[4] ? ShellState.red : ShellState.fg
                            font.family: cm.fm.iconFont; font.pixelSize: 16
                        }
                        Text {
                            x: 42; anchors.verticalCenter: parent.verticalCenter
                            text: parent.parent.modelData?.[1] ?? ""
                            color: parent.parent.modelData?.[4] ? ShellState.red : ShellState.fg
                            font.family: cm.fm.font; font.pixelSize: 13
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                            text: parent.parent.modelData?.[2] ?? ""
                            color: ShellState.textFaint; font.family: cm.fm.font; font.pixelSize: 12
                        }
                        MouseArea { id: mArea; anchors.fill: parent; hoverEnabled: true; onClicked: cm.act(parent.parent.modelData[3]) }
                    }
                }
            }
        }
    }
}
