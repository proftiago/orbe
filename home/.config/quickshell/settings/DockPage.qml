// Configurações › Aparência › Dock: a dock do monitor externo (dock/Dock.qml)
// e os apps dela, na ordem. Os apps ficam em services/DockState.qml.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

ColumnLayout {
    id: page
    property var app
    property string filter: ""
    spacing: 18

    function entry(id) { DesktopEntries.applications.values.length; return DesktopEntries.byId(id.replace(/\.desktop$/, "")) }
    readonly property var available: {
        const q = filter.trim().toLowerCase()
        return DesktopEntries.applications.values
            .filter(e => !e.noDisplay && !DockState.has(e.id + ".desktop"))
            .filter(e => !q || (e.name + " " + (e.genericName ?? "")).toLowerCase().includes(q))
            .sort((a, b) => a.name.localeCompare(b.name))
            .slice(0, 60)
    }

    Card {
        title: I18n.t("Dock")
        SetSwitch {
            label: I18n.t("Mostrar a dock")
            sub: I18n.t("Barra com os seus apps na borda da tela")
            on: ShellState.dock
            onToggled: ShellState.setDock(!ShellState.dock)
        }
        SetSep {}
        Text { text: I18n.t("Onde aparece"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        SetChoice {
            Layout.fillWidth: true
            model: [["external", I18n.t("Só no monitor externo")], ["all", I18n.t("Em todas as telas")]]
            value: DockState.cfg.screens
            onPicked: v => DockState.set("screens", v)
        }
        SetSep {}
        Text { text: I18n.t("Posição na tela"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        SetChoice {
            Layout.fillWidth: true
            model: [["left", I18n.t("Esquerda")], ["bottom", I18n.t("Embaixo")], ["right", I18n.t("Direita")]]
            value: DockState.cfg.position
            onPicked: v => DockState.set("position", v)
        }
    }

    Card {
        title: I18n.t("Tamanho")
        DockSlider { label: I18n.t("Tamanho dos ícones"); key: "size"; from: 28; to: 72; unit: " px" }
        SetSep {}
        DockSlider { label: I18n.t("Espaço entre os ícones"); key: "spacing"; from: 0; to: 20; unit: " px" }
        SetSep {}
        DockSlider { label: I18n.t("Distância da borda"); key: "margin"; from: 0; to: 32; unit: " px" }
    }

    Card {
        title: I18n.t("Comportamento")
        SetSwitch {
            label: I18n.t("Ocultar e mostrar automaticamente")
            sub: I18n.t("A dock se esconde e aparece quando o mouse encosta na borda; as janelas usam a tela toda")
            on: DockState.cfg.autohide
            onToggled: DockState.set("autohide", !DockState.cfg.autohide)
        }
        SetSep {}
        SetSwitch {
            label: I18n.t("Ampliação")
            sub: I18n.t("O ícone cresce quando o mouse passa por cima, como no macOS")
            on: DockState.cfg.magnify
            onToggled: DockState.set("magnify", !DockState.cfg.magnify)
        }
        DockSlider { visible: DockState.cfg.magnify; label: I18n.t("Quanto amplia"); key: "magnifyScale"; from: 1.1; to: 2.0; step: 0.05; percent: true }
        SetSep {}
        SetSwitch {
            label: I18n.t("Esconder com app em tela cheia")
            sub: I18n.t("Vídeos e jogos ficam sem a dock na frente")
            on: DockState.cfg.hideFullscreen
            onToggled: DockState.set("hideFullscreen", !DockState.cfg.hideFullscreen)
        }
        SetSep {}
        SetSwitch {
            label: I18n.t("Mostrar apps abertos que não estão na dock")
            sub: I18n.t("Aparecem depois de um separador; o botão direito mantém na dock")
            on: DockState.cfg.showRunning
            onToggled: DockState.set("showRunning", !DockState.cfg.showRunning)
        }
    }

    Card {
        title: I18n.t("Visual")
        Text { text: I18n.t("Fundo"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        SetChoice {
            Layout.fillWidth: true
            model: [["glass", I18n.t("Vidro")], ["solid", I18n.t("Sólido")], ["none", I18n.t("Sem fundo")]]
            value: DockState.cfg.style
            onPicked: v => DockState.set("style", v)
        }
        SetSep {}
        SetSwitch {
            label: I18n.t("Pontinho nos apps abertos")
            on: DockState.cfg.indicators
            onToggled: DockState.set("indicators", !DockState.cfg.indicators)
        }
        SetSep {}
        SetSwitch {
            label: I18n.t("Nome do app ao passar o mouse")
            on: DockState.cfg.labels
            onToggled: DockState.set("labels", !DockState.cfg.labels)
        }
        SetSep {}
        SetSwitch {
            label: I18n.t("Botão de apps no começo")
            sub: I18n.t("Abre o lançador (o mesmo do Super + Espaço)")
            on: DockState.cfg.launcher
            onToggled: DockState.set("launcher", !DockState.cfg.launcher)
        }
        SetSep {}
        SetSwitch {
            label: I18n.t("Lixeira no fim")
            on: DockState.cfg.trash
            onToggled: DockState.set("trash", !DockState.cfg.trash)
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Item { Layout.fillWidth: true }
            PillButton { label: I18n.t("Restaurar o visual padrão"); onActivated: DockState.resetCfg() }
        }
    }

    Card {
        title: I18n.t("Apps na dock") + "  ·  " + DockState.pinned.length
        Text {
            visible: DockState.pinned.length === 0
            text: I18n.t("Nenhum app ainda. Adicione abaixo.")
            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13
        }
        Repeater {
            model: DockState.pinned
            ColumnLayout {
                required property string modelData
                required property int index
                Layout.fillWidth: true
                spacing: 8
                SetSep { visible: index > 0 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Image {
                        Layout.preferredWidth: 28; Layout.preferredHeight: 28
                        sourceSize: Qt.size(56, 56)
                        source: ShellState.icon(page.entry(parent.parent.modelData)?.icon || "application-x-executable", "application-x-executable")
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: page.entry(parent.parent.modelData)?.name ?? parent.parent.modelData
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                    }
                    IconBtn { glyph: "󰁝"; enabled: parent.parent.index > 0; onClicked: DockState.move(parent.parent.modelData, -1) }
                    IconBtn { glyph: "󰁅"; enabled: parent.parent.index < DockState.pinned.length - 1; onClicked: DockState.move(parent.parent.modelData, 1) }
                    IconBtn { glyph: "󰅖"; danger: true; onClicked: DockState.remove(parent.parent.modelData) }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Item { Layout.fillWidth: true }
            PillButton { label: I18n.t("Voltar ao padrão"); onActivated: DockState.reset() }
        }
    }

    Card {
        title: I18n.t("Adicionar app")
        Field { placeholder: I18n.t("Buscar app"); text: page.filter; onEdited: v => page.filter = v }
        Repeater {
            model: page.available
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 10
                Image {
                    Layout.preferredWidth: 26; Layout.preferredHeight: 26
                    sourceSize: Qt.size(52, 52)
                    source: ShellState.icon(parent.modelData.icon || "application-x-executable", "application-x-executable")
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: parent.modelData.name
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                }
                PillButton { label: I18n.t("Adicionar"); icon: "󰐕"; onActivated: DockState.add(parent.modelData.id + ".desktop") }
            }
        }
    }

    component IconBtn: Rectangle {
        id: ib
        property string glyph
        property bool danger: false
        signal clicked()
        implicitWidth: 28; implicitHeight: 28; radius: 7
        opacity: enabled ? 1 : 0.3
        color: ibA.containsMouse && enabled ? Qt.alpha(danger ? ShellState.red : ShellState.fg, 0.14) : "transparent"
        Text { anchors.centerIn: parent; text: ib.glyph; color: ib.danger ? ShellState.red : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
        MouseArea { id: ibA; anchors.fill: parent; hoverEnabled: true; cursorShape: ib.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (ib.enabled) ib.clicked() }
    }
}
