// Tela dividida: o lado que não está ativo. Mostra a pasta da outra aba numa lista simples
// (pastas primeiro). Clicar ativa este lado; duplo clique numa pasta entra nela; soltar
// arquivos aqui move para esta pasta (Alt/Ctrl copia), como nas outras áreas do app.
import QtQuick
import QtQuick.Controls
import Quickshell
import "../services"

Item {
    id: sp
    property var fm
    property var root                     // FilesWindow (arraste)
    property var listing: ({ entries: [], name: "", parent: null })
    property bool loading: false
    property string error: ""
    property string picked: ""             // item marcado neste lado (sem ativar)
    readonly property string path: fm.splitPath
    readonly property var tabData: fm.split ? fm.tabs[fm.splitTab] : null
    clip: true

    readonly property var entries: {
        const l = (listing.entries ?? []).filter(e => fm.showHidden || !e.name.startsWith("."))
        return l.slice().sort((a, b) => (b.dir === true) - (a.dir === true) || a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: "base" }))
    }
    function load(fresh) {
        if (!visible || !path) return
        if (fresh) { loading = true; error = "" }
        const want = path
        fm.request("list", { path: want, hidden: fm.showHidden, counts: false }, r => {
            if (want !== sp.path) return
            sp.listing = r; sp.loading = false; sp.error = ""
        }, err => { if (want === sp.path) { sp.loading = false; sp.error = err } })
    }
    onPathChanged: { picked = ""; listing = ({ entries: [], name: "", parent: null }); load(true) }
    onVisibleChanged: if (visible) load(true)
    Connections { target: sp.fm; function onSplitTickChanged() { sp.load(false) } }
    Timer { interval: 2500; repeat: true; running: sp.visible && !sp.root.dragging; onTriggered: sp.load(false) }

    // Fundo levemente diferente: deixa claro qual lado está ativo
    Rectangle { anchors.fill: parent; color: Qt.alpha(Finder.fg, Finder.light ? 0.025 : 0.03) }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: sp.fm.focusSplit() }

    // Soltar arquivos no vazio: vão para a pasta deste lado
    DropArea {
        id: paneDrop
        anchors.fill: parent
        keys: ["files"]
        enabled: sp.path.startsWith("/")
        onDropped: sp.fm.transfer(!sp.root.ghost.copyMode, sp.root.dragPaths, sp.path)
        Rectangle { anchors.fill: parent; visible: paneDrop.containsDrag; color: Qt.alpha(Finder.accent, 0.08); border.width: 2; border.color: Qt.alpha(Finder.accent, 0.6) }
    }

    // ---- Cabeçalho: voltar, subir, nome e caminho ----
    Rectangle {
        id: head
        width: parent.width; height: 40
        color: "transparent"
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Finder.sep }
        Row {
            x: 8; anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Repeater {
                model: [["󰁍", "back"], ["󰁝", "up"]]
                Rectangle {
                    required property var modelData
                    readonly property bool ok: modelData[1] === "back" ? (sp.tabData?.back.length ?? 0) > 0 : !!sp.listing.parent
                    width: 26; height: 26; radius: 7
                    color: hb.containsMouse && ok ? Qt.alpha(Finder.fg, 0.08) : "transparent"
                    Text { anchors.centerIn: parent; text: parent.modelData[0]; color: parent.ok ? Finder.fg : Finder.text3; font.family: sp.fm.iconFont; font.pixelSize: 15 }
                    MouseArea {
                        id: hb; anchors.fill: parent; hoverEnabled: true; enabled: parent.ok
                        onClicked: parent.modelData[1] === "back" ? sp.fm.splitBack() : sp.fm.navigateSplit(sp.listing.parent)
                    }
                }
            }
        }
        Column {
            x: 72; width: parent.width - 72 - 40
            anchors.verticalCenter: parent.verticalCenter
            Text {
                width: parent.width; elide: Text.ElideRight
                text: sp.listing.name || sp.path.split("/").filter(x => x).pop() || "/"
                color: Finder.fg; font.family: sp.fm.font; font.pixelSize: 13; font.weight: Font.DemiBold
            }
            Text {
                width: parent.width; elide: Text.ElideMiddle
                text: sp.path.replace(sp.fm.home, "~") + I18n.t("  ·  clique no vazio para usar este lado")
                color: Finder.text3; font.family: sp.fm.font; font.pixelSize: 11
            }
        }
        // Fechar a divisão
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 26; radius: 7
            color: xb.containsMouse ? Qt.alpha(Finder.fg, 0.08) : "transparent"
            Text { anchors.centerIn: parent; text: "󰅖"; color: Finder.text2; font.family: sp.fm.iconFont; font.pixelSize: 14 }
            MouseArea { id: xb; anchors.fill: parent; hoverEnabled: true; onClicked: sp.fm.splitTab = -1 }
        }
    }

    // ---- Lista ----
    ListView {
        id: lv
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: 6 }
        clip: true
        model: sp.entries
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            width: lv.width; height: 28; radius: 7
            readonly property bool sel: sp.picked === modelData.path
            color: rowDrop.containsDrag ? Qt.alpha(Finder.accent, 0.3) : sel ? Qt.alpha(Finder.fg, 0.12) : rowMa.containsMouse ? Qt.alpha(Finder.fg, 0.05)
                 : index % 2 ? Finder.rowAlt : "transparent"
            FileIcon { id: ic; x: 8; anchors.verticalCenter: parent.verticalCenter; e: row.modelData; size: 18 }
            Text {
                anchors { left: ic.right; leftMargin: 8; right: info.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                text: sp.fm.label(row.modelData); elide: Text.ElideMiddle
                color: Finder.fg; font.family: sp.fm.font; font.pixelSize: 13
            }
            Text {
                id: info
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                width: Math.min(150, sp.width * 0.32); horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
                text: row.modelData.dir ? sp.fm.when(row.modelData.mtime) : sp.fm.human(row.modelData.size) + "  ·  " + sp.fm.when(row.modelData.mtime)
                color: Finder.text2; font.family: sp.fm.font; font.pixelSize: 11
            }
            // Pasta como destino de arraste
            DropArea {
                id: rowDrop
                anchors.fill: parent
                keys: ["files"]
                enabled: row.modelData.dir && row.modelData.path.startsWith("/") && !sp.root.dragPaths.includes(row.modelData.path)
                onDropped: sp.fm.transfer(!sp.root.ghost.copyMode, sp.root.dragPaths, row.modelData.path)
            }
            MouseArea {
                id: rowMa; anchors.fill: parent; hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                // Um clique marca o item; botão direito ativa este lado com ele selecionado (aí o menu completo vale)
                onClicked: m => { if (m.button === Qt.RightButton) sp.fm.focusSplit(row.modelData.path); else sp.picked = row.modelData.path }
                onDoubleClicked: row.modelData.dir ? sp.fm.navigateSplit(row.modelData.path) : sp.fm.openItem(row.modelData)
            }
        }
    }
    Text {
        anchors.centerIn: lv
        visible: lv.count === 0
        width: parent.width - 40; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
        text: sp.loading ? I18n.t("Carregando…") : sp.error ? sp.error : I18n.t("Pasta vazia")
        color: Finder.text3; font.family: sp.fm.font; font.pixelSize: 13
    }
}
