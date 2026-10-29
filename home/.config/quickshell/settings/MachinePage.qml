// Página Máquina: CPU, Iris Xe, memória, SSD, bateria, teste de rede
// e o que sobe com a sessão (hypr/scripts/orbe-machine).
import QtQuick
import QtQuick.Layouts
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var live: null
    property var smart: null
    property var net: null
    property var items: []

    readonly property string script: Paths.lib + "/orbe-machine"
    Job { id: liveJob; script: page.script; app: page.app }
    Job { id: smartJob; script: page.script; app: page.app }
    Job { id: askJob; script: page.script; app: page.app }
    Job { id: netJob; script: page.script; app: page.app }
    Job { id: bootJob; script: page.script; app: page.app }
    Job { id: flipJob; script: page.script; app: page.app }

    Timer {
        interval: 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: liveJob.start(["live"], r => { if (r) page.live = r })
    }
    Component.onCompleted: {
        smartJob.start(["smart"], r => { if (r) page.smart = r })
        bootJob.start(["startup"], r => { if (r) page.items = r.items })
    }

    function fill(s, a, b) {
        const t = I18n.t(s)
        return b === undefined || b === null ? t.arg(a) : t.arg(a).arg(b)
    }
    function tempText(t) { return t === null || t === undefined ? "" : Math.round(t) + "°" }
    function batStatus(b) {
        if (!b) return ""
        if (b.ac && b.status !== "Charging" && b.status !== "Discharging") return I18n.t("na tomada")
        return ({
            "Charging": I18n.t("carregando"),
            "Discharging": I18n.t("descarregando"),
            "Full": I18n.t("cheia"),
            "Not charging": I18n.t("na tomada")
        })[b.status] ?? ""
    }
    function when(t) {
        if (!t) return ""
        return new Date(t * 1000).toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
    }

    component Meter: ColumnLayout {
        id: meter
        property string title
        property string value
        property string sub: ""
        property real frac: 0
        property color bar: ShellState.accent
        Layout.fillWidth: true
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            Text { text: meter.title; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
            Item { Layout.fillWidth: true }
            Text { text: meter.value; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 8
            radius: 4
            color: ShellState.s4
            Rectangle {
                width: Math.max(height, parent.width * Math.max(0, Math.min(1, meter.frac)))
                height: parent.height
                radius: parent.radius
                color: meter.bar
                Behavior on width { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
            }
        }
        Text {
            visible: text !== ""
            text: meter.sub
            color: ShellState.textFaint
            font.family: ShellState.uiFont
            font.pixelSize: 12
        }
    }

    Text {
        Layout.fillWidth: true
        text: I18n.t("CPU, placa de vídeo, memória, disco e o que abre com a sessão.")
        color: ShellState.textDim
        wrapMode: Text.WordWrap
        font.family: ShellState.uiFont
        font.pixelSize: 13
    }

    Card {
        title: I18n.t("Agora")
        visible: page.live !== null
        Meter {
            title: I18n.t("Processador")
            value: page.tempText(page.live?.cpu?.temp)
            frac: (page.live?.cpu?.busy ?? 0) / 100
            bar: (page.live?.cpu?.temp ?? 0) >= 90 ? ShellState.red : ShellState.accent
            sub: (page.live?.cpu?.name ?? "")
                + (page.live?.cpu?.mhz ? "  ·  " + page.live.cpu.mhz + " MHz" : "")
                + (page.live?.cpu?.busy === null || page.live?.cpu?.busy === undefined ? "" : "  ·  " + Math.round(page.live.cpu.busy) + "%")
        }
        Meter {
            title: page.live?.gpu?.name || I18n.t("Placa de vídeo")
            value: page.live?.gpu?.mhz ? page.live.gpu.mhz + " MHz" : ""
            frac: (page.live?.gpu?.busy ?? 0) / 100
            sub: (page.live?.gpu?.busy === null || page.live?.gpu?.busy === undefined ? "" : Math.round(page.live.gpu.busy) + "%")
                + (page.live?.gpu?.max_mhz ? (page.live?.gpu?.busy === null || page.live?.gpu?.busy === undefined ? "" : "  ·  ") + I18n.t("até") + " " + page.live.gpu.max_mhz + " MHz" : "")
        }
        Meter {
            title: I18n.t("Memória")
            value: page.live ? page.fill("%1 de %2", page.live.ram.used_h, page.live.ram.total_h) : ""
            frac: (page.live?.ram?.pct ?? 0) / 100
            bar: (page.live?.ram?.pct ?? 0) > 90 ? ShellState.red : ShellState.accent
            sub: page.live?.ram?.swap_total_h ? I18n.t("troca") + " " + page.fill("%1 de %2", page.live.ram.swap_h, page.live.ram.swap_total_h) : ""
        }
        Meter {
            title: I18n.t("Disco")
            value: page.tempText(page.live?.disk?.temp)
            frac: (page.live?.disk?.pct ?? 0) / 100
            bar: (page.live?.disk?.pct ?? 0) > 90 ? ShellState.red : ShellState.accent
            sub: page.live ? page.fill("%1 de %2", page.live.disk.used_h, page.live.disk.size_h) + "  ·  " + page.fill("%1 livres", page.live.disk.avail_h) : ""
        }
        RowLayout {
            visible: !!page.live?.battery
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: I18n.t("Bateria")
                    color: ShellState.fg
                    font.family: ShellState.uiFont
                    font.pixelSize: 14
                }
                Text {
                    Layout.fillWidth: true
                    text: page.batStatus(page.live?.battery)
                        + (page.live?.battery?.power_w > 0.2 ? "  ·  " + page.live.battery.power_w + " W" : "")
                        + (page.live?.battery?.health ? "  ·  " + page.fill("%1% da capacidade original", page.live.battery.health) : "")
                        + (page.live?.battery?.cycles ? "  ·  " + page.fill("%1 ciclos", page.live.battery.cycles) : "")
                    color: ShellState.textFaint
                    wrapMode: Text.WordWrap
                    font.family: ShellState.uiFont
                    font.pixelSize: 12
                }
            }
            Text {
                text: page.live?.battery ? Math.round(page.live.battery.pct) + "%" : ""
                color: ShellState.fg
                font.family: ShellState.uiFont
                font.pixelSize: 18
                font.bold: true
            }
        }
    }

    Card {
        title: I18n.t("Saúde do SSD")
        visible: page.smart !== null
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: page.smart?.model ?? ""
                color: ShellState.fg
                font.family: ShellState.uiFont
                font.pixelSize: 14
            }
            Text {
                visible: text !== ""
                text: (page.smart?.firmware ? page.smart.firmware + "  ·  " : "") + page.tempText(page.smart?.temp)
                color: ShellState.textDim
                font.family: ShellState.uiFont
                font.pixelSize: 12
            }
        }
        RowLayout {
            visible: !!page.smart?.ok
            Layout.fillWidth: true
            spacing: 18
            ColumnLayout {
                spacing: 2
                Text { text: I18n.t("Horas ligado"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                Text { text: page.smart?.hours === null || page.smart?.hours === undefined ? "—" : page.smart.hours + " h"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 16; font.bold: true }
            }
            ColumnLayout {
                spacing: 2
                Text { text: I18n.t("Desgaste"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                Text { text: page.smart?.wear === null || page.smart?.wear === undefined ? "—" : page.smart.wear + "%"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 16; font.bold: true }
            }
            ColumnLayout {
                spacing: 2
                Text { text: I18n.t("Reserva"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                Text { text: page.smart?.spare === null || page.smart?.spare === undefined ? "—" : page.smart.spare + "%"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 16; font.bold: true }
            }
            Item { Layout.fillWidth: true }
            Text {
                text: page.smart?.passed === false || (page.smart?.warning ?? 0) > 0 || (page.smart?.media_errors ?? 0) > 0 ? I18n.t("Atenção") : I18n.t("Bom")
                color: page.smart?.passed === false || (page.smart?.warning ?? 0) > 0 ? ShellState.orange : ShellState.green
                font.family: ShellState.uiFont
                font.pixelSize: 14
                font.bold: true
            }
        }
        Text {
            visible: page.smart && !page.smart.ok
            Layout.fillWidth: true
            text: I18n.t("A leitura do desgaste pede a senha uma vez. A temperatura já aparece acima.")
            wrapMode: Text.WordWrap
            color: ShellState.textDim
            font.family: ShellState.uiFont
            font.pixelSize: 12
        }
        RowLayout {
            Layout.fillWidth: true
            Text {
                visible: !!(page.smart?.ok && page.smart?.time)
                text: I18n.t("Lido às") + " " + page.when(page.smart?.time)
                color: ShellState.textFaint
                font.family: ShellState.uiFont
                font.pixelSize: 12
            }
            Item { Layout.fillWidth: true }
            PillButton {
                label: page.smart?.ok ? I18n.t("Atualizar") : I18n.t("Ler desgaste e horas")
                icon: "󰑓"
                primary: !(page.smart?.ok)
                busy: askJob.running
                onActivated: askJob.start(["smart-ask"], r => { if (r && !r.cancelled) page.smart = r })
            }
        }
    }

    Card {
        title: I18n.t("Rede")
        Text {
            Layout.fillWidth: true
            text: I18n.t("Mede o ping até o roteador, o tempo do DNS e a velocidade de download.")
            wrapMode: Text.WordWrap
            color: ShellState.textDim
            font.family: ShellState.uiFont
            font.pixelSize: 12
        }
        ColumnLayout {
            visible: page.net !== null
            Layout.fillWidth: true
            spacing: 6
            Text {
                visible: !!(page.net && page.net.error)
                text: I18n.t(page.net?.error ?? "")
                color: ShellState.orange
                font.family: ShellState.uiFont
                font.pixelSize: 13
            }
            Text {
                visible: page.net?.ping_ms !== null && page.net?.ping_ms !== undefined
                text: (page.net?.ping_ms === null || page.net?.ping_ms === undefined) ? "" : (
                    I18n.t("Roteador") + "  " + page.net.ping_ms + " ms"
                    + (page.net.jitter_ms !== null && page.net.jitter_ms !== undefined ? "  ·  " + page.net.jitter_ms + " ms" : "")
                    + (page.net.loss_pct !== null && page.net.loss_pct !== undefined ? "  ·  " + page.net.loss_pct + "% " + I18n.t("perda") : "")
                    + (page.net.iface ? "  ·  " + page.net.iface : ""))
                color: ShellState.fg
                font.family: ShellState.uiFont
                font.pixelSize: 14
            }
            Text {
                visible: page.net?.dns_ok === false || (page.net?.dns_ms !== null && page.net?.dns_ms !== undefined)
                text: !page.net ? "" : (page.net.dns_ok === false ? I18n.t("DNS sem resposta") : I18n.t("DNS") + "  " + (page.net.dns_ms ?? "") + " ms")
                color: page.net?.dns_ok === false ? ShellState.orange : ShellState.fg
                font.family: ShellState.uiFont
                font.pixelSize: 14
            }
            Text {
                visible: page.net?.down_mbps !== null && page.net?.down_mbps !== undefined
                text: (page.net?.down_mbps === null || page.net?.down_mbps === undefined) ? "" : I18n.t("Download") + "  " + page.net.down_mbps + " Mb/s"
                color: ShellState.fg
                font.family: ShellState.uiFont
                font.pixelSize: 14
            }
        }
        RowLayout {
            Item { Layout.fillWidth: true }
            PillButton {
                label: I18n.t("Testar")
                icon: "󰓅"
                primary: true
                busy: netJob.running
                onActivated: netJob.start(["net"], r => { if (r) page.net = r })
            }
        }
    }

    Card {
        title: I18n.t("Sobe com a sessão")
        Text {
            Layout.fillWidth: true
            text: I18n.t("Desligar para agora e na próxima entrada. A barra do Orbe fica sempre ligada.")
            wrapMode: Text.WordWrap
            color: ShellState.textDim
            font.family: ShellState.uiFont
            font.pixelSize: 12
        }
        Repeater {
            model: page.items
            ColumnLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 8
                Text {
                    visible: index === 0 || modelData.group !== page.items[index - 1].group
                    text: I18n.t(modelData.group)
                    color: ShellState.textFaint
                    font.family: ShellState.uiFont
                    font.pixelSize: 12
                    font.bold: true
                }
                SetSwitch {
                    visible: !modelData.essential
                    label: I18n.t(modelData.label)
                    sub: I18n.t(modelData.detail)
                    on: modelData.on
                    onToggled: {
                        if (flipJob.running) return
                        flipJob.start(["startup-set", modelData.id, modelData.on ? "0" : "1"], r => { if (r) page.items = r.items })
                    }
                }
                RowLayout {
                    visible: modelData.essential
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text { text: I18n.t(modelData.label); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                        Text { text: I18n.t(modelData.detail); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    }
                    Text { text: I18n.t("sempre ligada"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
            }
        }
    }
}
