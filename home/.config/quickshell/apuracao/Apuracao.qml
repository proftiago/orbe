// Orbe Apuração: resultado das eleições ao vivo (dados do TSE), com os
// candidatos num espectro esquerda–direita. Presidente (Brasil ou um estado),
// Governador e Senador (por estado). Atualiza a cada 30 s enquanto aberto.
// A posição de cada partido está em espectro.json (aproximada e editável).
//   qs ipc call apuracao toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"   // (textos só em português: eleição brasileira)

Scope {
    id: root

    property bool shown: false
    property string cargo: "1"             // 1 Presidente · 3 Governador · 5 Senador
    property string uf: "br"
    property string stateUf: "rj"          // estado para Governador/Senador
    property var data: null                // { pct, hora, cands: [...] }
    property string error: ""
    property bool loading: false
    property var esp: ({ faixas: [], partidos: {} })

    readonly property var ufs: ["ac", "al", "am", "ap", "ba", "ce", "df", "es", "go", "ma", "mg", "ms", "mt", "pa", "pb", "pe", "pi",
                                "pr", "rj", "rn", "ro", "rr", "rs", "sc", "se", "sp", "to"]
    readonly property string place: cargo === "1" ? uf : stateUf
    readonly property string url: "https://resultados.tse.jus.br/oficial/ele2026/" + (cargo === "1" ? "6257" : "6259")
                                  + "/dados/" + place + "/" + place + "-c000" + cargo + "-e00" + (cargo === "1" ? "6257" : "6259") + "-u.json"

    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown; if (root.shown) root.refresh() }
        function open(cargo: string, uf: string): void { root.cargo = cargo; if (cargo === "1") root.uf = uf; else root.stateUf = uf; root.shown = true; root.refresh() }
        function state(): string { return JSON.stringify({ cargo: root.cargo, place: root.place, pct: root.data?.pct, n: root.data?.cands.length, err: root.error }) }
    }

    FileView {
        path: Qt.resolvedUrl("espectro.json").toString().replace("file://", "")
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.esp = JSON.parse(text()) } catch (e) {} }
    }

    // ---------- Dados ----------
    function refresh() { if (!fetcher.running) { loading = true; fetcher.command = ["curl", "-s", "-f", "-m", "20", url]; fetcher.running = true } }
    onUrlChanged: if (shown) { data = null; refresh() }
    Timer { interval: 30000; repeat: true; running: root.shown; onTriggered: root.refresh() }
    Process {
        id: fetcher
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false
                try { root.data = root.parse(JSON.parse(text)); root.error = "" }
                catch (e) { root.error = text ? "Resposta inesperada do TSE" : "Sem conexão com o TSE (ou resultado ainda não divulgado)" }
            }
        }
        onExited: code => { if (code !== 0) { root.loading = false; root.error = "Sem conexão com o TSE (ou resultado ainda não divulgado)" } }
    }
    function num(s) { return parseFloat(String(s ?? "0").replace(",", ".")) || 0 }
    function parse(j) {
        const cands = []
        for (const a of j.carg?.[0]?.agr ?? []) for (const p of a.par ?? []) for (const c of p.cand ?? []) {
            const info = esp.partidos?.[p.sg] ?? null
            const pos = info ? info.p : 5
            cands.push({
                n: c.n, nome: c.nmu, partido: p.sg, coligacao: a.tp === "c" ? a.nm : "",
                vice: (c.vs ?? []).map(v => v.nmu + " (" + v.sgp + ")").join(", "),
                votos: parseInt(c.vap) || 0, pct: num(c.pvap), status: c.st || "", eleito: c.e === "s",
                pos: pos, estimado: !!info?.estimado, semClasse: !info, faixa: faixaDe(pos)
            })
        }
        cands.sort((x, y) => y.votos - x.votos)
        return { pct: num(j.s?.pst), hora: j.ht ?? "", cands: cands, totalizada: j.tf === "s" }
    }
    function faixaDe(p) {
        const f = esp.faixas ?? []
        for (let i = 0; i < f.length; i++) if (p < f[i].ate) return i
        return Math.max(0, f.length - 1)
    }
    // Cores do espectro (neutras, do tema): esquerda -> direita
    function faixaCor(i) {
        return [ShellState.magenta, Qt.tint(ShellState.magenta, Qt.alpha(ShellState.textDim, 0.55)), ShellState.textDim,
                Qt.tint(ShellState.cyan, Qt.alpha(ShellState.textDim, 0.55)), ShellState.cyan][i] ?? ShellState.textDim
    }
    // Soma dos votos válidos por faixa
    readonly property var blocos: {
        const out = [0, 0, 0, 0, 0]
        for (const c of data?.cands ?? []) out[c.faixa] += c.pct
        return out
    }
    function pt(v, d) { return Number(v).toLocaleString(Qt.locale("pt_BR"), "f", d ?? 1) }
    function votos(v) { return Number(v).toLocaleString(Qt.locale("pt_BR"), "f", 0) }

    FloatingWindow {
        id: win
        visible: root.shown
        title: "Orbe Apuração"
        implicitWidth: 1120
        implicitHeight: 780
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: ufPop.visible ? ufPop.visible = false : root.shown = false }
        Shortcut { sequences: ["F5", "Ctrl+R"]; onActivated: root.refresh() }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 16

            // ---- Topo (as abas descem para a linha de baixo na janela estreita) ----
            Flow {
                Layout.fillWidth: true
                spacing: 10
                ColumnLayout {
                    width: Math.max(implicitWidth, win.width >= 900 ? parent.width - tabsRow.width - 10 : parent.width)
                    spacing: 2
                    Text { text: "Apuração · Eleições 2026"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true }
                    Text { text: "1º turno · dados do TSE, ao vivo"; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
                Row {
                    id: tabsRow
                    spacing: 8
                    Repeater {
                        model: [{ c: "1", t: "Presidente" }, { c: "3", t: "Governador" }, { c: "5", t: "Senador" }]
                        Pill { required property var modelData; label: modelData.t; on: root.cargo === modelData.c; onPicked: root.cargo = modelData.c }
                    }
                    Pill {
                        id: ufBtn
                        label: (root.place === "br" ? "Brasil" : root.place.toUpperCase()) + "  ▾"
                        on: true
                        onPicked: ufPop.visible = !ufPop.visible
                    }
                }
            }

            // ---- Andamento ----
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: root.data ? root.pt(root.data.pct, 2) + "% " + "das seções apuradas" + (root.data.totalizada ? " · " + "totalizado" : "") : (root.loading ? "Buscando…" : "")
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true
                        Layout.fillWidth: true
                    }
                    Text {
                        text: root.error || (root.data ? "atualizado às" + " " + root.data.hora + (root.loading ? " · …" : "") : "")
                        color: root.error ? ShellState.orange : ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; height: 6; radius: 3; color: ShellState.s3
                    Rectangle { width: parent.width * (root.data?.pct ?? 0) / 100; height: parent.height; radius: 3; color: ShellState.accent; Behavior on width { NumberAnimation { duration: 600 } } }
                }
            }

            // ---- Espectro ----
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 230
                radius: 22
                color: ShellState.s1
                Item {
                    id: spec
                    anchors.fill: parent
                    anchors.margins: 24
                    anchors.topMargin: 18
                    readonly property real axisY: 92
                    readonly property real w: width
                    Text { text: "Espectro político (posição do partido)"; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }

                    // Linha do espectro
                    Rectangle {
                        y: spec.axisY - 2
                        width: spec.w; height: 4; radius: 2
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: ShellState.magenta }
                            GradientStop { position: 0.5; color: ShellState.s5 }
                            GradientStop { position: 1.0; color: ShellState.cyan }
                        }
                    }
                    Repeater {
                        model: [{ x: 0, t: "Esquerda" }, { x: 0.5, t: "Centro" }, { x: 1, t: "Direita" }]
                        Text {
                            required property var modelData
                            x: Math.max(0, Math.min(spec.w - width, modelData.x * spec.w - width / 2))
                            y: spec.axisY + 74
                            text: modelData.t
                            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11; font.bold: true
                        }
                    }
                    // Candidatos (bolha do tamanho dos votos; os menores por cima)
                    Repeater {
                        model: (root.data?.cands ?? []).slice().reverse()
                        Item {
                            id: dot
                            required property var modelData
                            readonly property real d: 10 + 64 * Math.sqrt(modelData.pct / 100)
                            x: modelData.pos / 10 * spec.w - d / 2
                            y: spec.axisY - d / 2
                            width: d; height: d
                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: Qt.alpha(root.faixaCor(dot.modelData.faixa), 0.85)
                                border.color: ShellState.s1; border.width: 2
                                Behavior on width { NumberAnimation { duration: 500 } }
                            }
                            HoverHandler { id: dh }
                            Rectangle {
                                visible: dh.hovered
                                z: 5
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.top; anchors.bottomMargin: 6
                                width: tipT.implicitWidth + 16; height: 26; radius: 8
                                color: ShellState.s3
                                Text { id: tipT; anchors.centerIn: parent; text: dot.modelData.nome + " · " + dot.modelData.partido + " · " + root.pt(dot.modelData.pct, 2) + "%"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            }
                        }
                    }
                    // Nomes dos principais (em linhas para não encavalar)
                    Repeater {
                        model: {
                            const top = (root.data?.cands ?? []).filter(c => c.pct >= 1).slice(0, 8).sort((a, b) => a.pos - b.pos)
                            const rowsEnd = []
                            return top.map(c => {
                                const x = c.pos / 10 * spec.w
                                const w = (c.nome.length + 7) * 6.4
                                let r = 0
                                while (rowsEnd[r] !== undefined && rowsEnd[r] > x - w / 2 - 6) r++
                                rowsEnd[r] = x + w / 2
                                return { c: c, x: x, row: r }
                            })
                        }
                        Column {
                            required property var modelData
                            x: Math.max(0, Math.min(spec.w - width, modelData.x - width / 2))
                            y: spec.axisY + 32 + modelData.row * 34 - (modelData.row > 0 ? 0 : 0)
                            spacing: 0
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.c.nome; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11; font.bold: true }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.c.partido + " · " + root.pt(modelData.c.pct, 1) + "%"; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 10 }
                        }
                    }
                }
            }

            // ---- Blocos (votos válidos por faixa) ----
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    Layout.fillWidth: true; height: 30; radius: 15; clip: true
                    color: ShellState.s2
                    Row {
                        anchors.fill: parent
                        Repeater {
                            model: 5
                            Rectangle {
                                required property int index
                                readonly property real v: root.blocos[index]
                                width: parent.width * v / 100; height: parent.height
                                color: root.faixaCor(index)
                                Behavior on width { NumberAnimation { duration: 500 } }
                                Text {
                                    anchors.centerIn: parent
                                    visible: parent.width > 54
                                    text: root.pt(parent.v, 1) + "%"
                                    color: "#000000"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
                                }
                            }
                        }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 16
                    Repeater {
                        model: root.esp.faixas ?? []
                        Row {
                            required property var modelData
                            required property int index
                            spacing: 6
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: root.faixaCor(index) }
                            Text { text: modelData.nome + " " + root.pt(root.blocos[index], 1) + "%"; color: ShellState.fgSoft; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        }
                    }
                    Text {
                        text: "Esquerda + centro-esq." + " " + root.pt(root.blocos[0] + root.blocos[1], 1) + "%  ·  " + "Direita + centro-dir." + " " + root.pt(root.blocos[3] + root.blocos[4], 1) + "%"
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
                    }
                }
            }

            // ---- Lista ----
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: root.data?.cands ?? []
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: 58
                    radius: 14
                    color: index === 0 ? ShellState.s2 : ShellState.s1
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14; anchors.rightMargin: 16
                        spacing: 12
                        Rectangle { width: 6; height: 34; radius: 3; color: root.faixaCor(modelData.faixa) }
                        Text { text: modelData.n; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true; Layout.preferredWidth: 26 }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            RowLayout {
                                spacing: 8
                                Text { text: modelData.nome; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                                Rectangle {
                                    visible: modelData.status !== "" && modelData.status !== "Não eleito"
                                    implicitWidth: stT.implicitWidth + 14; implicitHeight: 20; radius: 10
                                    color: modelData.eleito ? ShellState.green : Qt.alpha(ShellState.accent, 0.25)
                                    Text { id: stT; anchors.centerIn: parent; text: modelData.status; color: modelData.eleito ? "#000000" : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 10; font.bold: true }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: modelData.partido + " · " + (root.esp.faixas?.[modelData.faixa]?.nome ?? "") + (modelData.estimado ? "*" : "") + (modelData.semClasse ? " (" + "sem classificação" + ")" : "")
                                      + (modelData.vice ? "  ·  " + (root.cargo === "5" ? "suplentes:" : "vice:") + " " + modelData.vice : "")
                                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                        // Barra + números
                        Rectangle {
                            visible: win.width >= 900
                            Layout.preferredWidth: 220; height: 6; radius: 3; color: ShellState.s3
                            Rectangle { width: parent.width * modelData.pct / 100; height: 6; radius: 3; color: root.faixaCor(modelData.faixa) }
                        }
                        ColumnLayout {
                            spacing: 0
                            Layout.preferredWidth: 110
                            Text { Layout.alignment: Qt.AlignRight; text: root.pt(modelData.pct, 2) + "%"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 17; font.bold: true }
                            Text { Layout.alignment: Qt.AlignRight; text: root.votos(modelData.votos) + " " + "votos"; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "Fonte: TSE (resultados.tse.jus.br). Posição pelo partido do candidato: classificação aproximada baseada em pesquisa com cientistas políticos (Bolognesi, Ribeiro e Codato, 2023); * = partido novo, posição estimada. É uma referência, não um rótulo dos candidatos."
                color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 10
            }
        }

        // ---- Escolha do lugar ----
        Rectangle {
            id: ufPop
            visible: false
            z: 20
            x: Math.max(12, Math.min(win.width - width - 12, ufBtn.mapToItem(win.contentItem, 0, 0).x + ufBtn.width - width))
            y: ufBtn.mapToItem(win.contentItem, 0, 0).y + ufBtn.height + 8
            width: 330
            height: ufGrid.implicitHeight + 24
            radius: 18
            color: ShellState.s2; border.color: ShellState.s4
            Flow {
                id: ufGrid
                x: 12; y: 12; width: parent.width - 24
                spacing: 6
                Repeater {
                    model: (root.cargo === "1" ? ["br"] : []).concat(root.ufs)
                    Pill {
                        required property string modelData
                        small: true
                        label: modelData === "br" ? "Brasil" : modelData.toUpperCase()
                        on: root.place === modelData
                        onPicked: { if (root.cargo === "1") root.uf = modelData; else root.stateUf = modelData; ufPop.visible = false }
                    }
                }
            }
        }
    }

    component Pill: Rectangle {
        id: pl
        property string label
        property bool on: false
        property bool small: false
        signal picked()
        implicitWidth: plT.implicitWidth + (small ? 18 : 26)
        implicitHeight: small ? 30 : 34
        radius: height / 2
        color: on ? Qt.alpha(ShellState.accent, 0.22) : plA.containsMouse ? ShellState.s3 : ShellState.s2
        Text { id: plT; anchors.centerIn: parent; text: pl.label; color: pl.on ? ShellState.accent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: pl.small ? 12 : 13; font.bold: pl.on }
        MouseArea { id: plA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.picked() }
    }
}
