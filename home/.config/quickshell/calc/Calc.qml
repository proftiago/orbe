// Orbe Calculadora: conta com resultado ao vivo, porcentagem do jeito do celular
// (200 + 10% = 220), modo científico (aparece sozinho com a janela larga),
// histórico que volta com um clique e teclado completo. O motor das contas é
// CalcEngine.js (lê a expressão, não executa código).
//   qs ipc call calc toggle      Super + C
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"
import "../kit"
import "CalcEngine.js" as Engine

Scope {
    id: root

    property bool shown: false
    property string expr: ""
    property bool justEvaluated: false     // depois do "=", um número novo começa outra conta
    property real ans: 0
    property var history: []               // [{ e, r }]
    property bool degrees: true
    property bool sciWanted: false         // pediu o científico com a janela estreita
    property bool historyShown: false
    property string toast: ""
    readonly property string dec: Qt.locale().decimalPoint
    readonly property var live: Engine.evaluate(expr, { degrees: degrees, ans: ans })
    // Só mostra a prévia quando há conta de verdade (não só um número)
    readonly property bool hasOp: /[+\-−×÷*/^!%√(]|sin|cos|tan|log|ln|abs|ans|π/.test(expr.replace(/^[−-]/, ""))

    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown }
        function calc(e: string): string { const v = Engine.evaluate(e, { degrees: root.degrees, ans: root.ans }); return v === null ? "erro" : root.plain(v) }
        function type(s: string): void { root.shown = true; root.insert(s) }
        function equals(): void { root.equals() }
        function state(): string { return JSON.stringify({ expr: root.expr, live: root.live, history: root.history.length, sci: win.sci }) }
    }

    // ---- Preferências e histórico (sobrevivem ao fechar) ----
    FileView {
        id: store
        path: Quickshell.statePath("calc.json")
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(text() || "{}")
                root.history = d.history || []
                root.degrees = d.degrees !== false
                root.sciWanted = !!d.sci
                root.ans = d.ans || 0
            } catch (e) {}
        }
    }
    function persist() { store.setText(JSON.stringify({ history: history.slice(0, 60), degrees: degrees, sci: sciWanted, ans: ans })) }

    // Número para continuar a conta (sem separador de milhar, vírgula decimal)
    function plain(v) {
        if (Math.abs(v) >= 1e15 || (Math.abs(v) < 1e-9 && v !== 0)) return v.toExponential(8).replace(/\.?0+e/, "e")
        return String(parseFloat(v.toPrecision(12))).replace(".", dec).replace("-", "−")
    }
    function nice(v) { return Engine.format(v, Qt.locale()) }
    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 1600; onTriggered: root.toast = "" }

    // ---- Edição ----
    function insert(s) {
        // Depois do "=", número/função começa do zero; operador continua do resultado
        if (justEvaluated && !/^[+−×÷^!%]/.test(s)) expr = ""
        justEvaluated = false
        const p = field.cursorPosition
        expr = expr.slice(0, p) + s + expr.slice(p)
        field.cursorPosition = p + s.length
    }
    function paren() {
        // Um botão só para os dois parênteses: fecha se há um aberto e o anterior é número
        const before = expr.slice(0, field.cursorPosition)
        const open = (before.match(/\(/g) || []).length - (before.match(/\)/g) || []).length
        insert(open > 0 && /[\d)π!%e]$/.test(before) ? ")" : "(")
    }
    function back() {
        justEvaluated = false
        const p = field.cursorPosition
        if (p < 1) return
        // Apaga "sin(" inteiro, não letra por letra
        const m = expr.slice(0, p).match(/(asin|acos|atan|sin|cos|tan|log|ln|abs|ans)\(?$/)
        const n = m ? m[0].length : 1
        expr = expr.slice(0, p - n) + expr.slice(p)
        field.cursorPosition = p - n
    }
    function clear() { expr = ""; justEvaluated = false }
    function equals() {
        if (!expr.trim()) return
        const v = live
        if (v === null) { say(I18n.t("Conta incompleta")); return }
        if (!justEvaluated) {
            history = [{ e: expr, r: v }].concat(history.filter(h => h.e !== expr)).slice(0, 60)
            ans = v
            persist()
        }
        expr = plain(v)
        justEvaluated = true
        field.cursorPosition = expr.length
    }
    function copy() {
        const v = justEvaluated || live === null ? Engine.evaluate(expr, { degrees: degrees, ans: ans }) : live
        if (v === null) return
        Quickshell.execDetached(["wl-copy", plain(v).replace("−", "-")])
        say(I18n.t("Resultado copiado"))
    }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Calculadora")
        implicitWidth: 400
        implicitHeight: 640
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false; else field.forceActiveFocus()
        // Largo o bastante → científico ao lado; muito largo → histórico também fixo
        readonly property bool wide: width >= 640
        readonly property bool sci: wide || root.sciWanted
        readonly property bool histDocked: width >= 900

        Shortcut { sequence: "Escape"; onActivated: root.historyShown ? root.historyShown = false : (root.expr ? root.clear() : root.shown = false) }
        Shortcut { sequence: "Ctrl+C"; enabled: !field.selectedText; onActivated: root.copy() }
        Shortcut { sequence: "Ctrl+H"; onActivated: root.historyShown = !root.historyShown }
        // Ctrl+S é "salvar" no resto do Orbe: aqui o científico fica no Ctrl+E
        Shortcut { sequence: "Ctrl+E"; onActivated: { root.sciWanted = !root.sciWanted; root.persist() } }
        Shortcut { sequence: "Ctrl+D"; onActivated: { root.degrees = !root.degrees; root.persist() } }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 18

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                // ---- Barra de cima ----
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Chip {
                        visible: win.sci
                        label: root.degrees ? I18n.t("Graus") : I18n.t("Radianos")
                        tip: "Ctrl+D"
                        onClicked: { root.degrees = !root.degrees; root.persist() }
                    }
                    Item { Layout.fillWidth: true }
                    Chip {
                        visible: !win.wide
                        label: I18n.t("Científica")
                        on: root.sciWanted
                        tip: "Ctrl+E"
                        onClicked: { root.sciWanted = !root.sciWanted; root.persist() }
                    }
                    Chip {
                        visible: !win.histDocked
                        label: I18n.t("Histórico")
                        on: root.historyShown
                        tip: "Ctrl+H"
                        onClicked: root.historyShown = !root.historyShown
                    }
                }

                // ---- Visor ----
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 130
                    spacing: 4
                    Item { Layout.fillHeight: true }
                    // A conta anterior, pequena, depois do "="
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        visible: root.justEvaluated && root.history.length > 0
                        text: root.history.length ? root.history[0].e + " =" : ""
                        color: ShellState.textDim
                        font.family: ShellState.uiFont
                        font.pixelSize: 17
                        elide: Text.ElideLeft
                    }
                    Flickable {
                        id: flick
                        Layout.fillWidth: true
                        Layout.preferredHeight: field.font.pixelSize * 1.35
                        contentWidth: Math.max(width, field.contentWidth + 4)
                        clip: true
                        interactive: contentWidth > width
                        // Mantém o cursor à vista (o texto cresce para a esquerda)
                        contentX: Math.max(0, Math.min(contentWidth - width, field.cursorRectangle.x - width + 30))
                        TextInput {
                            id: field
                            width: flick.contentWidth
                            height: flick.height
                            horizontalAlignment: TextInput.AlignRight
                            verticalAlignment: TextInput.AlignVCenter
                            text: root.expr
                            color: ShellState.fg
                            selectionColor: ShellState.accent
                            selectedTextColor: ShellState.onAccent
                            font.family: ShellState.uiFont
                            font.weight: Font.Light
                            font.pixelSize: Math.round(Math.max(30, Math.min(58, 58 - Math.max(0, root.expr.length - 9) * 2.4)))
                            focus: true
                            // Teclado normal vira os símbolos bonitos: * / - . viram × ÷ − ,
                            onTextEdited: {
                                const p = cursorPosition
                                const t = text.replace(/\*/g, "×").replace(/\//g, "÷").replace(/-/g, "−").replace(/\./g, root.dec)
                                                .replace(/[^0-9,+−×÷^!%()√πa-zA-Z ]/g, "")
                                if (root.justEvaluated && t.length > root.expr.length) {
                                    const added = t.slice(p - 1, p)
                                    root.justEvaluated = false
                                    if (!/[+−×÷^!%]/.test(added)) { root.expr = added; cursorPosition = 1; return }
                                }
                                root.justEvaluated = false
                                root.expr = t
                                cursorPosition = Math.min(p, t.length)
                            }
                            Keys.onReturnPressed: root.equals()
                            Keys.onEnterPressed: root.equals()
                            Keys.onPressed: e => {
                                if (e.text === "=") { root.equals(); e.accepted = true }
                                else if (e.text === "(" || e.text === ")") { root.insert(e.text); e.accepted = true }
                            }
                        }
                    }
                    // Resultado ao vivo
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        text: root.toast || (!root.justEvaluated && root.hasOp && root.live !== null ? "= " + root.nice(root.live) : " ")
                        color: root.toast ? ShellState.accent : ShellState.textDim
                        font.family: ShellState.uiFont
                        font.pixelSize: 24
                        elide: Text.ElideLeft
                    }
                }

                // ---- Teclas ----
                // Larga: científica à esquerda; estreita: em cima, em linhas menores
                GridLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(win.height * (win.sci && !win.wide ? 0.66 : 0.62), win.sci && !win.wide ? 560 : 470)
                    columns: win.wide ? 2 : 1
                    rowSpacing: 10
                    columnSpacing: 10

                    GridLayout {
                        visible: win.sci
                        Layout.fillHeight: win.wide
                        Layout.preferredHeight: win.wide ? -1 : 3 * 40 + 2 * 8
                        Layout.preferredWidth: win.wide ? 230 : -1
                        Layout.fillWidth: !win.wide
                        columns: win.wide ? 3 : 5
                        rowSpacing: win.wide ? 10 : 8
                        columnSpacing: win.wide ? 10 : 8
                        Repeater {
                            model: [
                                { l: "sin", i: "sin(" }, { l: "cos", i: "cos(" }, { l: "tan", i: "tan(" },
                                { l: "sin⁻¹", i: "asin(" }, { l: "cos⁻¹", i: "acos(" }, { l: "tan⁻¹", i: "atan(" },
                                { l: "ln", i: "ln(" }, { l: "log", i: "log(" }, { l: "√", i: "√" },
                                { l: "x²", i: "^2" }, { l: "xʸ", i: "^" }, { l: "x!", i: "!" },
                                { l: "π", i: "π" }, { l: "e", i: "e" }, { l: "ans", i: "ans" }
                            ]
                            Key { label: modelData.l; kind: "fn"; small: true; Layout.minimumHeight: 32; onClicked: root.insert(modelData.i) }
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 4
                        rowSpacing: 10
                        columnSpacing: 10
                        Key { label: "C"; kind: "fn"; onClicked: root.clear() }
                        Key { label: "( )"; kind: "fn"; onClicked: root.paren() }
                        Key { label: "%"; kind: "fn"; onClicked: root.insert("%") }
                        Key { label: "÷"; kind: "op"; onClicked: root.insert("÷") }
                        Key { label: "7"; onClicked: root.insert("7") }
                        Key { label: "8"; onClicked: root.insert("8") }
                        Key { label: "9"; onClicked: root.insert("9") }
                        Key { label: "×"; kind: "op"; onClicked: root.insert("×") }
                        Key { label: "4"; onClicked: root.insert("4") }
                        Key { label: "5"; onClicked: root.insert("5") }
                        Key { label: "6"; onClicked: root.insert("6") }
                        Key { label: "−"; kind: "op"; onClicked: root.insert("−") }
                        Key { label: "1"; onClicked: root.insert("1") }
                        Key { label: "2"; onClicked: root.insert("2") }
                        Key { label: "3"; onClicked: root.insert("3") }
                        Key { label: "+"; kind: "op"; onClicked: root.insert("+") }
                        Key { label: "⌫"; kind: "fn"; onClicked: root.back() }
                        Key { label: "0"; onClicked: root.insert("0") }
                        Key { label: root.dec; onClicked: root.insert(root.dec) }
                        Key { label: "="; kind: "eq"; onClicked: root.equals() }
                    }
                }
            }

            // ---- Histórico fixo (janela bem larga) ----
            History {
                visible: win.histDocked
                Layout.preferredWidth: 260
                Layout.fillHeight: true
            }
        }

        // ---- Histórico por cima (janela estreita) ----
        Rectangle {
            anchors.fill: parent
            visible: root.historyShown && !win.histDocked
            color: "#cc000000"
            MouseArea { anchors.fill: parent; onClicked: root.historyShown = false }
            History {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 12
                width: Math.min(parent.width - 24, 320)
                panel: true
            }
        }
    }

    // ---- Peças ----
    component Key: Rectangle {
        id: k
        property string label
        property string kind: "num"           // num | op | fn | eq
        property bool small: false
        signal clicked()
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 38
        radius: Math.min(width, height) / 2
        // cores da Calculadora do macOS: operações em laranja, funções em
        // cinza claro, números em cinza escuro
        color: kind === "eq" || kind === "op" ? (ma.pressed ? "#fcc78d" : ma.containsMouse ? "#ffb340" : "#ff9f0a")
             : kind === "fn" ? (ma.pressed ? "#8e8e93" : ma.containsMouse ? "#6e6e72" : (ShellState.light ? "#d4d4d2" : "#5c5c5f"))
             : (ma.pressed ? "#636366" : ma.containsMouse ? (ShellState.light ? "#e6e6e8" : "#3a3a3c") : (ShellState.light ? "#f2f2f4" : "#2a2a2c"))
        scale: ma.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: 90 } }
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Text {
            anchors.centerIn: parent
            text: k.label
            color: k.kind === "eq" || k.kind === "op" ? "#ffffff" : ShellState.light && k.kind === "fn" ? "#000000" : ShellState.fg
            font.family: ShellState.uiFont
            // Os sinais ÷ × − + são pequenos na fonte: um pouco maiores
            font.pixelSize: (k.kind === "op" || k.kind === "eq" ? 1.3 : 1) * (k.small ? Math.min(19, k.height * 0.38) : Math.min(28, k.height * 0.42))
            font.weight: k.kind === "num" ? Font.Normal : Font.Medium
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { k.clicked(); field.forceActiveFocus() }
            // Segurar o ⌫/C não é preciso: o teclado faz isso
        }
    }

    component Chip: Rectangle {
        id: c
        property string label
        property string tip
        property bool on: false
        signal clicked()
        implicitWidth: ct.implicitWidth + 24
        implicitHeight: 30
        radius: 15
        color: on ? Qt.alpha(ShellState.accent, 0.22) : (cm.containsMouse ? ShellState.s3 : ShellState.s2)
        Text {
            id: ct
            anchors.centerIn: parent
            text: c.label
            color: c.on ? ShellState.accent : ShellState.fgSoft
            font.family: ShellState.uiFont
            font.pixelSize: 13
        }
        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.clicked() }
    }

    component History: Rectangle {
        id: h
        property bool panel: false
        radius: ShellState.rLg
        color: panel ? ShellState.s1 : "transparent"
        border.color: panel ? ShellState.s3 : "transparent"
        MouseArea { anchors.fill: parent }        // não fecha ao clicar dentro
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: h.panel ? 16 : 0
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                Text { text: I18n.t("Histórico"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 17; font.bold: true; Layout.fillWidth: true }
                Text {
                    visible: root.history.length > 0
                    text: I18n.t("Limpar")
                    color: lm.containsMouse ? ShellState.accent : ShellState.textDim
                    font.family: ShellState.uiFont
                    font.pixelSize: 13
                    MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.history = []; root.persist() } }
                }
            }
            Text {
                visible: !root.history.length
                text: I18n.t("As contas feitas aparecem aqui.")
                color: ShellState.textFaint
                font.family: ShellState.uiFont
                font.pixelSize: 13
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: root.history
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width
                    height: col.implicitHeight + 16
                    radius: ShellState.rMd
                    color: hm.containsMouse ? ShellState.s2 : "transparent"
                    Column {
                        id: col
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: 10
                        spacing: 2
                        Text { width: parent.width; horizontalAlignment: Text.AlignRight; text: modelData.e; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13; elide: Text.ElideLeft }
                        Text { width: parent.width; horizontalAlignment: Text.AlignRight; text: "= " + root.nice(modelData.r); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 19; elide: Text.ElideLeft }
                    }
                    MouseArea {
                        id: hm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        // Clique: traz a conta de volta; clique direito: só o resultado
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: m => {
                            root.justEvaluated = false
                            root.expr = m.button === Qt.RightButton ? root.plain(modelData.r) : modelData.e
                            field.cursorPosition = root.expr.length
                            root.historyShown = false
                            field.forceActiveFocus()
                        }
                    }
                }
            }
        }
    }
}
