// Barra lateral do app Arquivos, como a do Finder (macOS Tahoe): painel
// flutuante com as seções Favoritos (Recentes, Aplicativos, pasta pessoal,
// pastas do usuário e as que você fixou), Nuvem, Locais (Computador, discos,
// pendrives, Rede, Lixeira), Etiquetas e Buscas salvas. Passar o mouse num
// título mostra "Ocultar/Mostrar"; arrastar arquivos para um lugar move
// (Alt/Ctrl copia). O que aparece se escolhe em Ajustes (Ctrl+,).
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../kit"

Rectangle {
    id: bar
    property var fm
    // De ponta a ponta (Liquid Glass): vidro do topo ao rodapé, com a borda
    // especular de 1 px à direita
    radius: 0
    color: Finder.sidebar
    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Finder.sep }
    Rectangle { anchors.right: parent.right; anchors.rightMargin: 1; width: 1; height: parent.height; color: Finder.specular; opacity: 0.5 }
    // Seleção do Finder: cápsula cinza translúcida (texto e ícone continuam coloridos)
    readonly property color selColor: Finder.sideSel
    readonly property color hoverColor: Qt.alpha(Finder.fg, 0.05)
    function hidden(k) { return fm.sidebarHide[k] === true }
    function isCollapsed(k) { return fm.collapsed[k] === true }
    function toggleSection(k) { const c = Object.assign({}, fm.collapsed); if (c[k]) delete c[k]; else c[k] = true; fm.setPref("collapsed", c) }

    function moveFav(from, to) {
        const l = fm.favorites.slice()
        const [x] = l.splice(from, 1)
        l.splice(to, 0, x)
        fm.setPref("favorites", l)
    }
    readonly property var favItems: fm.favorites.map(p => ({ name: p.split("/").filter(x => x).pop() || "/", path: p }))
    readonly property var cloud: fm.places.places.filter(p => p.icon === "folder-gdrive")
    readonly property var userDirs: fm.places.places.filter(p => p.icon !== "folder-gdrive")
    readonly property var placeKey: ({ "user-desktop": "desktop", "folder-documents": "documents", "folder-download": "downloads",
                                       "folder-pictures": "pictures", "folder-music": "music", "folder-videos": "videos", "folder": "projects" })

    component Place: Rectangle {
        id: pl
        property string label
        property string icon
        property string glyph: ""            // ícone de fonte (no lugar da imagem)
        property color tint: Finder.accent
        property string target
        property bool sel: bar.fm.path === target && !bar.fm.searching
        property bool canEject: false
        property bool dropOk: target.startsWith("/") || target.startsWith("trash")
        signal clicked()
        signal rightClicked(point pos)
        signal ejected()
        width: parent ? parent.width : 0
        height: 28; radius: 8
        color: dropHere.containsDrag ? Qt.alpha(Finder.accent, 0.3) : sel ? bar.selColor : plArea.containsMouse ? bar.hoverColor : "transparent"
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Text {
            visible: pl.glyph !== ""
            x: 9; anchors.verticalCenter: parent.verticalCenter
            width: 18; horizontalAlignment: Text.AlignHCenter
            text: pl.glyph; color: pl.tint
            font.family: bar.fm.iconFont; font.pixelSize: 16
        }
        Image {
            id: plIcon
            visible: pl.glyph === ""
            x: 9; anchors.verticalCenter: parent.verticalCenter
            width: 18; height: 18
            source: pl.glyph === "" ? Finder.icon(pl.icon, "folder") : ""
            sourceSize: Qt.size(40, 40)
        }
        Text {
            anchors.left: parent.left; anchors.leftMargin: 36
            anchors.right: parent.right; anchors.rightMargin: pl.canEject ? 30 : 10
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: pl.label
            color: Finder.fg
            font.family: bar.fm.font; font.pixelSize: 13
        }
        MouseArea {
            id: plArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: m => {
                if (m.button === Qt.RightButton) pl.rightClicked(mapToItem(null, m.x, m.y))
                else if (m.button === Qt.MiddleButton) bar.fm.newTab(pl.target)
                else pl.clicked()
            }
        }
        Rectangle {
            visible: pl.canEject
            anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
            width: 22; height: 22; radius: 6
            color: ejArea.containsMouse ? Qt.alpha(Finder.fg, 0.1) : "transparent"
            Text { anchors.centerIn: parent; text: "󰇪"; color: Finder.text2; font.family: bar.fm.iconFont; font.pixelSize: 14 }
            MouseArea { id: ejArea; anchors.fill: parent; hoverEnabled: true; onClicked: pl.ejected() }
        }
        // Soltar arquivos arrastados aqui: move (Alt/Ctrl: copia)
        Timer { id: plSpring; interval: 1100; onTriggered: if (dropHere.containsDrag && pl.target.startsWith("/")) bar.fm.navigateRoot(pl.target) }
        DropArea {
            id: dropHere
            anchors.fill: parent
            keys: ["files"]
            enabled: pl.dropOk
            onEntered: plSpring.restart()
            onExited: plSpring.stop()
            onDropped: d => {
                plSpring.stop()
                const src = bar.root.dragPaths
                if (pl.target.startsWith("trash")) { bar.fm.request("trash", { paths: src }, () => {}); return }
                if (bar.root?.ghost.aliasMode) { bar.fm.request("alias", { paths: src, dest: pl.target }, () => {}); return }
                bar.fm.transfer(!(bar.root?.ghost.copyMode ?? false), src, pl.target)
            }
        }
    }
    readonly property var root: parent?.parent ?? null       // FilesWindow (para o "fantasma" do arraste)

    component Header: Item {
        id: hd
        property string text
        property string key
        width: parent ? parent.width : 0
        height: 30
        Text {
            x: 10; y: 12
            text: hd.text
            color: Finder.text3
            font.family: bar.fm.font; font.pixelSize: 11; font.weight: Font.Bold
        }
        Text {
            visible: hdA.containsMouse
            anchors.right: parent.right; anchors.rightMargin: 8; y: 10
            text: bar.isCollapsed(hd.key) ? "󰅂" : "󰅀"
            color: Finder.text3; font.family: bar.fm.iconFont; font.pixelSize: 13
        }
        MouseArea { id: hdA; anchors.fill: parent; hoverEnabled: true; onClicked: bar.toggleSection(hd.key) }
    }

    // Semáforo do Mac: fechar, minimizar (esconde; Super+E volta) e tela cheia
    TrafficLights { id: lights; x: 16; y: 16; fm: bar.fm }

    Flickable {
        anchors.fill: parent
        anchors.margins: 8
        anchors.topMargin: 38
        contentHeight: col.implicitHeight + 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            width: parent.width
            spacing: 1

            // ---- Favoritos ----
            Header {
                text: I18n.t("Favoritos"); key: "fav"
                // Soltar pastas no título "Favoritos" fixa elas na barra lateral (como no Finder)
                DropArea {
                    anchors.fill: parent
                    keys: ["files"]
                    onDropped: { for (const p of bar.root.dragPaths) if (!bar.fm.favorites.includes(p)) bar.fm.toggleFavorite(p) }
                    Rectangle { anchors.fill: parent; radius: 8; visible: parent.containsDrag; color: Qt.alpha(Finder.accent, 0.3) }
                }
            }
            Column {
                width: col.width; spacing: 1
                visible: !bar.isCollapsed("fav")
                // "AirDrop" do Orbe: a Ponte com o celular. Soltar arquivos aqui manda para o celular
                Place {
                    visible: !bar.hidden("airdrop")
                    label: I18n.t("Celular (Ponte)"); glyph: "󰄜"; target: bar.fm.home + "/Downloads/Ponte"
                    dropOk: false
                    onClicked: bar.fm.navigateRoot(target)
                    DropArea { anchors.fill: parent; keys: ["files"]; onDropped: bar.fm.sharePhone(bar.root.dragPaths.map(p => ({ path: p, dir: false })))
                        Rectangle { anchors.fill: parent; radius: 8; visible: parent.containsDrag; color: Qt.alpha(Finder.accent, 0.3) } }
                }
                Place { visible: !bar.hidden("recent"); label: I18n.t("Recentes"); glyph: "󰥔"; target: "recent:"; onClicked: bar.fm.navigateRoot(target); dropOk: false }
                Place { visible: !bar.hidden("apps"); label: I18n.t("Aplicativos"); glyph: "󰀻"; target: "apps:"; onClicked: bar.fm.navigateRoot(target); dropOk: false }
                Place { visible: !bar.hidden("home"); label: bar.fm.home.split("/").pop(); glyph: "󰋜"; target: bar.fm.home; onClicked: bar.fm.navigateRoot(target) }
                Repeater {
                    model: bar.userDirs
                    Place {
                        required property var modelData
                        visible: !bar.hidden(bar.placeKey[modelData.icon] ?? modelData.path)
                        label: modelData.name; target: modelData.path
                        glyph: ({ "user-desktop": "󰍹", "folder-documents": "󰈙", "folder-download": "󰇚", "folder-pictures": "󰋩",
                                  "folder-music": "󰎈", "folder-videos": "󰕧" })[modelData.icon] ?? "󰉋"
                        onClicked: bar.fm.navigateRoot(target)
                    }
                }
                // Pasta cofre: trancada abre a janela do rosto/senha
                Place {
                    visible: Privacy.vaultExists
                    label: I18n.t("Cofre")
                    glyph: Privacy.vaultOpen ? "󰌿" : "󰌾"
                    target: Privacy.vaultPath
                    onClicked: Privacy.vaultOpen ? bar.fm.navigateRoot(target) : Privacy.openVault()
                }
                // Pastas fixadas: arraste para cima/baixo para mudar a ordem
                Repeater {
                    id: favRep
                    model: bar.favItems
                    Place {
                        id: fav
                        required property var modelData
                        required property int index
                        label: modelData.name; glyph: "󰉋"; target: modelData.path
                        onClicked: bar.fm.navigateRoot(target)
                        onRightClicked: pos => bar.root.menu.openItems([
                            { icon: "󰉋", text: I18n.t("Abrir"), fn: () => bar.fm.navigateRoot(fav.target) },
                            { icon: "󰓩", text: I18n.t("Abrir em nova aba"), fn: () => bar.fm.newTab(fav.target) },
                            null,
                            { icon: "󰁝", text: I18n.t("Mover para cima"), enabled: fav.index > 0, fn: () => bar.moveFav(fav.index, fav.index - 1) },
                            { icon: "󰁅", text: I18n.t("Mover para baixo"), enabled: fav.index < bar.favItems.length - 1, fn: () => bar.moveFav(fav.index, fav.index + 1) },
                            null,
                            { icon: "󰅖", text: I18n.t("Remover da barra lateral"), fn: () => bar.fm.toggleFavorite(fav.target) }
                        ], bar.root.mapFromItem(null, pos.x, pos.y))
                        // alça invisível: arrastar o item reordena
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton
                            property real sy: 0
                            property bool moved: false
                            onPressed: m => { sy = m.y; moved = false }
                            onPositionChanged: m => {
                                const d = Math.round((m.y - sy) / 29)
                                if (d !== 0) {
                                    const to = Math.max(0, Math.min(bar.favItems.length - 1, fav.index + d))
                                    if (to !== fav.index) { bar.moveFav(fav.index, to); sy += d * 29 }
                                    moved = true
                                }
                            }
                            onClicked: if (!moved) bar.fm.navigateRoot(fav.target)
                        }
                    }
                }
            }

            // ---- Nuvem (Google Drive montado pelo rclone) ----
            Header { visible: bar.cloud.length > 0 && !bar.hidden("cloud"); text: I18n.t("Nuvem"); key: "cloud" }
            Column {
                width: col.width; spacing: 1
                visible: bar.cloud.length > 0 && !bar.hidden("cloud") && !bar.isCollapsed("cloud")
                Repeater {
                    model: bar.cloud
                    Place {
                        required property var modelData
                        label: modelData.name; glyph: "󰊶"; target: modelData.path
                        onClicked: bar.fm.navigateRoot(target)
                    }
                }
            }

            // ---- Locais ----
            Header { text: I18n.t("Locais"); key: "loc" }
            Column {
                width: col.width; spacing: 1
                visible: !bar.isCollapsed("loc")
                Place { visible: !bar.hidden("computer"); label: bar.fm.rootName; glyph: "󰋊"; target: "/"; onClicked: bar.fm.navigateRoot(target) }
                Repeater {
                    model: bar.hidden("drives") ? [] : bar.fm.volumes
                    Place {
                        required property var modelData
                        label: modelData.name
                        glyph: modelData.encrypted && !modelData.mounted ? "󰌾" : modelData.removable ? "󰕓" : "󰋊"
                        target: modelData.path ?? "\u0000"
                        canEject: modelData.mounted && modelData.canEject
                        onClicked: bar.fm.openVolume(modelData)
                        onEjected: bar.fm.ejectVolume(modelData)
                    }
                }
                // Servidores conectados antes (Ctrl+K)
                Repeater {
                    model: bar.hidden("network") ? [] : bar.fm.recentServers.slice(0, 4)
                    Place {
                        required property string modelData
                        label: modelData.replace(/^[a-z]+:\/\//, ""); glyph: "󰒋"; target: modelData; dropOk: false
                        onClicked: bar.fm.connectTo(modelData)
                    }
                }
                Place { visible: !bar.hidden("network"); label: I18n.t("Rede"); glyph: "󰛳"; target: "network:///"; dropOk: false; onClicked: bar.fm.navigateRoot(target) }
                Place { visible: !bar.hidden("trash"); label: I18n.t("Lixeira"); glyph: "󰩺"; target: "trash:///"; sel: bar.fm.listing.trash && !bar.fm.searching; onClicked: bar.fm.navigateRoot(target) }
            }

            // ---- Etiquetas: clique mostra todos os arquivos daquela cor ----
            Header { visible: !bar.hidden("tags"); text: I18n.t("Etiquetas"); key: "tags" }
            Column {
                width: col.width; spacing: 1
                visible: !bar.hidden("tags") && !bar.isCollapsed("tags")
                Repeater {
                    model: bar.fm.tagNames
                    Rectangle {
                        id: tg
                        required property string modelData
                        readonly property string target: "tag:" + modelData
                        readonly property bool sel: bar.fm.path === target && !bar.fm.searching
                        width: col.width
                        height: 28; radius: 8
                        color: tgDrop.containsDrag ? Qt.alpha(Finder.accent, 0.3) : sel ? bar.selColor : tgArea.containsMouse ? bar.hoverColor : "transparent"
                        Rectangle {
                            x: 13; anchors.verticalCenter: parent.verticalCenter
                            width: 12; height: 12; radius: 6
                            color: Finder.tagColor(tg.modelData)
                        }
                        Text {
                            x: 36; anchors.verticalCenter: parent.verticalCenter
                            text: bar.fm.tagLabel(tg.modelData)
                            color: Finder.fg
                            font.family: bar.fm.font; font.pixelSize: 13
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            visible: (bar.fm.tagCounts[tg.modelData] ?? 0) > 0
                            text: bar.fm.tagCounts[tg.modelData] ?? ""
                            color: Finder.text3
                            font.family: bar.fm.font; font.pixelSize: 12
                        }
                        MouseArea {
                            id: tgArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: m => {
                                if (m.button !== Qt.RightButton) { bar.fm.navigateRoot(tg.target); return }
                                const id = tg.modelData
                                const colors = id.startsWith("c:") ? [null].concat(bar.fm.tagColorChoices.map(c => ({ icon: "●", text: c, fn: () => bar.fm.setTagColor(id, c) }))) : []
                                bar.root.menu.openItems([
                                    { icon: "󰏫", text: I18n.t("Renomear etiqueta…"), fn: () => { bar.fm.dialogData = { id: id, name: bar.fm.tagLabel(id) }; bar.fm.dialog = "tagname" } },
                                    { icon: "󰆴", text: I18n.t("Apagar etiqueta"), danger: true, enabled: id.startsWith("c:"), fn: () => bar.fm.deleteTag(id) },
                                    null,
                                    { icon: "󰐕", text: I18n.t("Nova etiqueta…"), fn: () => { bar.fm.dialogData = { id: "", name: "" }; bar.fm.dialog = "tagname" } }
                                ], mapToItem(bar.root, m.x, m.y))
                            }
                        }
                        // Soltar arquivos aqui marca com a etiqueta (como no Finder)
                        DropArea {
                            id: tgDrop
                            anchors.fill: parent
                            keys: ["files"]
                            onDropped: bar.fm.request("tag", { paths: bar.root.dragPaths, tag: tg.modelData, on: true }, () => { bar.fm.reload(); bar.fm.refreshTags() })
                        }
                    }
                }
            }
            Place {
                visible: !bar.hidden("tags") && !bar.isCollapsed("tags")
                label: I18n.t("Nova etiqueta…"); glyph: "󰐕"; tint: Finder.text2; target: "\u0000newtag"; dropOk: false
                onClicked: { bar.fm.dialogData = { id: "", name: "" }; bar.fm.dialog = "tagname" }
            }
            TagDots { id: tagPalette; visible: false }

            // ---- Buscas salvas (pastas inteligentes) ----
            Header { visible: bar.fm.smartFolders.length > 0; text: I18n.t("Buscas"); key: "smart" }
            Column {
                width: col.width; spacing: 1
                visible: bar.fm.smartFolders.length > 0 && !bar.isCollapsed("smart")
                Repeater {
                    model: bar.fm.smartFolders
                    Place {
                        required property var modelData
                        required property int index
                        label: modelData.name; glyph: "󰉓"; target: "\u0000smart" + index
                        sel: bar.fm.searching && bar.fm.query === (modelData.query || "") && bar.fm.searchKind === (modelData.kind || "")
                        dropOk: false
                        onClicked: bar.fm.openSmart(modelData)
                        onRightClicked: bar.fm.removeSmart(index)     // clique direito tira a busca
                    }
                }
            }
        }
    }
}
