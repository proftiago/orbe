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
    property string turno: "2"             // 1º turno (4/10) · 2º turno (25/10)
    property string cargo: "1"             // 1 Presidente · 3 Governador · 5 Senador (só no 1º)
    property string uf: "br"
    property string stateUf: "rj"          // estado para Governador/Senador
    property var data: null                // { pct, hora, cands: [...] }
    property string error: ""
    property bool loading: false
    property var esp: ({ faixas: [], partidos: {} })

    readonly property var ufs: ["ac", "al", "am", "ap", "ba", "ce", "df", "es", "go", "ma", "mg", "ms", "mt", "pa", "pb", "pe", "pi",
                                "pr", "rj", "rn", "ro", "rr", "rs", "sc", "se", "sp", "to"]
    // Estados com 2º turno para governador em 2026
    readonly property var gov2: ["ac", "am", "df", "es", "rn", "to"]
    readonly property var stateList: turno === "2" ? gov2 : ufs
    readonly property string place: cargo === "1" ? uf : stateUf
    // Códigos do TSE: 1º turno 6257 (presidente) e 6259 (governador/senador); 2º turno 6258 e 6260
    function eleCode(c) { return turno === "1" ? (c === "1" ? "6257" : "6259") : (c === "1" ? "6258" : "6260") }
    onTurnoChanged: {
        if (turno === "2" && cargo === "5") cargo = "1"
        if (turno === "2" && !gov2.includes(stateUf)) stateUf = gov2[0]
    }
    // Regiões (só Presidente): somam os estados; "regioes" compara as cinco
    readonly property var regioes: [
        { id: "r-n",  nome: "Norte",        ufs: ["ac", "am", "ap", "pa", "ro", "rr", "to"] },
        { id: "r-ne", nome: "Nordeste",     ufs: ["al", "ba", "ce", "ma", "pb", "pe", "pi", "rn", "se"] },
        { id: "r-co", nome: "Centro-Oeste", ufs: ["df", "go", "ms", "mt"] },
        { id: "r-se", nome: "Sudeste",      ufs: ["es", "mg", "rj", "sp"] },
        { id: "r-s",  nome: "Sul",          ufs: ["pr", "rs", "sc"] }
    ]
    readonly property var regiao: regioes.find(r => r.id === place) ?? null
    readonly property bool compare: cargo === "1" && place === "regioes"
    readonly property bool multi: cargo === "1" && (regiao !== null || compare)
    property var regionData: []            // comparação: [{ nome, data }]
    function placeName(p) {
        if (p === "br") return "Brasil"
        if (p === "regioes") return "Regiões"
        return regioes.find(r => r.id === p)?.nome ?? p.toUpperCase()
    }
    readonly property string url: "https://resultados.tse.jus.br/oficial/ele2026/" + eleCode(cargo)
                                  + "/dados/" + place + "/" + place + "-c000" + cargo + "-e00" + eleCode(cargo) + "-u.json"

    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown; if (root.shown) root.refresh() }
        function setTurno(t: string): void { root.turno = t; root.shown = true; root.refresh() }
        function open(cargo: string, uf: string): void { root.cargo = cargo; if (cargo === "1") root.uf = uf; else root.stateUf = uf; root.shown = true; root.refresh() }
        function state(): string { return JSON.stringify({ turno: root.turno, cargo: root.cargo, place: root.place, pct: root.data?.pct, n: root.data?.cands.length, err: root.error }) }
    }

    FileView {
        path: Qt.resolvedUrl("espectro.json").toString().replace("file://", "")
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.esp = JSON.parse(text()) } catch (e) {} }
    }

    // ---------- Dados ----------
    property bool pending: false           // pediu outro lugar enquanto buscava: busca de novo ao terminar
    function refresh() {
        if (fetcher.running) { pending = true; return }
        loading = true
        fetcher.forPlace = turno + ":" + cargo + ":" + place
        if (multi) {
            // Vários estados de uma vez (8 em paralelo), uma linha "uf<TAB>json" cada
            const list = compare ? ufs : regiao.ufs
            fetcher.multiMode = true
            fetcher.command = ["sh", "-c", 'd=$(mktemp -d); printf "%s\\n" "$@" | xargs -P 8 -I{} sh -c \'curl -s -f -m 20 "https://resultados.tse.jus.br/oficial/ele2026/$3/dados/$1/$1-c0001-e00$3-u.json" | jq -c . > "$2/$1.json"\' sh {} "$d" "$E"; for u in "$@"; do printf "%s\\t" "$u"; cat "$d/$u.json" 2>/dev/null; echo; done; rm -rf "$d"', "sh"].concat(list)
            fetcher.environment = { E: eleCode("1") }
        } else {
            fetcher.multiMode = false
            fetcher.command = ["curl", "-s", "-f", "-m", "20", url]
        }
        fetcher.running = true
    }
    onUrlChanged: if (shown) { data = null; refresh() }
    onPlaceChanged: if (shown && multi) { data = null; regionData = []; refresh() }
    Timer { interval: 30000; repeat: true; running: root.shown; onTriggered: root.refresh() }
    Process {
        id: fetcher
        property bool multiMode: false
        property string forPlace: ""
        onRunningChanged: if (!running && root.pending) { root.pending = false; Qt.callLater(root.refresh) }
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false
                // Resposta de um lugar que já não é o escolhido: ignora (a busca nova vem em seguida)
                if (fetcher.forPlace !== root.turno + ":" + root.cargo + ":" + root.place) { root.pending = true; return }
                if (fetcher.multiMode) { root.takeMulti(text); return }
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
    // Junta vários estados: soma votos e seções; % sobre os votos válidos da soma
    function aggregate(jsons) {
        let ts = 0, st = 0, hora = ""
        const by = {}
        for (const j of jsons) {
            ts += parseInt(j.s?.ts) || 0
            st += parseInt(j.s?.st) || 0
            if ((j.ht ?? "") > hora) hora = j.ht
            for (const c of parse(j).cands) {
                if (!by[c.n]) by[c.n] = Object.assign({}, c, { votos: 0, status: "", eleito: false })
                by[c.n].votos += c.votos
            }
        }
        const cands = Object.values(by)
        const total = cands.reduce((a, c) => a + c.votos, 0)
        for (const c of cands) c.pct = total ? c.votos / total * 100 : 0
        cands.sort((x, y) => y.votos - x.votos)
        return { pct: ts ? st / ts * 100 : 0, hora: hora, cands: cands, totalizada: false, estados: jsons.length }
    }
    function takeMulti(text) {
        const map = {}
        for (const line of text.split("\n")) {
            const tab = line.indexOf("\t")
            if (tab < 0) continue
            try { map[line.slice(0, tab)] = JSON.parse(line.slice(tab + 1)) } catch (e) {}
        }
        if (!Object.keys(map).length) { error = "Sem conexão com o TSE (ou resultado ainda não divulgado)"; return }
        error = ""
        if (compare) {
            regionData = regioes.map(r => ({ id: r.id, nome: r.nome, data: aggregate(r.ufs.filter(u => map[u]).map(u => map[u])) }))
            data = aggregate(Object.values(map))      // andamento geral no topo
        } else if (regiao) {
            data = aggregate(regiao.ufs.filter(u => map[u]).map(u => map[u]))
        }
    }
    function blocosDe(d) {
        const out = [0, 0, 0, 0, 0]
        for (const c of d?.cands ?? []) out[c.faixa] += c.pct
        return out
    }
    function faixaDe(p) {
        const f = esp.faixas ?? []
        for (let i = 0; i < f.length; i++) if (p < f[i].ate) return i
        return Math.max(0, f.length - 1)
    }
    // Cores do espectro (neutras, do tema): esquerda -> direita
    function faixaCor(i) {
        return [ShellState.red, Qt.tint(ShellState.red, Qt.alpha(ShellState.textDim, 0.55)), ShellState.textDim,
                Qt.tint(ShellState.blue, Qt.alpha(ShellState.textDim, 0.55)), ShellState.blue][i] ?? ShellState.textDim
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
                    Text { text: I18n.t("Apuração · Eleições 2026"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true }
                    Text { text: root.turno + "º turno · " + (root.turno === "1" ? "4 de outubro" : "25 de outubro") + " · dados do TSE, ao vivo"; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
                Row {
                    id: tabsRow
                    spacing: 8
                    Repeater {
                        model: [{ t: "1", l: "1º turno" }, { t: "2", l: "2º turno" }]
                        Pill { required property var modelData; label: modelData.l; on: root.turno === modelData.t; onPicked: root.turno = modelData.t }
                    }
                    Rectangle { width: 1; height: 22; anchors.verticalCenter: parent.verticalCenter; color: ShellState.s4 }
                    Repeater {
                        model: [{ c: "1", t: "Presidente" }, { c: "3", t: "Governador" }].concat(root.turno === "1" ? [{ c: "5", t: "Senador" }] : [])
                        Pill { required property var modelData; label: modelData.t; on: root.cargo === modelData.c; onPicked: root.cargo = modelData.c }
                    }
                    Pill {
                        id: ufBtn
                        label: root.placeName(root.place) + "  ▾"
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
                visible: !root.compare
                Layout.fillWidth: true
                Layout.preferredHeight: 230
                radius: ShellState.rXl
                color: ShellState.s1
                Item {
                    id: spec
                    anchors.fill: parent
                    anchors.margins: 24
                    anchors.topMargin: 18
                    readonly property real axisY: 92
                    readonly property real w: width
                    Text { text: I18n.t("Espectro político (posição do partido)"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }

                    // Linha do espectro
                    Rectangle {
                        y: spec.axisY - 2
                        width: spec.w; height: 4; radius: 2
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: ShellState.red }
                            GradientStop { position: 0.5; color: ShellState.s5 }
                            GradientStop { position: 1.0; color: ShellState.blue }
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
                                width: tipT.implicitWidth + 16; height: 26; radius: ShellState.rXs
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
                visible: !root.compare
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
                        text: I18n.t("Esquerda + centro-esq.") + " " + root.pt(root.blocos[0] + root.blocos[1], 1) + "%  ·  " + I18n.t("Direita + centro-dir.") + " " + root.pt(root.blocos[3] + root.blocos[4], 1) + "%"
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
                    }
                }
            }

            // ---- Comparar regiões ----
            GridLayout {
                visible: root.compare
                Layout.fillWidth: true
                columns: win.width >= 1000 ? 5 : win.width >= 640 ? 3 : 2
                rowSpacing: 12
                columnSpacing: 12
                Repeater {
                    model: root.regionData
                    Rectangle {
                        id: rc
                        required property var modelData
                        readonly property var bl: root.blocosDe(modelData.data)
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        implicitHeight: rcCol.implicitHeight + 32
                        radius: ShellState.rXl
                        color: rcA.containsMouse ? ShellState.s2 : ShellState.s1
                        MouseArea { id: rcA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.uf = rc.modelData.id }
                        ColumnLayout {
                            id: rcCol
                            x: 16; y: 16
                            width: parent.width - 32
                            spacing: 10
                            Text { text: rc.modelData.nome; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 17; font.bold: true }
                            Text { text: root.pt(rc.modelData.data.pct, 1) + "% apurado · " + rc.modelData.data.estados + " estados"; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            // Mais votados
                            Repeater {
                                model: rc.modelData.data.cands.slice(0, 3)
                                ColumnLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 3
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: modelData.nome; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                                        Text { text: root.pt(modelData.pct, 1) + "%"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 5; radius: 2.5; color: ShellState.s3
                                        Rectangle { width: parent.width * modelData.pct / 100; height: 5; radius: 2.5; color: root.faixaCor(modelData.faixa); Behavior on width { NumberAnimation { duration: 500 } } }
                                    }
                                    Text { text: modelData.partido; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 10 }
                                }
                            }
                            Item { implicitHeight: 4 }
                            // Blocos da região
                            Rectangle {
                                Layout.fillWidth: true; height: 14; radius: 7; clip: true; color: ShellState.s3
                                Row {
                                    anchors.fill: parent
                                    Repeater {
                                        model: 5
                                        Rectangle { required property int index; width: parent.width * rc.bl[index] / 100; height: parent.height; color: root.faixaCor(index) }
                                    }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: I18n.t("Esq.") + " " + root.pt(rc.bl[0] + rc.bl[1], 1) + "%" + (rc.bl[2] >= 0.05 ? "  ·  " + I18n.t("Centro") + " " + root.pt(rc.bl[2], 1) + "%" : "") + "  ·  " + I18n.t("Dir.") + " " + root.pt(rc.bl[3] + rc.bl[4], 1) + "%"
                                color: ShellState.fgSoft; font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                    }
                }
                Text {
                    visible: root.regionData.length === 0
                    text: root.loading ? "Somando os 27 estados…" : ""
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                }
            }

            // ---- Esquerda × direita por região ----
            Rectangle {
                visible: root.compare && root.regionData.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 200
                radius: ShellState.rXl
                color: ShellState.s1
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 22
                    spacing: 12
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: I18n.t("Esquerda × direita por região"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true; Layout.fillWidth: true }
                        Text { text: "← esquerda + centro-esq.     centro-dir. + direita →"; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                    }
                    Repeater {
                        model: root.regionData
                        RowLayout {
                            id: dv
                            required property var modelData
                            readonly property var bl: root.blocosDe(modelData.data)
                            readonly property real esq: bl[0] + bl[1]
                            readonly property real dir: bl[3] + bl[4]
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 12
                            Text { text: dv.modelData.nome; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true; Layout.preferredWidth: 110 }
                            Item {
                                id: track
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                readonly property real half: width / 2
                                Rectangle { anchors.fill: parent; radius: ShellState.rMd; color: ShellState.s2 }
                                Rectangle { x: track.half - 1; width: 2; height: parent.height; color: ShellState.s5 }
                                // Esquerda (cresce para a esquerda a partir do centro)
                                Rectangle {
                                    height: parent.height; radius: ShellState.rMd
                                    width: track.half * dv.esq / 100
                                    x: track.half - width
                                    color: root.faixaCor(0)
                                    Behavior on width { NumberAnimation { duration: 600 } }
                                    Text { anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; visible: parent.width > 60; text: root.pt(dv.esq, 1) + "%"; color: "#000000"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                                }
                                // Direita (cresce para a direita)
                                Rectangle {
                                    height: parent.height; radius: ShellState.rMd
                                    x: track.half
                                    width: track.half * dv.dir / 100
                                    color: root.faixaCor(4)
                                    Behavior on width { NumberAnimation { duration: 600 } }
                                    Text { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; visible: parent.width > 60; text: root.pt(dv.dir, 1) + "%"; color: "#000000"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                                }
                            }
                            Text {
                                Layout.preferredWidth: 150
                                horizontalAlignment: Text.AlignRight
                                text: (dv.dir - dv.esq >= 0 ? "direita +" : "esquerda +") + root.pt(Math.abs(dv.dir - dv.esq), 1) + " p.p."
                                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            // ---- Lista ----
            ListView {
                visible: !root.compare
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
                    radius: ShellState.rMd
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
                text: I18n.t("Fonte: TSE (resultados.tse.jus.br). Posição pelo partido do candidato: classificação aproximada baseada em pesquisa com cientistas políticos (Bolognesi, Ribeiro e Codato, 2023); * = partido novo, posição estimada. É uma referência, não um rótulo dos candidatos.")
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
            radius: ShellState.rLg
            color: ShellState.s2; border.color: ShellState.s4
            Flow {
                id: ufGrid
                x: 12; y: 12; width: parent.width - 24
                spacing: 6
                Text { visible: root.cargo === "1"; width: parent.width; text: I18n.t("Brasil e regiões"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11; topPadding: 2 }
                Repeater {
                    model: root.cargo === "1" ? ["br"].concat(root.regioes.map(r => r.id)).concat(["regioes"]) : []
                    Pill {
                        required property string modelData
                        small: true
                        label: modelData === "regioes" ? "Comparar regiões" : root.placeName(modelData)
                        on: root.place === modelData
                        onPicked: { root.uf = modelData; ufPop.visible = false }
                    }
                }
                Text { width: parent.width; text: root.cargo !== "1" && root.turno === "2" ? "Estados com 2º turno" : I18n.t("Estados"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11; topPadding: 6 }
                Repeater {
                    model: root.cargo === "1" ? root.ufs : root.stateList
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
