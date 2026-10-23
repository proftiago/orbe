// Página Tela de bloqueio: prévia ao vivo (o mesmo relógio e widgets da tela de
// bloqueio, sobre o wallpaper) e as escolhas de LockLook: fonte, tamanho,
// espessura, posição e estilo do relógio, data, widgets e se a tela de login
// copia tudo (lá, a agenda aparece só como "3 aulas hoje", sem nomes).
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../services"
import "../lock"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property var p: LockLook.prefs

    // ---------- Prévia ----------
    Card {
        Rectangle {
            id: preview
            // Prévia pequena e centralizada
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.maximumWidth: 360
            implicitHeight: width * 9 / 16
            radius: ShellState.rLg
            color: ShellState.bg
            clip: true
            // A cena é desenhada em 1600×900 e reduzida para caber
            readonly property real k: width / 1600
            Image {
                id: wall
                anchors.fill: parent
                source: "file://" + ShellState.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 960
                asynchronous: true
                cache: false
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: wall
                blurEnabled: true; blur: 0.8; blurMax: 32
                brightness: -0.18; saturation: 0.15
            }
            Item {
                width: 1600; height: 900
                scale: preview.k
                transformOrigin: Item.TopLeft
                LockClock {
                    id: pClock
                    now: clock.date
                    screenHeight: 900
                    maxHeight: pField.y - 900 * 0.05 - pWidgets.height - 44
                    x: LockLook.left ? 1600 * 0.08 : (1600 - width) / 2
                    y: Math.max(900 * 0.05, Math.min(900 * LockLook.clockY(-1), pField.y - height - pWidgets.height - 34))
                }
                LockWidgets {
                    id: pWidgets
                    now: clock.date
                    x: LockLook.left ? pClock.x : (1600 - width) / 2
                    anchors.top: pClock.bottom
                    anchors.topMargin: 10
                }
                Rectangle {
                    id: pField
                    x: (1600 - width) / 2; y: 900 * 0.62
                    width: 300; height: 52; radius: 26
                    color: "#e6000000"
                    Text { anchors.centerIn: parent; text: I18n.t("Senha"); color: "#80ffffff"; font.family: ShellState.uiFont; font.pixelSize: 15 }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: I18n.t("Com a posição automática, o relógio acompanha o efeito profundidade de cada wallpaper (não aparece nesta prévia).")
                color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
            }
            PillButton { label: I18n.t("Ver na tela"); icon: "󰍹"; onActivated: Quickshell.execDetached(["qs", "ipc", "call", "lock", "preview"]) }
        }
    }

    // ---------- Relógio ----------
    Card {
        title: I18n.t("Relógio")
        Text { text: I18n.t("Fonte"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
        Flow {
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            spacing: 8
            Repeater {
                model: [""].concat(LockLook.clockFonts)
                Rectangle {
                    required property string modelData
                    readonly property bool sel: page.p.font === modelData
                    width: 92; height: 52; radius: ShellState.rMd
                    color: sel ? Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.22) : fA.containsMouse ? ShellState.s3 : ShellState.s2
                    border.width: sel ? 2 : 0
                    border.color: ShellState.accent
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 6
                        text: ShellState.clock24 ? clock.date.toLocaleString(I18n.locale, "HH:mm")
                            : ((clock.date.getHours() % 12) || 12) + clock.date.toLocaleString(I18n.locale, ":mm")
                        font.family: parent.modelData || ShellState.uiFont
                        font.pixelSize: 19
                        font.weight: LockLook.weight
                        color: ShellState.fg
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                        width: parent.width - 12
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: parent.modelData || I18n.t("Da interface")
                        color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 10
                    }
                    MouseArea { id: fA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: LockLook.set("font", parent.modelData) }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
        // Tamanho
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            Text { text: I18n.t("Tamanho"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
            Item {
                id: track
                Layout.fillWidth: true
                implicitHeight: 28
                readonly property real lo: 0.6
                readonly property real hi: 1.6
                readonly property real frac: (page.p.size - lo) / (hi - lo)
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: ShellState.s4 }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * track.frac; height: 6; radius: 3; color: ShellState.accent }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: track.frac * (parent.width - width)
                    width: 22; height: 22; radius: 11
                    color: ShellState.fg
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function pick(mx) {
                        const f = Math.max(0, Math.min(1, mx / width))
                        LockLook.set("size", Math.round((track.lo + f * (track.hi - track.lo)) * 20) / 20)
                    }
                    onPressed: m => pick(m.x)
                    onPositionChanged: m => { if (pressed) pick(m.x) }
                }
            }
            Text { text: Math.round(page.p.size * 100) + "%"; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13; Layout.preferredWidth: 44 }
        }

        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
        Choice {
            label: I18n.t("Visual")
            key: "layout"
            options: [["orb", I18n.t("Orbe")], ["classic", I18n.t("Clássico")]]
        }
        Choice {
            label: I18n.t("Espessura")
            key: "weight"
            options: [["light", I18n.t("Fina")], ["regular", I18n.t("Normal")], ["bold", I18n.t("Grossa")]]
        }
        Choice {
            label: I18n.t("Posição")
            key: "position"
            options: [["auto", I18n.t("Automática")], ["top", I18n.t("Topo")], ["middle", I18n.t("Meio")], ["left", I18n.t("Esquerda")]]
        }
        Choice {
            label: I18n.t("Estilo")
            key: "stacked"
            options: [[false, I18n.t("Em linha")], [true, I18n.t("Empilhado")]]
        }
        SwitchRow { label: I18n.t("Mostrar a data"); key: "date" }
    }

    // ---------- Widgets ----------
    Card {
        title: I18n.t("Widgets")
        SwitchRow { label: I18n.t("Clima"); key: "weather" }
        SwitchRow { label: I18n.t("Próximo compromisso"); sub: I18n.t("Na tela de login aparece só a contagem do dia, sem nomes"); key: "event" }
        SwitchRow { label: I18n.t("Bateria"); key: "battery" }
        SwitchRow { label: I18n.t("Música tocando"); sub: I18n.t("Só na tela de bloqueio"); key: "music" }
    }

    // ---------- Tela de login ----------
    Card {
        title: I18n.t("Tela de login")
        SwitchRow { label: I18n.t("Usar o mesmo visual na tela de login"); sub: I18n.t("Fonte, tamanho, posição e widgets"); key: "login" }
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            PillButton { label: I18n.t("Voltar ao padrão"); icon: "󰑓"; onActivated: LockLook.reset() }
        }
    }

    component Choice: RowLayout {
        id: ch
        property string label
        property string key
        property var options: []
        Layout.fillWidth: true
        spacing: 14
        Text { Layout.preferredWidth: 90; text: ch.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
        Flow {
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            spacing: 6
            Repeater {
                model: ch.options
                Rectangle {
                    required property var modelData
                    readonly property bool sel: page.p[ch.key] === modelData[0]
                    width: cT.implicitWidth + 28; height: 34; radius: 17
                    color: sel ? ShellState.accent : cA.containsMouse ? ShellState.s3 : ShellState.s2
                    Text { id: cT; anchors.centerIn: parent; text: parent.modelData[1]; color: parent.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: parent.sel }
                    MouseArea { id: cA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: LockLook.set(ch.key, parent.modelData[0]) }
                }
            }
        }
    }
    component SwitchRow: RowLayout {
        id: sr
        property string label
        property string sub: ""
        property string key
        readonly property bool on: page.p[key] === true
        Layout.fillWidth: true
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 1000
            spacing: 0
            Text { text: sr.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
            Text { visible: sr.sub !== ""; Layout.fillWidth: true; wrapMode: Text.WordWrap; text: sr.sub; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
        }
        Rectangle {
            implicitWidth: 48; implicitHeight: 28; radius: 14
            color: sr.on ? ShellState.accent : ShellState.s4
            Behavior on color { ColorAnimation { duration: 150 } }
            Rectangle {
                width: 22; height: 22; radius: 11
                anchors.verticalCenter: parent.verticalCenter
                x: sr.on ? parent.width - width - 3 : 3
                color: sr.on ? ShellState.onAccent : ShellState.textDim
                Behavior on x { NumberAnimation { duration: 160 } }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: LockLook.set(sr.key, !sr.on) }
        }
    }
}
