// App de Configurações do Hyprland (inspirado no HyprMod), com a cara da
// barra: preto, minimalista, estilo Android. Abre com
// `qs ipc call settings open` (botão no menu rápido e atalho no lançador).
//
// Tudo muda na hora e fica salvo no ~/.config/hypr/modules/settings.lua
// (gerado; os outros módulos ficam intactos). Os atalhos são editados no
// binds.lua. Ctrl+Z desfaz, Ctrl+F busca. O trabalho pesado fica no
// ~/.config/hypr/scripts/hyprsettings.py.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../services"
import "../theme"

Scope {
    id: app
    property bool open: false
    // Referência para passar adiante: `app: app` dentro de um filho que também
    // tem uma propriedade `app` apontaria para ela mesma
    readonly property var appRef: app

    readonly property string script: Paths.lib + "/hyprsettings.py"
    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"

    IpcHandler {
        target: "settings"
        function open(): void { app.open = true }
        function toggle(): void { app.open = !app.open }
        // `qs ipc call settings openPage about` (ids: connections, look, fonts, …)
        function openPage(id: string): void { app.page = id; app.open = true }
        // Abre a página já numa ação (ex.: `openPageAction printers add` = procurar impressoras)
        function openPageAction(id: string, action: string): void { app.pageAction = action; app.page = id; app.open = true }
        // Rola a página aberta (capturas de tela e testes)
        function scroll(y: int): void { content.contentY = Math.max(0, Math.min(y, content.contentHeight - content.height)) }
        // Chamado pelo Esc do submapa de gravação de atalho
        function cancelCapture(): void { if (bindsLoader.item) bindsLoader.item.stopCapture() }
    }

    // ---------- Dados ----------
    property var sections: []
    property bool railSearch: false        // busca aberta no topo (lateral estreita)
    property string pageAction: ""     // ação pedida ao abrir a página (a página consome e limpa)
    property string page: "connections"
    // Barra lateral enxuta, como no macOS: só as categorias. As que têm
    // `children` mostram no topo uma lista (com ›) que abre as subpáginas.
    // A página atual (`page`) é a única fonte da verdade; a lateral só marca
    // a categoria dela (sem abas nem "última aba", que já deram bug).
    readonly property var navModel: [
        { id: "connections" },
        { id: "sound" },
        { id: "monitors" },
        { id: "power" },
        { header: "" },
        { id: "general", children: ["about", "updates", "storage", "machine", "language", "time", "backup", "doctor"] },
        { id: "look", children: ["dock", "lockscreen", "fonts"] },
        { id: "notifications" },
        { header: "" },
        { id: "input", children: ["binds", "snippets"] },
        { id: "printers" },
        { id: "apps", children: ["defaults", "automations"] },
        { header: "" },
        { id: "privacy", children: ["security", "screentime", "camera"] }
    ]
    readonly property var pageIcons: ({
        connections: "󰖩", sound: "󰕾", monitors: "󰍹", power: "󰂄", general: "󰒓",
        look: "󰏘", dock: "󰍜", lockscreen: "󰌾", fonts: "󰛖", input: "󰌌", binds: "󰌓", printers: "󰐪", camera: "󰄀",
        apps: "󰀻", defaults: "󰁔", notifications: "󰂚", snippets: "󰅌", automations: "󰁪",
        privacy: "󰒃", security: "󰌆", screentime: "󱎫", updates: "󰚰", backup: "󰁯", storage: "󰋊",
        machine: "󰓅", language: "󰗊", time: "󰥔", doctor: "󰓙", about: "󰋼", account: "󰀄"
    })
    function pageIcon(id) { return pageIcons[id] ?? "󰀉" }
    // subpágina -> categoria da lateral
    readonly property var parentOf: {
        const m = {}
        for (const n of navModel) for (const c of (n.children ?? [])) m[c] = n.id
        return m
    }
    function childrenOf(id) { return navModel.find(n => n.id === id)?.children ?? [] }
    function sideOf(id) { return parentOf[id] ?? id }
    readonly property var tabTitles: ({
        connections: I18n.t("Conexões"), sound: I18n.t("Som"), monitors: I18n.t("Monitores"),
        look: I18n.t("Aparência"), dock: I18n.t("Dock"), lockscreen: I18n.t("Tela de bloqueio"), fonts: I18n.t("Fontes"),
        power: I18n.t("Energia"), input: I18n.t("Teclado e mouse"), binds: I18n.t("Atalhos"), printers: I18n.t("Impressoras"), camera: I18n.t("Câmera"),
        apps: "Apps", general: I18n.t("Geral"), defaults: I18n.t("Apps padrão"), notifications: I18n.t("Notificações"), snippets: I18n.t("Textos rápidos"), automations: I18n.t("Automações"),
        privacy: I18n.t("Privacidade e segurança"), security: I18n.t("Segurança"), screentime: I18n.t("Tempo de uso"),
        updates: I18n.t("Atualizações"), backup: I18n.t("Backup"), storage: I18n.t("Armazenamento"), machine: I18n.t("Máquina"), language: I18n.t("Idioma e região"),
        time: I18n.t("Data e hora"), doctor: I18n.t("Diagnóstico"), about: I18n.t("Sobre"), account: I18n.t("Sua conta")
    })
    // Palavras que levam a cada página na busca (além do nome dela)
    readonly property var pageWords: ({
        connections: "wi-fi wifi internet rede bluetooth celular kde connect ip", sound: "som volume alto-falante caixa fone microfone ruído mixer audio",
        monitors: "monitor tela resolução escala hdmi projetor duplicar", look: "tema cores desfoque bordas janelas animações cursor tamanho contraste ícones icones launcher lançador spotlight launchpad vicinae",
        dock: "dock barra de apps fixar monitor externo lateral", lockscreen: "bloqueio relógio widgets", fonts: "fonte letra tamanho", power: "bateria energia carga suspender escurecer bloquear desempenho cafeína inatividade",
        input: "teclado mouse touchpad layout abnt velocidade", binds: "atalhos teclas", printers: "impressora imprimir scanner", camera: "câmera webcam brilho foco",
        apps: "apps programas desinstalar esconder", defaults: "abrir com padrão navegador pdf imagens vídeo música e-mail", notifications: "notificações não perturbe balão silenciar",
        snippets: "textos rápidos expansão", automations: "automações automático quando regra hook gatilho evento ação comando bloquear carregador wi-fi fone", privacy: "privacidade cofre câmera microfone uso", security: "segurança firewall criptografia secure boot sudo rosto",
        screentime: "tempo de uso apps horas", updates: "atualizações atualizar pacotes sistema versão", backup: "backup cópia drive github restaurar restauração lixeira",
        storage: "armazenamento disco espaço limpar", machine: "máquina visão geral sensores cpu gpu ssd disco bateria rede ping inicialização sessão", language: "idioma região formato português inglês", time: "data hora fuso relógio 24 horas",
        general: "geral sistema sobre atualizações armazenamento idioma data hora backup máquina diagnóstico",
        doctor: "diagnóstico problemas consertar saúde", about: "sobre versão computador modelo", account: "conta usuário senha root administrador trocar foto rosto google agenda drive"
    })
    readonly property var pageResults: {
        const q = plain(query.trim())
        if (!q) return []
        return Object.keys(tabTitles).filter(id => plain(tabTitles[id] + " " + (pageWords[id] ?? "")).includes(q))
    }
    function go(id) { page = id; searchInput.text = ""; query = ""; railSearch = false }
    // Voltar/avançar (setas da barra de ferramentas, Alt+←/→)
    property var hist: []
    property int histIdx: -1
    property bool histMoving: false
    onPageChanged: {
        content.contentY = 0
        if (histMoving) return
        const h = hist.slice(0, histIdx + 1)
        if (h[h.length - 1] !== page) h.push(page)
        hist = h.slice(-50); histIdx = hist.length - 1
    }
    function back() { if (histIdx > 0) { histMoving = true; histIdx--; go(hist[histIdx]); histMoving = false } }
    function forward() { if (histIdx < hist.length - 1) { histMoving = true; histIdx++; go(hist[histIdx]); histMoving = false } }
    Component.onCompleted: { hist = [page]; histIdx = 0 }
    // Cores dos ícones da barra lateral (como no macOS)
    readonly property var pageColors: ({
        connections: "#0a84ff", sound: "#ff375f", monitors: "#0a84ff", power: "#30d158",
        look: "#3a3a3c", dock: "#0a84ff", lockscreen: "#1c1c1e", fonts: "#ff9f0a",
        input: "#8e8e93", binds: "#8e8e93", printers: "#8e8e93", camera: "#636366",
        apps: "#0a84ff", defaults: "#5e5ce6", notifications: "#ff453a", snippets: "#ff9f0a", automations: "#bf5af2",
        privacy: "#0a84ff", security: "#ff375f", screentime: "#5e5ce6",
        general: "#8e8e93", updates: "#8e8e93", backup: "#30b0c7", storage: "#8e8e93", machine: "#64d2ff", language: "#0a84ff",
        time: "#ff9f0a", doctor: "#30d158", about: "#8e8e93", account: "#8e8e93"
    })
    function pageColor(id) { return pageColors[id] ?? "#8e8e93" }
    // Frase do cabeçalho de cada página
    readonly property var pageDesc: ({
        connections: I18n.t("Wi-Fi, Bluetooth, celular e rede. Conecte, esqueça e veja o que está ligado."),
        sound: I18n.t("Saída e entrada de áudio, volume de cada app, filtro de ruído e os sons do sistema."),
        monitors: I18n.t("Resolução, escala, posição e rotação de cada tela."),
        power: I18n.t("Bateria, perfil de desempenho e o que acontece quando o computador fica parado."),
        look: I18n.t("Tema, cores, janelas, barra, ícones, cursor e o launcher."),
        dock: I18n.t("A barra de apps do monitor externo e quais apps ficam nela."),
        lockscreen: I18n.t("Relógio, widgets e o visual da tela de bloqueio e do login."),
        fonts: I18n.t("As fontes da interface, dos apps e do terminal."),
        input: I18n.t("Layout do teclado, velocidade do mouse e gestos do touchpad."),
        binds: I18n.t("Os atalhos de teclado do sistema. Clique num atalho para trocar."),
        printers: I18n.t("Impressoras e scanners: adicionar, testar e ver a fila."),
        camera: I18n.t("Imagem da webcam: brilho, contraste, foco e prévia."),
        apps: I18n.t("Os apps instalados: abrir, esconder do launcher ou desinstalar."),
        defaults: I18n.t("Qual app abre cada tipo de arquivo e link."),
        notifications: I18n.t("Não perturbe, balões e as regras de cada app."),
        snippets: I18n.t("Textos que se expandem sozinhos enquanto você digita."),
        automations: I18n.t("Quando algo acontecer, o sistema faz uma ação por você."),
        privacy: I18n.t("Quem usa a câmera, o microfone e a localização, e o cofre de arquivos."),
        security: I18n.t("Firewall, criptografia, Secure Boot e desbloqueio com o rosto."),
        screentime: I18n.t("Quanto tempo você passa em cada app, por dia e por semana."),
        updates: I18n.t("Atualize o sistema e os apps, e veja o que mudou."),
        backup: I18n.t("Cópia das suas configurações e arquivos no Drive e no GitHub."),
        storage: I18n.t("O que ocupa o disco e o que dá para limpar com segurança."),
        machine: I18n.t("Processador, memória, discos, temperatura e rede em tempo real."),
        language: I18n.t("Idioma do sistema e formatos de data, número e moeda."),
        time: I18n.t("Data, hora, fuso horário e formato do relógio."),
        doctor: I18n.t("Procura problemas no sistema e conserta com um clique."),
        about: I18n.t("Este computador: modelo, sistema e versão do Orbe."),
        account: I18n.t("Nome, foto, senha, rosto e contas conectadas."),
        general: I18n.t("Sobre este computador, atualizações, armazenamento, idioma, data e hora, backup e diagnóstico.")
    })
    // Conta (cartão no topo da barra lateral)
    property var me: ({ name: "", avatar: "" })
    Process {
        id: meJob
        command: [Paths.lib + "/orbe-sistema", "account"]
        stdout: StdioCollector { onStreamFinished: { try { app.me = JSON.parse(text) } catch (e) {} } }
    }
    property string query: ""
    onOpenChanged: if (open) { reload(); loadCursors(); loadIcons(); meJob.running = true }

    function reload() { schemaJob.running = true }
    Process {
        id: schemaJob
        command: ["python3", app.script, "schema"]
        stdout: StdioCollector {
            onStreamFinished: { try { app.sections = JSON.parse(text) } catch (e) { app.showToast(I18n.t("Não consegui ler as opções")) } }
        }
    }
    readonly property var allOptions: {
        const out = []
        for (const s of sections) for (const g of (s.groups ?? [])) for (const o of g.options)
            out.push(Object.assign({ section: s.title, group: g.title }, o))
        return out
    }
    function plain(t) { return (t ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase() }
    readonly property var searchResults: {
        const q = plain(query.trim())
        if (!q) return []
        return allOptions.filter(o => plain(o.label + " " + o.group + " " + o.section).includes(q))
    }

    // Texto do valor
    function optionByKey(key) {
        for (const sec of sections)
            for (const g of sec.groups ?? [])
                for (const o of g.options ?? []) if (o.key === key) return o
        return undefined
    }
    function fmt(o, v) {
        if (v === undefined || v === null) return ""
        switch (o.type) {
        case "alpha": return Math.round(v / 255 * 100) + "%"
        case "float": return o.unit === "%" ? Math.round(v * 100) + "%" : o.unit === "×" ? v.toFixed(1) + "×" : v.toFixed(2)
        default:      return v + (o.unit ? (o.unit === "/s" ? "/s" : " " + o.unit) : "")
        }
    }
    function choiceLabel(o) {
        const c = (o.choices ?? []).find(c => String(c[0]) === String(o.value))
        return c ? c[1] : String(o.value || I18n.t("Padrão"))
    }

    // Atualiza o valor mostrado sem esperar o script
    function patchLocal(key, value, custom) {
        const s2 = JSON.parse(JSON.stringify(sections))
        for (const s of s2) for (const g of (s.groups ?? [])) for (const o of g.options)
            if (o.key === key) { o.value = value; o.custom = custom }
        sections = s2
    }

    // ---------- Mudanças (fila agrupada) + desfazer ----------
    property var pending: ({})
    property var undoStack: []
    property string lastKey: ""
    property real lastTime: 0

    function setOption(o, value) {
        // Um arraste contínuo vira uma entrada só no desfazer
        const now = Date.now()
        if (!(o.key === lastKey && now - lastTime < 1500))
            undoStack = undoStack.concat([{ type: "option", key: o.key, old: o.value, wasCustom: o.custom, label: o.label }])
        lastKey = o.key; lastTime = now
        patchLocal(o.key, value, true)
        const p = Object.assign({}, pending); p[o.key] = value; pending = p
        flush.restart()
    }
    Timer {
        id: flush
        interval: 120
        onTriggered: {
            if (setJob.running) { restart(); return }
            if (!Object.keys(app.pending).length) return
            setJob.relayout = "input:kb_layout" in app.pending
            setJob.command = ["python3", app.script, "set-many", JSON.stringify(app.pending)]
            app.pending = {}
            setJob.running = true
        }
    }
    Process {
        id: setJob
        property bool relayout: false
        stderr: StdioCollector { onStreamFinished: if (text.trim()) app.showToast(text.trim()) }
        onExited: code => { if (code !== 0 || relayout) app.reload() }
    }
    function resetOption(key) {
        lastKey = ""
        resetJob.command = ["python3", app.script, "reset", key]
        resetJob.running = true
    }
    Process { id: resetJob; onExited: app.reload() }

    function undo() {
        if (!undoStack.length) return
        const u = undoStack[undoStack.length - 1]
        undoStack = undoStack.slice(0, -1)
        lastKey = ""
        if (u.type === "option") {
            if (!u.wasCustom) { resetOption(u.key); showToast(I18n.t("Desfeito: ") + u.label); return }
            patchLocal(u.key, u.old, true)
            const p = Object.assign({}, pending); p[u.key] = u.old; pending = p
            flush.restart()
        } else if (u.type === "bind") {
            bindJob.command = ["python3", app.script, "bind-set", String(u.line), u.text, u.old]
            bindJob.after = () => { if (bindsLoader.item) bindsLoader.item.reload() }
            bindJob.running = true
        } else if (u.type === "cursor") {
            applyCursor(u.theme, u.size, false)
        }
        showToast(I18n.t("Desfeito: ") + u.label)
    }

    // Atalhos (chamado pela página)
    function setBind(b, combo, after) {
        bindJob.command = ["python3", app.script, "bind-set", String(b.line), b.text, combo]
        bindJob.after = after
        bindJob.pendingUndo = { type: "bind", line: b.line, old: b.combo, label: b.label }
        bindJob.running = true
    }
    Process {
        id: bindJob
        property var after: null
        property var pendingUndo: null
        stdout: StdioCollector {
            id: bindOut
            onStreamFinished: {
                try {
                    const r = JSON.parse(text)
                    if (bindJob.pendingUndo) {
                        app.undoStack = app.undoStack.concat([Object.assign({ text: r.text }, bindJob.pendingUndo)])
                        app.showToast(bindJob.pendingUndo.label + ": " + r.combo)
                    }
                } catch (e) {}
                bindJob.pendingUndo = null
            }
        }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) app.showToast(text.trim()) }
        onExited: if (after) after()
    }

    // Cursor
    property var cursorInfo: ({ themes: [], current: "", size: 24 })
    function loadCursors() { cursorJob.running = true }
    Process {
        id: cursorJob
        command: ["python3", app.script, "cursors"]
        stdout: StdioCollector { onStreamFinished: { try { app.cursorInfo = JSON.parse(text) } catch (e) {} } }
    }
    function applyCursor(theme, size, withUndo) {
        if (withUndo !== false)
            undoStack = undoStack.concat([{ type: "cursor", theme: cursorInfo.current, size: cursorInfo.size, label: "Cursor" }])
        cursorInfo = { themes: cursorInfo.themes, info: cursorInfo.info, current: theme, size: size }
        cursorSet.command = ["python3", app.script, "cursor-set", theme, String(size)]
        cursorSet.running = true
    }
    Process { id: cursorSet }

    // Ícones. A barra, o dock e o menu carregam os ícones só ao abrir: depois de
    // trocar, a interface reinicia sozinha e o Configurações volta aberto nos Ícones.
    property var iconInfo: ({ themes: [], current: "" })
    function loadIcons() { iconJob.running = true }
    Process {
        id: iconJob
        command: ["python3", app.script, "icons"]
        stdout: StdioCollector { onStreamFinished: { try { app.iconInfo = JSON.parse(text) } catch (e) {} } }
    }
    function applyIcons(theme) {
        if (theme === iconInfo.current) return
        iconInfo = { themes: iconInfo.themes, current: theme }
        showToast(I18n.t("Aplicando os ícones…"))
        iconSet.command = ["python3", app.script, "icon-set", theme]
        iconSet.running = true
    }
    Process {
        id: iconSet
        onExited: Quickshell.execDetached(["sh", "-c",
            'sleep 0.8; "$0" --restart; for i in $(seq 80); do sleep 0.25; timeout 2 qs ipc call settings openPage look >/dev/null 2>&1 && break; done; sleep 0.9; qs ipc call settings scroll 999999',
            Paths.lib + "/orbe-shell"])
    }

    // Aviso na parte de baixo
    property string toast: ""
    function showToast(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 4000; onTriggered: app.toast = "" }

    // ---------- Janela ----------
    // Estilo macOS: barra lateral flutuante com ícones coloridos, barra de
    // ferramentas com voltar/avançar e o título, e cada página abre com um
    // cabeçalho (ícone grande, nome e para que serve).
    FloatingWindow {
        id: win
        visible: app.open
        onVisibleChanged: if (!visible) { app.open = false; if (bindsLoader.item) bindsLoader.item.stopCapture() }
        title: I18n.t("Orbe Configurações")
        implicitWidth: 1000
        implicitHeight: 720
        color: ShellState.bg

        Item {
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                if (e.modifiers & Qt.ControlModifier && e.key === Qt.Key_Z) { app.undo(); e.accepted = true }
                else if (e.modifiers & Qt.ControlModifier && e.key === Qt.Key_F) {
                    if (side.rail) { app.railSearch = true; railSearchInput.forceActiveFocus() } else searchInput.forceActiveFocus()
                    e.accepted = true
                }
                else if (e.modifiers & Qt.AltModifier && e.key === Qt.Key_Left) { app.back(); e.accepted = true }
                else if (e.modifiers & Qt.AltModifier && e.key === Qt.Key_Right) { app.forward(); e.accepted = true }
                else if (e.key === Qt.Key_Escape && app.query) { searchInput.text = ""; app.query = ""; app.railSearch = false; e.accepted = true }
            }

            // ---- Barra de ferramentas (sobre o conteúdo) ----
            Rectangle {
                id: toolbar
                z: 5
                x: sidePanel.x + sidePanel.width
                width: parent.width - x
                height: 52
                color: ShellState.bg
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width; height: 1
                    color: Qt.alpha(ShellState.fg, 0.08)
                    opacity: content.contentY > 4 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
                Row {
                    id: navBtns
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Repeater {
                        model: [{ g: "󰅁", f: () => app.back(), on: app.histIdx > 0 },
                                { g: "󰅂", f: () => app.forward(), on: app.histIdx < app.hist.length - 1 }]
                        Rectangle {
                            required property var modelData
                            width: 30; height: 28; radius: 7
                            color: nbA.containsMouse && modelData.on ? Qt.alpha(ShellState.fg, 0.08) : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: parent.modelData.g
                                color: parent.modelData.on ? ShellState.fg : ShellState.textFaint
                                opacity: parent.modelData.on ? 1 : 0.5
                                font.family: app.iconFont; font.pixelSize: 18
                            }
                            MouseArea { id: nbA; anchors.fill: parent; hoverEnabled: true; cursorShape: parent.modelData.on ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (parent.modelData.on) parent.modelData.f() }
                        }
                    }
                }
                Text {
                    anchors.left: navBtns.right; anchors.leftMargin: 10
                    anchors.right: railSearchBox.visible ? railSearchBox.left : parent.right; anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: app.query ? I18n.t("Resultados para “") + app.query + "”" : (app.tabTitles[app.page] ?? "")
                    color: ShellState.fg
                    font.family: app.font; font.pixelSize: 15; font.weight: Font.DemiBold
                }
                // Busca no topo quando a lateral é só de ícones
                Rectangle {
                    id: railSearchBox
                    visible: side.rail && (app.railSearch || app.query !== "")
                    anchors.right: parent.right; anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 200; height: 30; radius: 8
                    color: Qt.alpha(ShellState.fg, 0.07)
                    TextInput {
                        id: railSearchInput
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: ShellState.fg; font.family: app.font; font.pixelSize: 13
                        clip: true
                        text: app.query
                        onTextChanged: if (app.query !== text) app.query = text
                        Keys.onEscapePressed: { app.query = ""; app.railSearch = false }
                        Text { anchors.verticalCenter: parent.verticalCenter; visible: !railSearchInput.text; text: I18n.t("Buscar"); color: ShellState.textFaint; font: railSearchInput.font }
                    }
                }
            }

            RowLayout {
                anchors.fill: parent
                spacing: 0

                // ---- Barra lateral (painel flutuante, como no macOS Tahoe) ----
                // Larga: ícones coloridos com nomes. Estreita: só os ícones.
                Rectangle {
                    id: sidePanel
                    Layout.fillHeight: true
                    Layout.margins: 8
                    Layout.rightMargin: 0
                    Layout.preferredWidth: side.rail ? 56 : win.width >= 1000 ? 244 : 216
                    radius: ShellState.rLg
                    color: Qt.alpha(ShellState.fg, ShellState.light ? 0.035 : 0.045)
                    border.width: 1
                    border.color: Qt.alpha(ShellState.fg, 0.07)

                ColumnLayout {
                    id: side
                    readonly property bool rail: win.width < 820
                    anchors.fill: parent
                    anchors.topMargin: 12; anchors.bottomMargin: 12
                    anchors.leftMargin: rail ? 8 : 10; anchors.rightMargin: rail ? 8 : 10
                    spacing: 2

                    // Busca (na lateral estreita, vira um botão que abre a busca no topo)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 8
                        implicitHeight: 30; radius: 8
                        color: side.rail && searchBtn.containsMouse ? Qt.alpha(ShellState.fg, 0.1) : Qt.alpha(ShellState.fg, 0.07)
                        border.width: searchInput.activeFocus ? 2 : 0
                        border.color: Qt.alpha(ShellState.accent, 0.6)
                        Text {
                            id: searchGlyph
                            x: side.rail ? (parent.width - width) / 2 : 9; anchors.verticalCenter: parent.verticalCenter
                            text: "󰍉"
                            color: ShellState.textFaint
                            font.family: app.iconFont; font.pixelSize: 15
                        }
                        TextInput {
                            id: searchInput
                            visible: !side.rail
                            anchors.fill: parent
                            anchors.leftMargin: 30; anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: ShellState.fg
                            font.family: app.font; font.pixelSize: 13
                            clip: true
                            onTextChanged: if (app.query !== text) app.query = text
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !searchInput.text
                                text: I18n.t("Buscar")
                                color: ShellState.textFaint
                                font: searchInput.font
                            }
                        }
                        MouseArea {
                            id: searchBtn
                            visible: side.rail
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { app.railSearch = true; railSearchInput.forceActiveFocus() }
                        }
                    }
                    // Conta: foto e nome (abre a página Conta), como o Apple Account
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 8
                        implicitHeight: side.rail ? 40 : 54; radius: 10
                        readonly property bool sel: !app.query && app.page === "account"
                        color: sel ? Qt.alpha(ShellState.fg, ShellState.light ? 0.10 : 0.12) : meA.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
                        Item {
                            id: meFace
                            x: side.rail ? (parent.width - width) / 2 : 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: side.rail ? 30 : 38; height: width
                            Rectangle {
                                anchors.fill: parent; radius: width / 2
                                visible: !meImg.visible
                                color: Qt.hsla(((app.me.name || "?").charCodeAt(0) * 37 % 360) / 360, 0.45, 0.42, 1)
                                Text { anchors.centerIn: parent; text: (app.me.name || "?").charAt(0).toUpperCase(); color: "#ffffff"; font.family: app.font; font.pixelSize: parent.width * 0.45; font.bold: true }
                            }
                            Image {
                                id: meImg
                                anchors.fill: parent
                                visible: false
                                source: app.me.avatar ? "file://" + app.me.avatar : ""
                                sourceSize: Qt.size(80, 80)
                                fillMode: Image.PreserveAspectCrop
                                cache: false
                            }
                            // Foto redonda (máscara)
                            MultiEffect {
                                anchors.fill: parent
                                source: meImg
                                visible: app.me.avatar !== "" && meImg.status === Image.Ready
                                maskEnabled: true
                                maskSource: meMask
                                maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
                            }
                            Item {
                                id: meMask
                                anchors.fill: parent
                                layer.enabled: true; visible: false
                                Rectangle { anchors.fill: parent; radius: width / 2; color: "black" }
                            }
                        }
                        Column {
                            visible: !side.rail
                            anchors.left: meFace.right; anchors.leftMargin: 10
                            anchors.right: parent.right; anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Text { width: parent.width; elide: Text.ElideRight; text: app.me.name || I18n.t("Sua conta"); color: ShellState.fg; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Text { width: parent.width; elide: Text.ElideRight; text: I18n.t("Conta, senha e rosto"); color: ShellState.textFaint; font.family: app.font; font.pixelSize: 11 }
                        }
                        MouseArea { id: meA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.go("account") }
                    }
                    // Páginas: rola quando a janela é baixa (desfazer/salvo ficam embaixo)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    ListView {
                        id: nav
                        anchors.fill: parent
                        clip: true
                        spacing: 1
                        boundsBehavior: Flickable.StopAtBounds
                        model: app.navModel
                        delegate: Item {
                            id: navItem
                            required property var modelData
                            required property int index
                            readonly property bool isHeader: modelData.header !== undefined
                            readonly property bool sel: !isHeader && !app.query && app.sideOf(app.page) === modelData.id
                            readonly property string title: isHeader ? modelData.header : (app.tabTitles[modelData.id] ?? modelData.id)
                            width: nav.width
                            // Entre os grupos só um respiro, como no macOS
                            height: isHeader ? (index === 0 ? 0 : side.rail ? 12 : 14) : (side.rail ? 34 : 32)
                            Rectangle {
                                visible: navItem.isHeader && side.rail && navItem.index > 0
                                anchors.centerIn: parent
                                width: 16; height: 1; color: Qt.alpha(ShellState.fg, 0.12)
                            }
                            Rectangle {
                                visible: !navItem.isHeader
                                anchors.fill: parent
                                radius: 9
                                // Versão A (2026-11-21): selecionado em cápsula na cor de destaque
                                color: navItem.sel ? ShellState.accent : navArea.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
                                Behavior on color { ColorAnimation { duration: 120 } }
                                NavIcon {
                                    id: navIcon
                                    x: side.rail ? (parent.width - width) / 2 : 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    size: side.rail ? 26 : 22
                                    glyph: app.pageIcon(navItem.modelData.id)
                                    tint: app.pageColor(navItem.modelData.id)
                                }
                                Text {
                                    visible: !side.rail
                                    anchors.left: navIcon.right; anchors.leftMargin: 9
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: navItem.title
                                    elide: Text.ElideRight
                                    color: navItem.sel ? ShellState.onAccent : ShellState.fg
                                    font.family: app.font; font.pixelSize: 13
                                    font.weight: navItem.sel ? Font.DemiBold : Font.Normal
                                }
                                MouseArea {
                                    id: navArea
                                    anchors.fill: parent
                                    enabled: !navItem.isHeader
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: app.go(navItem.modelData.id)
                                }
                            }
                            // Nome ao passar o mouse (lateral estreita)
                            Rectangle {
                                visible: side.rail && !navItem.isHeader && navArea.containsMouse
                                x: parent.width + 8; anchors.verticalCenter: parent.verticalCenter
                                width: tipT.implicitWidth + 18; height: 26; radius: 7
                                color: ShellState.s4; z: 100
                                Text { id: tipT; anchors.centerIn: parent; text: navItem.title; color: ShellState.fg; font.family: app.font; font.pixelSize: 12 }
                            }
                        }
                    }
                    }
                    // Desfazer
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        visible: app.undoStack.length > 0
                        implicitHeight: 30; radius: 8
                        color: undoArea.containsMouse ? Qt.alpha(ShellState.fg, 0.12) : Qt.alpha(ShellState.fg, 0.07)
                        Row {
                            anchors.centerIn: parent
                            spacing: 7
                            Text { text: "󰕌"; color: ShellState.fg; font.family: app.iconFont; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter }
                            Text { visible: !side.rail; text: I18n.t("Desfazer  (Ctrl+Z)"); color: ShellState.fg; font.family: app.font; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea { id: undoArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.undo() }
                    }
                }
                }

                // ---- Conteúdo ----
                Flickable {
                    id: content
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.topMargin: toolbar.height
                    contentHeight: pageCol.implicitHeight + 60
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: pageCol
                        width: Math.min(content.width - 56, 720)
                        x: (content.width - width) / 2; y: 6
                        spacing: 16

                        // Cabeçalho da página: ícone grande, nome e para que serve
                        // (Column com âncoras: no ColumnLayout ele saía do centro)
                        Item {
                            visible: !app.query && !app.parentOf[app.page]
                            Layout.fillWidth: true
                            Layout.bottomMargin: 4
                            implicitHeight: heroCol.implicitHeight
                            Column {
                                id: heroCol
                                width: parent.width
                                spacing: 6
                                NavIcon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: app.page !== "account"
                                    size: 60
                                    glyph: app.pageIcon(app.page)
                                    tint: app.pageColor(app.page)
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: app.page === "account"
                                    width: 64; height: 64; radius: 32
                                    color: Qt.hsla(((app.me.name || "?").charCodeAt(0) * 37 % 360) / 360, 0.45, 0.42, 1)
                                    Text { anchors.centerIn: parent; text: (app.me.name || "?").charAt(0).toUpperCase(); color: "#ffffff"; font.family: app.font; font.pixelSize: 28; font.bold: true }
                                    MultiEffect {
                                        anchors.fill: parent
                                        source: meImg
                                        visible: app.me.avatar !== "" && meImg.status === Image.Ready
                                        maskEnabled: true
                                        maskSource: meMask
                                        maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
                                    }
                                }
                                Item { width: 1; height: 4 }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: app.page === "account" && app.me.name ? app.me.name : (app.tabTitles[app.page] ?? "")
                                    color: ShellState.fg
                                    font.family: app.font; font.pixelSize: 22; font.bold: true
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Math.min(480, parent.width)
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    text: app.pageDesc[app.page] ?? ""
                                    visible: text !== ""
                                    color: ShellState.textDim
                                    font.family: app.font; font.pixelSize: 13
                                    lineHeight: 1.15
                                }
                            }
                        }

                        // Subpáginas da categoria (Geral › Sobre, Atualizações…)
                        NavList {
                            app: appRef
                            pages: app.query ? [] : app.childrenOf(app.page)
                        }

                        // Tema (na Aparência): as paletas de services/themes.json
                        ColumnLayout {
                            visible: !app.query && app.page === "look"
                            Layout.fillWidth: true
                            spacing: 8
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 8; Layout.rightMargin: 8
                                Text { text: I18n.t("Tema"); color: ShellState.textDim; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                Text { text: I18n.t("Super + T: temas na ilha"); color: ShellState.textFaint; font.family: app.font; font.pixelSize: 11 }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: themeFlow.implicitHeight + 32
                                radius: ShellState.rMd
                                color: ShellState.s1
                                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                                Flow {
                                    id: themeFlow
                                    x: 16; y: 16
                                    width: parent.width - 32
                                    spacing: 14
                                    readonly property int cardW: Math.floor((width - spacing * (cols - 1)) / cols)
                                    readonly property int cols: width > 700 ? 4 : width > 480 ? 3 : 2
                                    Repeater {
                                        model: ShellState.themeOrder
                                        ThemeCard {
                                            required property string modelData
                                            themeId: modelData
                                            width: themeFlow.cardW
                                            selected: ShellState.theme === modelData
                                            onClicked: ShellState.setTheme(modelData)
                                        }
                                    }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                Layout.leftMargin: 8
                                text: I18n.t("Muda a ilha, os menus, os apps do Orbe, o terminal e os apps GTK/Qt. A cor de destaque volta à do tema; dá para trocá-la depois no painel de estilo.")
                                color: ShellState.textDim
                                wrapMode: Text.WordWrap
                                font.family: app.font; font.pixelSize: 12
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: autoRow.implicitHeight + 28
                                radius: ShellState.rMd
                                color: ShellState.s1
                                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                                SetSwitch {
                                    id: autoRow
                                    x: 20; y: 14; width: parent.width - 40
                                    label: I18n.t("Claro de dia, escuro à noite")
                                    sub: I18n.t("Troca sozinho no nascer e no pôr do sol, para o tema da mesma família (Catppuccin ↔ Latte, Rosé Pine ↔ Dawn, Gruvbox ↔ Light; os outros ↔ Papel)")
                                    on: ShellState.autoLight
                                    onToggled: ShellState.setAutoLight(!ShellState.autoLight)
                                }
                            }
                            Text {
                                visible: ShellState.autoLight
                                Layout.leftMargin: 8
                                text: ShellState.sunText()
                                color: ShellState.textDim
                                font.family: app.font; font.pixelSize: 12
                            }

                            // Barra: ilha com bolinhas separadas ou tudo numa pill só
                            Text {
                                Layout.topMargin: 12; Layout.leftMargin: 8
                                text: I18n.t("Barra")
                                color: ShellState.textDim; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: barCol.implicitHeight + 28
                                radius: ShellState.rMd
                                color: ShellState.s1
                                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                                ColumnLayout {
                                    id: barCol
                                    y: 14; width: parent.width
                                    spacing: 4
                                    SetChoice {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        Layout.leftMargin: 20; Layout.rightMargin: 20
                                        model: [["island", I18n.t("A · Ilha de vidro")], ["pill", I18n.t("B · Barra completa")]]
                                        value: ShellState.barLayout
                                        // O visual troca a barra e a dock juntas (posição e tamanho da dock continuam)
                                        onPicked: v => { ShellState.setBarLayout(v); DockState.set("style", v === "pill" ? "none" : "glass") }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 20; Layout.rightMargin: 20
                                        text: ShellState.barLayout === "pill"
                                            ? I18n.t("Barra de ponta a ponta: áreas de trabalho e app à esquerda, hora no meio, player e status à direita. Dock sem fundo, só os ícones.")
                                            : I18n.t("A ilha no meio, com o player e o status em bolinhas ao lado. Dock numa prateleira de vidro.")
                                        color: ShellState.textDim; wrapMode: Text.WordWrap
                                        font.family: app.font; font.pixelSize: 12
                                    }
                                }
                            }

                            // Launcher: o que o Super+Espaço abre
                            Text {
                                Layout.topMargin: 12; Layout.leftMargin: 8
                                text: I18n.t("Launcher")
                                color: ShellState.textDim; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: lnCol.implicitHeight + 28
                                radius: ShellState.rMd
                                color: ShellState.s1
                                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                                ColumnLayout {
                                    id: lnCol
                                    y: 14; width: parent.width
                                    spacing: 4
                                    SetChoice {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        Layout.leftMargin: 20; Layout.rightMargin: 20
                                        model: [["classic", I18n.t("Clássico")], ["spotlight", "Spotlight"], ["launchpad", "Launchpad"], ["vicinae", "Vicinae"]]
                                        value: ShellState.launcherStyle
                                        onPicked: v => ShellState.setLauncherStyle(v)
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 20; Layout.rightMargin: 20
                                        text: ({
                                            classic: I18n.t("A busca sai da ilha, com os apps mais usados em grade."),
                                            spotlight: I18n.t("Busca maior saindo da ilha: resultados à esquerda e uma prévia com as ações à direita."),
                                            launchpad: I18n.t("Todos os apps em tela cheia sobre o fundo desfocado. Começou a digitar, vira o Spotlight."),
                                            vicinae: I18n.t("Programa à parte, no estilo Raycast, com extensões da loja do Raycast. Não segue as cores do Orbe e fica em inglês.")
                                        })[ShellState.launcherStyle] ?? ""
                                        color: ShellState.textDim; wrapMode: Text.WordWrap
                                        font.family: app.font; font.pixelSize: 12
                                    }
                                }
                            }

                            // Vidro: estilo dos painéis e quanto o vidro é transparente ou fosco
                            Text {
                                Layout.topMargin: 12; Layout.leftMargin: 8
                                text: I18n.t("Vidro")
                                color: ShellState.textDim; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: glassCol.implicitHeight + 28
                                radius: ShellState.rMd
                                color: ShellState.s1
                                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                                ColumnLayout {
                                    id: glassCol
                                    y: 14; width: parent.width
                                    spacing: 4
                                    Text {
                                        Layout.leftMargin: 20
                                        text: I18n.t("Estilo da ilha e dos menus")
                                        color: ShellState.fg; font.family: app.font; font.pixelSize: 14
                                    }
                                    SetChoice {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        Layout.leftMargin: 20; Layout.rightMargin: 20; Layout.bottomMargin: 4
                                        model: Object.keys(ShellState.styles).map(k => [k, ShellState.styles[k].name])
                                        value: ShellState.style
                                        onPicked: v => ShellState.setStyle(v)
                                    }
                                    OptionRow {
                                        Layout.fillWidth: true
                                        visible: ShellState.style === "glass"
                                        app: glassApi
                                        opt: ({ key: "orbe:glass", label: I18n.t("Transparente ↔ fosco"), type: "float", min: 0.32, max: 0.9, step: 0.01,
                                                value: ShellState.glassAlpha, custom: Math.abs(ShellState.glassAlpha - 0.40) > 0.001 })
                                    }
                                    OptionRow {
                                        Layout.fillWidth: true
                                        visible: ShellState.style === "glass" && opt.key !== undefined
                                        app: app
                                        opt: Object.assign({ type: "int", value: 0, custom: false }, app.optionByKey("decoration:blur:size"), { label: I18n.t("Desfoque") })
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 20; Layout.rightMargin: 20
                                        visible: ShellState.style !== "glass"
                                        text: I18n.t("Escolha Vidro para ajustar a transparência e o desfoque.")
                                        color: ShellState.textDim; wrapMode: Text.WordWrap
                                        font.family: app.font; font.pixelSize: 12
                                    }
                                }
                                // O controle de transparência fala com o ShellState, não com o Hyprland
                                QtObject {
                                    id: glassApi
                                    readonly property string font: app.font
                                    readonly property string iconFont: app.iconFont
                                    function fmt(o, v) { return Math.round(v * 100) + "%" }
                                    function setOption(o, v) { ShellState.setGlassAlpha(v) }
                                    function resetOption(k) { ShellState.setGlassAlpha(0.40) }
                                    function choiceLabel(o) { return "" }
                                }
                            }
                        }

                        // Páginas de opções (grupos em cartões)
                        Repeater {
                            model: app.query ? [] : (app.sections.find(s => s.id === app.page)?.groups ?? [])
                            OptionGroup {
                                required property var modelData
                                title: modelData.title
                                options: modelData.options
                            }
                        }

                        // Busca: páginas que combinam (ir direto) e as opções
                        NavList {
                            app: appRef
                            pages: app.query ? app.pageResults : []
                        }
                        OptionGroup {
                            visible: app.query !== "" && (app.searchResults.length > 0 || app.pageResults.length === 0)
                            title: app.searchResults.length ? "" : I18n.t("Nada encontrado")
                            options: app.searchResults
                            showPath: true
                        }

                        // Leitura (na Aparência): tamanho da interface e contraste
                        ColumnLayout {
                            visible: !app.query && app.page === "look"
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                Layout.leftMargin: 8
                                text: I18n.t("Leitura")
                                color: ShellState.textDim
                                font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: readCol.implicitHeight + 28
                                radius: ShellState.rMd
                                color: ShellState.s1
                                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                                ColumnLayout {
                                    id: readCol
                                    x: 20; y: 14
                                    width: parent.width - 40
                                    spacing: 12
                                    Text { text: I18n.t("Tamanho da interface"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Repeater {
                                            model: [
                                                { v: 0.9, name: I18n.t("Menor") },
                                                { v: 1.0, name: I18n.t("Padrão") },
                                                { v: 1.15, name: I18n.t("Maior") },
                                                { v: 1.3, name: I18n.t("Muito maior") }
                                            ]
                                            Rectangle {
                                                required property var modelData
                                                readonly property bool sel: Math.abs(modelData.v - ShellState.uiScale) < 0.01
                                                width: usText.implicitWidth + 28; height: 34; radius: 17
                                                color: sel ? ShellState.accent : usArea.containsMouse ? ShellState.s3 : ShellState.s2
                                                Text {
                                                    id: usText
                                                    anchors.centerIn: parent
                                                    text: parent.modelData.name
                                                    color: parent.sel ? ShellState.onAccent : ShellState.fg
                                                    font.family: app.font; font.pixelSize: 12; font.bold: parent.sel
                                                }
                                                MouseArea {
                                                    id: usArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: ShellState.setUiScale(parent.modelData.v)
                                                }
                                            }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: I18n.t("A ilha, os menus e os apps do Orbe. A interface reinicia ao trocar.")
                                        color: ShellState.textDim
                                        wrapMode: Text.WordWrap
                                        font.family: app.font; font.pixelSize: 12
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text { text: I18n.t("Mais contraste"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t("Legendas e textos cinza ficam mais claros")
                                                color: ShellState.textDim
                                                wrapMode: Text.WordWrap
                                                font.family: app.font; font.pixelSize: 12
                                            }
                                        }
                                        Rectangle {
                                            implicitWidth: 42; implicitHeight: 24; radius: 12
                                            color: ShellState.contrast ? ShellState.accent : ShellState.s4
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                            Rectangle {
                                                width: 20; height: 20; radius: 10
                                                y: 3; x: ShellState.contrast ? parent.width - width - 2 : 2
                                                color: ShellState.contrast ? ShellState.onAccent : ShellState.fg
                                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ShellState.setContrast(!ShellState.contrast)
                                            }
                                        }
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text { text: I18n.t("Dock no monitor externo"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t("Barra de apps no lado esquerdo do monitor externo. Escolha os apps em Aparência › Dock.")
                                                color: ShellState.textDim
                                                wrapMode: Text.WordWrap
                                                font.family: app.font; font.pixelSize: 12
                                            }
                                        }
                                        Rectangle {
                                            implicitWidth: 42; implicitHeight: 24; radius: 12
                                            color: ShellState.dock ? ShellState.accent : ShellState.s4
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                            Rectangle {
                                                width: 20; height: 20; radius: 10
                                                y: 3; x: ShellState.dock ? parent.width - width - 2 : 2
                                                color: ShellState.dock ? ShellState.onAccent : ShellState.fg
                                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ShellState.setDock(!ShellState.dock)
                                            }
                                        }
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text { text: I18n.t("Widgets na área de trabalho"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t("Relógio, música, próximos compromissos e tarefas, quando a área de trabalho está vazia. Clique direito num widget para mover")
                                                color: ShellState.textDim
                                                wrapMode: Text.WordWrap
                                                font.family: app.font; font.pixelSize: 12
                                            }
                                        }
                                        // Modo edição: mover, redimensionar e esconder (today/Widgets.qml)
                                        Rectangle {
                                            visible: ShellState.widgets
                                            implicitWidth: editT.implicitWidth + 24; implicitHeight: 30; radius: 15
                                            color: editA.containsMouse ? ShellState.s3 : ShellState.s2
                                            Text { id: editT; anchors.centerIn: parent; text: I18n.t("Editar"); color: ShellState.fg; font.family: app.font; font.pixelSize: 13 }
                                            MouseArea { id: editA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["qs", "ipc", "call", "widgets", "edit"]) }
                                        }
                                        Rectangle {
                                            implicitWidth: 42; implicitHeight: 24; radius: 12
                                            color: ShellState.widgets ? ShellState.accent : ShellState.s4
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                            Rectangle {
                                                width: 20; height: 20; radius: 10
                                                y: 3; x: ShellState.widgets ? parent.width - width - 2 : 2
                                                color: ShellState.widgets ? ShellState.onAccent : ShellState.fg
                                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ShellState.setWidgets(!ShellState.widgets)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Cursor (na Aparência)
                        ColumnLayout {
                            visible: !app.query && app.page === "look"
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                Layout.leftMargin: 8
                                text: "Cursor"
                                color: ShellState.textDim
                                font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: curCol.implicitHeight + 28
                                radius: ShellState.rMd
                                color: ShellState.s1
                                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                                ColumnLayout {
                                    id: curCol
                                    x: 20; y: 14
                                    width: parent.width - 40
                                    spacing: 12
                                    Text { text: I18n.t("Tema"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: I18n.t("Passe o mouse num tema para ver a animação de “carregando”.")
                                        color: ShellState.textFaint; font.family: app.font; font.pixelSize: 12
                                    }
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Repeater {
                                            model: app.cursorInfo.themes
                                            Rectangle {
                                                id: cuCard
                                                required property string modelData
                                                readonly property var inf: app.cursorInfo.info?.[modelData] ?? ({})
                                                readonly property bool sel: modelData === app.cursorInfo.current
                                                width: 150; height: 100; radius: 16
                                                color: sel ? ShellState.accent : ctArea.containsMouse ? ShellState.s3 : ShellState.s2
                                                Row {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 12
                                                    spacing: 18
                                                    Item {
                                                        width: 40; height: 40
                                                        AnimatedImage {
                                                            anchors.fill: parent
                                                            visible: !!cuCard.inf.ptrAnim
                                                            source: cuCard.inf.ptrAnim ? "file://" + cuCard.inf.ptr : ""
                                                            fillMode: Image.PreserveAspectFit
                                                            playing: visible
                                                        }
                                                        Image {
                                                            anchors.fill: parent
                                                            visible: !cuCard.inf.ptrAnim && !!cuCard.inf.ptr
                                                            source: !cuCard.inf.ptrAnim && cuCard.inf.ptr ? "file://" + cuCard.inf.ptr : ""
                                                            fillMode: Image.PreserveAspectFit
                                                            smooth: true; asynchronous: true
                                                        }
                                                    }
                                                    Item {
                                                        width: 40; height: 40
                                                        AnimatedImage {
                                                            anchors.fill: parent
                                                            visible: !!cuCard.inf.waitAnim
                                                            source: cuCard.inf.waitAnim ? "file://" + cuCard.inf.wait : ""
                                                            fillMode: Image.PreserveAspectFit
                                                            // Toca só no cartão apontado ou no escolhido (são dezenas)
                                                            playing: ctArea.containsMouse || cuCard.sel
                                                        }
                                                        Image {
                                                            anchors.fill: parent
                                                            visible: !cuCard.inf.waitAnim && !!cuCard.inf.wait
                                                            source: !cuCard.inf.waitAnim && cuCard.inf.wait ? "file://" + cuCard.inf.wait : ""
                                                            fillMode: Image.PreserveAspectFit
                                                            smooth: true; asynchronous: true
                                                        }
                                                    }
                                                }
                                                Rectangle {
                                                    visible: !!cuCard.inf.ptrAnim
                                                    anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 6
                                                    width: animT.implicitWidth + 12; height: 18; radius: 9
                                                    color: cuCard.sel ? Qt.alpha(ShellState.onAccent, 0.2) : ShellState.s4
                                                    Text { id: animT; anchors.centerIn: parent; text: I18n.t("animado"); color: cuCard.sel ? ShellState.onAccent : ShellState.fg; font.family: app.font; font.pixelSize: 10 }
                                                }
                                                Text {
                                                    anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    width: parent.width - 16
                                                    height: 30
                                                    verticalAlignment: Text.AlignVCenter
                                                    horizontalAlignment: Text.AlignHCenter
                                                    wrapMode: Text.Wrap; maximumLineCount: 2
                                                    lineHeight: 0.95
                                                    elide: Text.ElideRight
                                                    text: cuCard.modelData.replace(/[-_]cursors?$/i, "").replace(/[-_]/g, " ")
                                                    color: cuCard.sel ? ShellState.onAccent : ShellState.fg
                                                    font.family: app.font; font.pixelSize: 11; font.bold: cuCard.sel
                                                }
                                                MouseArea {
                                                    id: ctArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: app.applyCursor(cuCard.modelData, app.cursorInfo.size)
                                                }
                                            }
                                        }
                                    }
                                    Text { text: I18n.t("Tamanho"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                    Row {
                                        spacing: 6
                                        Repeater {
                                            model: [16, 20, 24, 32, 40, 48]
                                            Rectangle {
                                                required property int modelData
                                                readonly property bool sel: modelData === app.cursorInfo.size
                                                width: 52; height: 34; radius: 17
                                                color: sel ? ShellState.accent : csArea.containsMouse ? ShellState.s3 : ShellState.s2
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: parent.modelData
                                                    color: parent.sel ? ShellState.onAccent : ShellState.fg
                                                    font.family: app.font; font.pixelSize: 12
                                                }
                                                MouseArea {
                                                    id: csArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: app.applyCursor(app.cursorInfo.current, parent.modelData)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Ícones (na Aparência)
                        ColumnLayout {
                            visible: !app.query && app.page === "look"
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                Layout.leftMargin: 8
                                text: I18n.t("Ícones")
                                color: ShellState.textDim
                                font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: icFlow.implicitHeight + 28
                                radius: ShellState.rMd
                                color: ShellState.s1
                                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                                Flow {
                                    id: icFlow
                                    x: 20; y: 14
                                    width: parent.width - 40
                                    spacing: 8
                                    Repeater {
                                        model: app.iconInfo.themes
                                        Rectangle {
                                            id: icCard
                                            required property var modelData
                                            readonly property bool sel: modelData.id === app.iconInfo.current
                                            width: 196; height: 78; radius: 16
                                            color: sel ? ShellState.accent : itArea.containsMouse ? ShellState.s3 : ShellState.s2
                                            Column {
                                                anchors.centerIn: parent
                                                spacing: 8
                                                Row {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    spacing: 6
                                                    Repeater {
                                                        model: icCard.modelData.preview
                                                        Image {
                                                            required property string modelData
                                                            source: "file://" + modelData
                                                            width: 26; height: 26
                                                            sourceSize.width: 52; sourceSize.height: 52
                                                            fillMode: Image.PreserveAspectFit
                                                            smooth: true; asynchronous: true
                                                        }
                                                    }
                                                }
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    width: 180
                                                    horizontalAlignment: Text.AlignHCenter
                                                    elide: Text.ElideRight
                                                    text: icCard.modelData.id === "MacTahoe-accent" ? I18n.t("Automático (cor de destaque)") : icCard.modelData.name
                                                    color: icCard.sel ? ShellState.onAccent : ShellState.fg
                                                    font.family: app.font; font.pixelSize: 12; font.bold: icCard.sel
                                                }
                                            }
                                            MouseArea {
                                                id: itArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: app.applyIcons(icCard.modelData.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Páginas especiais (carregadas ao abrir)
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "sound"
                            visible: active
                            sourceComponent: SoundPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "automations"
                            visible: active
                            sourceComponent: HooksPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "power"
                            visible: active
                            sourceComponent: PowerPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "account"
                            visible: active
                            sourceComponent: AccountPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "updates"
                            visible: active
                            sourceComponent: UpdatesPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "backup"
                            visible: active
                            sourceComponent: BackupPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "defaults"
                            visible: active
                            sourceComponent: DefaultsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "notifications"
                            visible: active
                            sourceComponent: NotificationsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "security"
                            visible: active
                            sourceComponent: SecurityPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "printers"
                            visible: active
                            sourceComponent: PrintersPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "lockscreen"
                            visible: active
                            sourceComponent: LockPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "monitors"
                            visible: active
                            sourceComponent: MonitorsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "connections"
                            visible: active
                            sourceComponent: ConnectionsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "fonts"
                            visible: active
                            sourceComponent: FontsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "apps"
                            visible: active
                            sourceComponent: AppsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "camera"
                            visible: active
                            sourceComponent: CameraPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "privacy"
                            visible: active
                            sourceComponent: PrivacyPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "snippets"
                            visible: active
                            sourceComponent: SnippetsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "machine"
                            visible: active
                            sourceComponent: MachinePage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "doctor"
                            visible: active
                            sourceComponent: DoctorPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "storage"
                            visible: active
                            sourceComponent: StoragePage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "language"
                            visible: active
                            sourceComponent: LanguagePage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "time"
                            visible: active
                            sourceComponent: TimePage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "screentime"
                            visible: active
                            sourceComponent: ScreenTimePage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "about"
                            visible: active
                            sourceComponent: AboutPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "dock"
                            visible: active
                            sourceComponent: DockPage { app: appRef }
                        }
                        Loader {
                            id: bindsLoader
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "binds"
                            visible: active
                            sourceComponent: BindsPage { app: appRef }
                        }
                    }
                }
            }

            // Aviso
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom; anchors.bottomMargin: 24
                visible: opacity > 0
                opacity: app.toast ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                width: Math.min(toastText.implicitWidth + 40, parent.width - 80); height: 44; radius: 22
                color: ShellState.s2
                Text {
                    id: toastText
                    anchors.centerIn: parent
                    width: parent.width - 40
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: app.toast
                    color: ShellState.fg
                    font.family: app.font; font.pixelSize: 13
                }
            }
        }
    }

    // Grupo de opções num cartão arredondado
    component OptionGroup: ColumnLayout {
        id: grp
        property string title
        property var options: []
        property bool showPath: false
        Layout.fillWidth: true
        spacing: 8
        Text {
            visible: grp.title !== ""
            Layout.leftMargin: 8
            text: grp.title
            color: ShellState.textDim
            font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
        }
        Rectangle {
            Layout.fillWidth: true
            visible: grp.options.length > 0
            implicitHeight: optCol.implicitHeight
            radius: ShellState.rMd
            color: ShellState.s1
            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
            Column {
                id: optCol
                width: parent.width
                Repeater {
                    model: grp.options
                    Column {
                        required property var modelData
                        required property int index
                        width: optCol.width
                        Rectangle {
                            visible: index > 0
                            x: 20; width: parent.width - 40; height: 1
                            color: Qt.alpha(ShellState.fg, 0.08)
                        }
                        Text {
                            visible: grp.showPath
                            x: 20; topPadding: 12
                            text: modelData.section + "  ›  " + modelData.group
                            color: ShellState.textFaint
                            font.family: app.font; font.pixelSize: 11
                        }
                        OptionRow {
                            width: parent.width
                            opt: modelData
                            app: appRef
                        }
                    }
                }
            }
        }
    }
}
