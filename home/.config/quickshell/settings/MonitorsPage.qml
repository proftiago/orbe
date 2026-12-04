// Página Monitores: mapa das telas (arraste para posicionar; gruda nas bordas
// das outras), resolução/taxa e escala. "Aplicar" muda na hora e pergunta se
// é para manter; sem resposta em 15 s, volta como estava (tela preta não
// deixa ninguém preso). "Automático" volta ao layout do monitors.lua.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"
import "../kit"

ColumnLayout {
    id: page
    property var app
    spacing: 16

    property var mons: []
    property string selected: ""
    property var pending: ({})          // nome → { mode, scale, x, y }
    property var before: []             // telas antes de aplicar (para reverter)
    property bool hadSaved: false
    property int countdown: 0

    function reload() { lister.running = true }
    Component.onCompleted: reload()

    Process {
        id: lister
        command: ["python3", page.app.script, "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.mons = JSON.parse(text) } catch (e) { page.mons = [] }
                if (!page.mons.some(m => m.name === page.selected) && page.mons.length)
                    page.selected = (page.mons.find(m => m.focused) ?? page.mons[0]).name
                page.pending = {}
            }
        }
    }

    // Estado efetivo de uma tela (pendente por cima do atual)
    function eff(m) {
        const p = pending[m.name] ?? {}
        const mode = p.mode ?? m.current
        const mm = mode.match(/(\d+)x(\d+)/)
        const scale = p.scale ?? m.scale
        return {
            name: m.name, mode: mode, scale: scale,
            x: p.x ?? m.x, y: p.y ?? m.y,
            w: Math.round(parseInt(mm[1]) / scale), h: Math.round(parseInt(mm[2]) / scale)
        }
    }
    function setPending(name, patch) {
        const p = Object.assign({}, pending)
        p[name] = Object.assign({}, p[name] ?? {}, patch)
        pending = p
    }
    readonly property bool dirty: Object.keys(pending).length > 0
    readonly property var effs: mons.map(m => eff(m))
    readonly property var sel: mons.find(m => m.name === selected) ?? null

    // Aplica (uma chamada por tela mudada) e pede confirmação
    function apply() {
        before = mons.map(m => ({ name: m.name, mode: m.current, scale: m.scale, position: m.x + "x" + m.y, saved: m.saved }))
        hadSaved = mons.some(m => m.saved)
        const cmds = []
        for (const e of effs) {
            if (!pending[e.name]) continue
            cmds.push(["python3", app.script, "monitor-set", e.name,
                       JSON.stringify({ mode: e.mode, scale: e.scale, position: e.x + "x" + e.y })])
        }
        runChain(cmds, () => { countdown = 15; reload() })
    }
    function keep() { countdown = 0 }
    function revert() {
        countdown = 0
        if (!hadSaved) { runChain([["python3", app.script, "monitor-auto"]], reload); return }
        runChain(before.map(b => ["python3", app.script, "monitor-set", b.name,
                                  JSON.stringify(b.saved ?? { mode: b.mode, scale: b.scale, position: b.position })]), reload)
    }
    Timer {
        interval: 1000; repeat: true; running: page.countdown > 0
        onTriggered: { page.countdown--; if (page.countdown === 0) page.revert() }
    }

    // Roda comandos em sequência
    property var chain: []
    property var chainDone: null
    function runChain(cmds, done) { chain = cmds; chainDone = done; next() }
    function next() {
        if (!chain.length) { if (chainDone) chainDone(); return }
        runner.command = chain[0]; chain = chain.slice(1); runner.running = true
    }
    Process {
        id: runner
        stderr: StdioCollector { onStreamFinished: if (text.trim()) page.app.showToast(text.trim()) }
        onExited: page.next()
    }

    // ---------- Mapa ----------
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 170
        radius: ShellState.rMd
        color: ShellState.s1
        border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)

        Item {
            id: map
            anchors.fill: parent
            anchors.margins: 24
            // Encaixa todas as telas na área
            readonly property real minX: Math.min(...page.effs.map(e => e.x))
            readonly property real minY: Math.min(...page.effs.map(e => e.y))
            readonly property real spanW: Math.max(...page.effs.map(e => e.x + e.w)) - minX
            readonly property real spanH: Math.max(...page.effs.map(e => e.y + e.h)) - minY
            readonly property real k: page.effs.length ? Math.min(width / spanW, height / spanH) : 1
            readonly property real offX: (width - spanW * k) / 2
            readonly property real offY: (height - spanH * k) / 2

            Repeater {
                model: page.effs
                Rectangle {
                    id: mon
                    required property var modelData
                    readonly property bool isSel: modelData.name === page.selected
                    // O arraste quebra estas ligações; ao soltar elas são refeitas
                    function home() {
                        x = Qt.binding(() => map.offX + (modelData.x - map.minX) * map.k)
                        y = Qt.binding(() => map.offY + (modelData.y - map.minY) * map.k)
                    }
                    Component.onCompleted: home()
                    width: modelData.w * map.k - 4
                    height: modelData.h * map.k - 4
                    radius: ShellState.rMd
                    color: isSel ? ShellState.accent : ShellState.s4
                    Behavior on color { ColorAnimation { duration: Kit.durBase } }
                    Column {
                        anchors.centerIn: parent
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: mon.modelData.name
                            color: mon.isSel ? ShellState.onAccent : ShellState.fg
                            font.family: page.app.font; font.pixelSize: 13; font.bold: true
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: mon.modelData.mode.replace(/@.*/, "").replace("x", "×") + (mon.modelData.scale !== 1 ? "  ·  " + mon.modelData.scale + "×" : "")
                            color: mon.isSel ? ShellState.onAccent : ShellState.textDim
                            font.family: page.app.font; font.pixelSize: 12
                        }
                    }
                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        drag.target: page.mons.length > 1 ? mon : null
                        onPressed: page.selected = mon.modelData.name
                        onReleased: {
                            if (page.mons.length < 2) return
                            // Volta para coordenadas lógicas e gruda nas bordas das outras telas
                            const me = mon.modelData
                            let lx = Math.round((mon.x - map.offX) / map.k + map.minX)
                            let ly = Math.round((mon.y - map.offY) / map.k + map.minY)
                            const snap = 80
                            let bx = null, by = null
                            for (const o of page.effs) {
                                if (o.name === me.name) continue
                                for (const cx of [o.x - me.w, o.x + o.w, o.x, o.x + o.w - me.w, o.x + (o.w - me.w) / 2])
                                    if (Math.abs(cx - lx) < snap && (bx === null || Math.abs(cx - lx) < Math.abs(bx - lx))) bx = cx
                                for (const cy of [o.y - me.h, o.y + o.h, o.y, o.y + o.h - me.h, o.y + (o.h - me.h) / 2])
                                    if (Math.abs(cy - ly) < snap && (by === null || Math.abs(cy - ly) < Math.abs(by - ly))) by = cy
                            }
                            lx = Math.round(bx ?? lx); ly = Math.round(by ?? ly)
                            // Deixa o canto de cima/esquerda do conjunto em 0,0
                            const all = page.effs.map(o => o.name === me.name ? { name: o.name, x: lx, y: ly } : o)
                            const dx = Math.min(...all.map(o => o.x)), dy = Math.min(...all.map(o => o.y))
                            for (const o of all) {
                                const cur = page.effs.find(e => e.name === o.name)
                                if (o.x - dx !== cur.x || o.y - dy !== cur.y) page.setPending(o.name, { x: o.x - dx, y: o.y - dy })
                            }
                            mon.home()
                        }
                    }
                }
            }
        }
        Text {
            anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottomMargin: 8
            visible: page.mons.length > 1
            text: I18n.t("Arraste as telas para posicionar")
            color: ShellState.textFaint
            font.family: page.app.font; font.pixelSize: 12
        }
    }

    // ---------- Confirmação depois de aplicar ----------
    Rectangle {
        Layout.fillWidth: true
        visible: page.countdown > 0
        implicitHeight: 64; radius: ShellState.rLg
        color: ShellState.s2
        border.width: 1; border.color: ShellState.accent
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 12
            Text {
                Layout.fillWidth: true
                text: I18n.t("Manter estas configurações? Voltando em ") + page.countdown + " s"
                color: ShellState.fg
                font.family: page.app.font; font.pixelSize: 14
            }
            PageButton { label: I18n.t("Reverter"); onActivated: page.revert() }
            PageButton { label: I18n.t("Manter"); primary: true; onActivated: page.keep() }
        }
    }

    // ---------- Tela selecionada ----------
    Text {
        visible: page.sel !== null
        text: page.sel ? page.sel.name + (page.sel.description ? "  ·  " + page.sel.description : "") : ""
        color: ShellState.accent
        font.family: page.app.font; font.pixelSize: 13; font.bold: true
        Layout.leftMargin: 8
        Layout.fillWidth: true
        elide: Text.ElideRight
    }
    Rectangle {
        Layout.fillWidth: true
        visible: page.sel !== null
        implicitHeight: selCol.implicitHeight + 28
        radius: ShellState.rMd
        color: ShellState.s1
        border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
        ColumnLayout {
            id: selCol
            x: 20; y: 14
            width: parent.width - 40
            spacing: 12

            Text { text: I18n.t("Resolução e taxa de atualização"); color: ShellState.fg; font.family: page.app.font; font.pixelSize: 14 }
            Flow {
                id: modeFlow
                Layout.fillWidth: true
                spacing: 6
                // Só as 4 melhores (e a atual); "Mais" mostra todas
                property bool all: false
                function isOn(m) {
                    return page.sel && page.eff(page.sel).mode.split("@")[0] === m.value.split("@")[0]
                           && Math.abs(parseFloat(page.eff(page.sel).mode.split("@")[1]) - m.r) < 0.5
                }
                readonly property var shown: !page.sel ? [] : all ? page.sel.modes : page.sel.modes.filter((m, i) => i < 4 || isOn(m))
                Repeater {
                    model: modeFlow.shown
                    Rectangle {
                        required property var modelData
                        readonly property bool on: modeFlow.isOn(modelData)
                        width: mText.implicitWidth + 24; height: 32; radius: 16
                        color: on ? ShellState.accent : mArea.containsMouse ? ShellState.s3 : ShellState.s2
                        Text {
                            id: mText
                            anchors.centerIn: parent
                            text: parent.modelData.label
                            color: parent.on ? ShellState.onAccent : ShellState.fg
                            font.family: page.app.font; font.pixelSize: 12
                        }
                        MouseArea {
                            id: mArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.setPending(page.selected, { mode: parent.modelData.value })
                        }
                    }
                }
                Rectangle {
                    visible: page.sel && page.sel.modes.length > modeFlow.shown.length || modeFlow.all
                    width: moreT.implicitWidth + 24; height: 32; radius: 16
                    color: moreA.containsMouse ? ShellState.s3 : "transparent"
                    border.width: 1; border.color: ShellState.s4
                    Text { id: moreT; anchors.centerIn: parent; text: modeFlow.all ? I18n.t("Menos") : I18n.t("Mais") + " (" + ((page.sel?.modes.length ?? 0) - modeFlow.shown.length) + ")"; color: ShellState.textDim; font.family: page.app.font; font.pixelSize: 12 }
                    MouseArea { id: moreA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: modeFlow.all = !modeFlow.all }
                }
            }

            Text { text: I18n.t("Escala"); color: ShellState.fg; font.family: page.app.font; font.pixelSize: 14; Layout.topMargin: 4 }
            Row {
                spacing: 6
                Repeater {
                    model: [1, 1.25, 1.5, 1.75, 2]
                    Rectangle {
                        required property real modelData
                        readonly property bool on: page.sel && Math.abs(page.eff(page.sel).scale - modelData) < 0.01
                        width: 64; height: 32; radius: 16
                        color: on ? ShellState.accent : sArea.containsMouse ? ShellState.s3 : ShellState.s2
                        Text {
                            anchors.centerIn: parent
                            text: Math.round(parent.modelData * 100) + "%"
                            color: parent.on ? ShellState.onAccent : ShellState.fg
                            font.family: page.app.font; font.pixelSize: 12
                        }
                        MouseArea {
                            id: sArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.setPending(page.selected, { scale: parent.modelData })
                        }
                    }
                }
            }
            Text {
                visible: page.sel !== null
                text: page.sel ? I18n.t("Posição: ") + page.eff(page.sel).x + ", " + page.eff(page.sel).y
                                 + (page.sel.saved ? I18n.t("  ·  ajustada no app") : I18n.t("  ·  automática")) : ""
                color: ShellState.textFaint
                font.family: page.app.font; font.pixelSize: 12
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        PageButton {
            label: I18n.t("Automático")
            onActivated: page.runChain([["python3", page.app.script, "monitor-auto"]], page.reload)
        }
        Item { Layout.fillWidth: true }
        PageButton { label: I18n.t("Descartar"); visible: page.dirty; onActivated: page.pending = {} }
        PageButton { label: I18n.t("Aplicar"); primary: true; enabled: page.dirty && page.countdown === 0; onActivated: page.apply() }
    }

    component PageButton: Rectangle {
        id: pb
        property string label
        property bool primary: false
        signal activated()
        implicitWidth: pbText.implicitWidth + 32; implicitHeight: 40; radius: 20
        opacity: enabled ? 1 : 0.4
        color: primary ? (pbArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent)
                       : (pbArea.containsMouse ? ShellState.s4 : ShellState.s2)
        Text {
            id: pbText
            anchors.centerIn: parent
            text: pb.label
            color: pb.primary ? ShellState.onAccent : ShellState.fg
            font.family: page.app.font; font.pixelSize: 13; font.bold: true
        }
        MouseArea { id: pbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pb.activated() }
    }
}
