// Widgets na área de trabalho: relógio grande, próximos compromissos, próximo
// jogo do Flamengo (e onde assistir), o celular (bateria, temperatura e uso,
// pela ponte orbe-celular) e tarefas de hoje, no canto esquerdo do wallpaper. Ficam por baixo das janelas
// e só aparecem quando a área de trabalho está vazia (o terminal é
// transparente e eles apareceriam por trás). Desligar: Configurações ›
// Aparência › Widgets na área de trabalho.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "../services"

Scope {
    // Estado do celular, gravado pelo serviço orbe-celular (só na rede de casa)
    property var phone: null
    readonly property bool phoneFresh: !!phone && (Today.now / 1000 - phone.recv) < 1800
    FileView {
        path: Quickshell.env("HOME") + "/.cache/orbe/celular.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { phone = JSON.parse(text()) } catch (e) { phone = null } }
        onLoadFailed: phone = null
    }
    function hm(s) { return Math.floor(s / 3600) + "h" + String(Math.floor(s % 3600 / 60)).padStart(2, "0") }
    function pct(p10) { return (p10 / 10).toLocaleString(I18n.locale, "f", 1) + "%" }

    Variants {
        model: ShellState.widgets ? Quickshell.screens : []
        PanelWindow {
            id: w
            required property var modelData
            readonly property var hmon: Hyprland.monitors.values.find(m => m.name === modelData.name) ?? null
            readonly property bool empty: (hmon?.activeWorkspace?.toplevels?.values?.length ?? 0) === 0
            screen: modelData
            visible: empty || box.opacity > 0
            anchors { top: true; left: true }
            margins.top: 96
            margins.left: 48
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "orbe-widgets"
            color: "transparent"
            implicitWidth: 330
            implicitHeight: col.implicitHeight + 10

            Item {
                id: box
                anchors.fill: parent
                opacity: w.empty ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

                ColumnLayout {
                    id: col
                    width: parent.width
                    spacing: 14

                    // Relógio
                    Column {
                        spacing: -4
                        Text {
                            text: { const d = new Date(Today.now); return ShellState.clock24 ? d.toLocaleTimeString(I18n.locale, "HH:mm") : ((d.getHours() % 12) || 12) + d.toLocaleTimeString(I18n.locale, ":mm") }
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 76; font.weight: Font.Light
                            style: Text.Raised; styleColor: "#40000000"
                        }
                        Text {
                            text: { const t = new Date(Today.now).toLocaleDateString(I18n.locale, I18n.locale.name.startsWith("pt") ? "dddd, d 'de' MMMM" : "dddd, MMMM d"); return t.charAt(0).toUpperCase() + t.slice(1) }
                            color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 17; font.weight: Font.Medium
                            style: Text.Raised; styleColor: "#40000000"
                        }
                    }

                    // Próximos compromissos
                    Card {
                        glyph: "󰃭"
                        title: I18n.t("Próximos")
                        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "agenda", "toggle"])
                        Text {
                            visible: Today.upcoming.length === 0
                            text: Info.calendarConfigured ? I18n.t("Nada mais hoje") : I18n.t("Agenda não conectada")
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Repeater {
                            model: Today.upcoming.slice(0, 3)
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 10
                                Rectangle { implicitWidth: 4; implicitHeight: 18; radius: 2; color: Today.isClass(parent.modelData) ? ShellState.accent : "#8e8e93" }
                                Text { text: Today.time(parent.modelData.start); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
                                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: Today.title(parent.modelData); color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                        }
                    }

                    // Próximo jogo do Flamengo e onde assistir (services/Futebol)
                    Card {
                        visible: !!Futebol.game
                        glyph: "󰒸"
                        title: (Futebol.game?.team ?? "") + "  ·  " + (Futebol.game?.competition ?? "")
                        onClicked: if (Futebol.game?.url) Qt.openUrlExternally(Futebol.game.url)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Rectangle { implicitWidth: 4; implicitHeight: 18; radius: 2; color: Futebol.live ? ShellState.red : "#e5383b" }
                            Text {
                                text: Futebol.live ? I18n.t("AO VIVO") + (Futebol.game.clock ? " " + Futebol.game.clock : "") : Futebol.when(Futebol.game)
                                color: Futebol.live ? ShellState.red : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true; elide: Text.ElideRight
                                text: {
                                    const g = Futebol.game
                                    if (!g) return ""
                                    if (Futebol.live && g.score) return g.home ? `${g.team} ${g.score[0]} x ${g.score[1]} ${g.opponent}` : `${g.opponent} ${g.score[1]} x ${g.score[0]} ${g.team}`
                                    return Futebol.match(g)
                                }
                                color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13
                            }
                        }
                        Text {
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "󰐹  " + (Futebol.channelNames(Futebol.game).join(" · ") || I18n.t("Canais ainda não divulgados"))
                            color: Futebol.channelNames(Futebol.game).length ? ShellState.fg : ShellState.textDim
                            font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Text {
                            visible: !!Futebol.game?.venue
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "󰍎  " + (Futebol.game?.venue ?? "")
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }

                    // Celular: bateria, temperatura e uso da tela desde que saiu da tomada
                    Card {
                        visible: phoneFresh
                        glyph: "󰄜"
                        title: (phone?.model ?? I18n.t("Celular")) + "  ·  " + (phone && phone.state === "charging" ? I18n.t("Carregando") : I18n.t("Na bateria"))
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14
                            Text {
                                text: (phone?.capacity ?? 0) + "%"
                                color: (phone?.capacity ?? 100) <= 15 ? ShellState.red : ShellState.fg
                                font.family: ShellState.uiFont; font.pixelSize: 26; font.bold: true
                            }
                            Text {
                                text: "󰔏 " + ((phone?.temp ?? 0) / 10).toLocaleString(I18n.locale, "f", 1) + "°C"
                                color: (phone?.temp ?? 0) >= 420 ? ShellState.orange : "#e6ffffff"
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
                            }
                            Item { Layout.fillWidth: true }
                        }
                        Text {
                            visible: phone?.state !== "charging"
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "󰛩  " + I18n.t("Tela ligada") + " " + hm(phone?.on_s ?? 0) + " · " + pct(phone?.on_p10 ?? 0)
                            color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Text {
                            visible: phone?.state !== "charging"
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "󰤄  " + I18n.t("Tela desligada") + " " + hm(phone?.off_s ?? 0) + " · " + pct(phone?.off_p10 ?? 0)
                            color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Text {
                            text: {
                                const m = Math.max(0, Math.round((Today.now / 1000 - (phone?.recv ?? 0)) / 60))
                                return m < 1 ? I18n.t("atualizado agora") : I18n.t("atualizado há %1 min").arg(m)
                            }
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }

                    // Tarefas de hoje
                    Card {
                        visible: Today.tasksToday.length > 0
                        glyph: "󰄲"
                        title: I18n.t("Tarefas") + "  ·  " + Today.tasksToday.length
                        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "tasks", "toggle"])
                        Repeater {
                            model: Today.tasksToday.slice(0, 3)
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 10
                                Text { text: "󰄱"; color: Today.overdue(parent.modelData) ? ShellState.orange : ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.modelData.text; color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                        }
                    }
                }
            }
        }
    }

    component Card: Rectangle {
        id: card
        default property alias content: inner.data
        property string glyph
        property string title
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + 28
        radius: ShellState.rXl
        color: Qt.rgba(0, 0, 0, 0.42)
        ColumnLayout {
            id: inner
            x: 16; y: 14; width: parent.width - 32
            spacing: 8
            Text { text: card.glyph + "  " + card.title; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.clicked() }
    }
}
