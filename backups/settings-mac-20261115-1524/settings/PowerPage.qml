// Página Energia e bateria: estado e saúde da bateria, perfil de desempenho,
// limite de carga, economia automática na bateria e quando a tela escurece,
// bloqueia, apaga e o computador suspende (hypridle).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ profiles: [], profile: "", idle: {} })
    readonly property string sys: Paths.lib + "/orbe-sistema"
    function reload() { infoJob.start(["power"], r => { if (r) page.info = r }) }
    Component.onCompleted: reload()
    Job { id: infoJob; app: page.app; script: page.sys }
    Job { id: actJob; app: page.app; script: page.sys }
    function act(args) { actJob.start(args, r => { if (r) page.info = r }) }

    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: bat?.isLaptopBattery ?? false

    // ---- Bateria ----
    Card {
        visible: page.hasBattery
        title: I18n.t("Bateria")
        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            Text {
                text: Math.round((page.bat?.percentage ?? 0) * 100) + "%"
                color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 34; font.bold: true
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: !UPower.onBattery ? ((page.bat?.state === UPowerDeviceState.FullyCharged) ? I18n.t("Carregada, na tomada") : I18n.t("Carregando"))
                          : I18n.t("Na bateria")
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                }
                Text {
                    readonly property real secs: UPower.onBattery ? (page.bat?.timeToEmpty ?? 0) : (page.bat?.timeToFull ?? 0)
                    visible: secs > 0
                    text: (UPower.onBattery ? I18n.t("Dura mais ") : I18n.t("Cheia em ")) + Math.floor(secs / 3600) + " h " + Math.floor(secs % 3600 / 60) + " min"
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 10; radius: 5
            color: ShellState.s3
            Rectangle {
                width: parent.width * (page.bat?.percentage ?? 0); height: parent.height; radius: ShellState.rXs
                color: !UPower.onBattery ? ShellState.blue : (page.bat?.percentage ?? 0) <= 0.2 ? ShellState.red : ShellState.green
            }
        }
        SetRow {
            label: I18n.t("Saúde")
            sub: Laptop.health > 0 ? Laptop.health + "% " + I18n.t("da capacidade original") + (Laptop.cycles ? "  ·  " + Laptop.cycles + " " + I18n.t("ciclos") : "") : I18n.t("Sem informação")
        }
    }

    // ---- Desempenho ----
    Card {
        title: I18n.t("Desempenho")
        SetRow {
            label: I18n.t("Perfil de energia")
            sub: page.info.profile === "performance" ? I18n.t("Mais rápido, gasta mais bateria e esquenta mais")
               : page.info.profile === "power-saver" ? I18n.t("Bateria dura mais, um pouco mais lento")
               : I18n.t("Equilíbrio entre velocidade e bateria")
        }
        SetChoice {
            Layout.fillWidth: true
            model: page.info.profiles.map(p => [p, p === "performance" ? I18n.t("Desempenho") : p === "power-saver" ? I18n.t("Economia") : I18n.t("Equilibrado")])
            value: page.info.profile
            onPicked: v => page.act(["power-profile", v])
        }
        SetSep { visible: page.hasBattery }
        SetSwitch {
            visible: page.hasBattery
            label: I18n.t("Economizar sozinho na bateria")
            sub: I18n.t("Na bateria: tira o desfoque e pausa o papel de parede animado")
            on: Laptop.autoPower
            onToggled: Laptop.setAutoPower(!Laptop.autoPower)
        }
        SetSep { visible: page.hasBattery && Laptop.supported }
        SetRow {
            visible: page.hasBattery && Laptop.supported
            label: I18n.t("Carga da bateria")
            sub: I18n.t("Limitar a carga deixa a bateria durar mais anos (bom para quem usa sempre na tomada)")
        }
        SetChoice {
            visible: page.hasBattery && Laptop.supported && Laptop.writable
            Layout.fillWidth: true
            model: Laptop.modes.map(m => [m, Laptop.label(m)])
            value: Laptop.mode
            onPicked: v => Laptop.setMode(v)
        }
    }

    // ---- Inatividade ----
    Card {
        title: I18n.t("Quando você não está usando")
        Repeater {
            model: [
                { key: "dim", label: I18n.t("Escurecer a tela"), opts: [[60, "1 min"], [150, "2,5 min"], [300, "5 min"], [600, "10 min"], [0, I18n.t("Nunca")]] },
                { key: "lock", label: I18n.t("Bloquear"), opts: [[120, "2 min"], [300, "5 min"], [600, "10 min"], [1800, "30 min"], [0, I18n.t("Nunca")]] },
                { key: "off", label: I18n.t("Desligar a tela"), opts: [[180, "3 min"], [330, "5,5 min"], [600, "10 min"], [1800, "30 min"], [0, I18n.t("Nunca")]] },
                { key: "suspend", label: I18n.t("Suspender"), opts: [[900, "15 min"], [1800, "30 min"], [3600, "1 h"], [0, I18n.t("Nunca")]] }
            ]
            ColumnLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 8
                SetSep { visible: index > 0 }
                Text { text: modelData.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                SetChoice {
                    Layout.fillWidth: true
                    model: modelData.opts
                    value: page.info.idle[modelData.key] ?? -1
                    onPicked: v => page.act(["idle-set", modelData.key, String(v)])
                }
            }
        }
        SetSep {}
        SetSwitch {
            label: I18n.t("Cafeína")
            sub: I18n.t("Enquanto ligada, nada disso acontece (bom para filmes e apresentações)")
            on: ShellState.caffeine
            onToggled: ShellState.caffeine = !ShellState.caffeine
        }
    }
}
