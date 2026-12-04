pragma Singleton
// Visual do Finder (macOS Tahoe) para o app Arquivos, independente do tema do
// Orbe: cores do sistema da Apple (azul de destaque, cinzas, separadores),
// fonte Inter (a mais parecida com a SF Pro) e ícones do tema MacTahoe
// (pastas azuis). Claro/escuro segue o Orbe.
import QtQuick
import Quickshell
import Quickshell.Io
import "../services"

Singleton {
    id: f
    readonly property bool light: ShellState.light
    readonly property string font: "Inter"
    // Liquid Glass: com o desfoque do Hyprland ligado, a janela fica translúcida
    // (o fundo aparece desfocado atrás da barra lateral e da barra de ferramentas)
    property bool glass: false
    Process {
        id: blurProc
        command: ["hyprctl", "getoption", "decoration:blur:enabled", "-j"]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { f.glass = JSON.parse(text).bool === true } catch (e) { f.glass = false } } }
    }
    Timer { interval: 20000; repeat: true; running: true; onTriggered: blurProc.running = true }
    // Cores das etiquetas: as 7 do Mac + as criadas pelo usuário (id "c:nome")
    readonly property var tagPalette: ({ red: "#ff453a", orange: "#ff9f0a", yellow: "#ffd60a", green: "#30d158",
                                         blue: "#0a84ff", purple: "#bf5af2", gray: "#8e8e93" })
    property var customTagColors: ({})
    function tagColor(t) { return tagPalette[t] ?? customTagColors[t] ?? "#8e8e93" }
    // Pastas personalizadas (cor e símbolo), vindas das preferências do app
    property var folderLooks: ({})
    readonly property var folderColors: ["blue", "red", "orange", "yellow", "green", "purple", "grey", "nord"]
    function folderIcon(path) {
        const c = folderLooks[path]?.color
        if (!c || c === "blue") return ""
        return "file:///usr/share/icons/MacTahoe-" + c + (light ? "" : "-dark") + "/places/scalable/folder.svg"
    }

    readonly property color accent: light ? "#007AFF" : "#0A84FF"
    readonly property color accentText: "#FFFFFF"
    readonly property color red: light ? "#FF3B30" : "#FF453A"
    readonly property color bg: light ? Qt.rgba(1, 1, 1, glass ? 0.82 : 1) : Qt.rgba(0.118, 0.118, 0.118, glass ? 0.78 : 1)
    readonly property color sidebar: light ? Qt.rgba(0.955, 0.955, 0.965, glass ? 0.55 : 1) : Qt.rgba(0.17, 0.17, 0.18, glass ? 0.5 : 1)
    readonly property color toolbar: light ? Qt.rgba(1, 1, 1, glass ? 0.5 : 0.92) : Qt.rgba(0.16, 0.16, 0.17, glass ? 0.45 : 0.92)
    readonly property color specular: light ? Qt.rgba(1, 1, 1, 0.9) : Qt.rgba(1, 1, 1, 0.14)
    readonly property color fg: light ? Qt.rgba(0, 0, 0, 0.88) : Qt.rgba(1, 1, 1, 0.92)
    readonly property color fgSoft: light ? Qt.rgba(0, 0, 0, 0.75) : Qt.rgba(1, 1, 1, 0.8)
    readonly property color text2: light ? Qt.rgba(0.235, 0.235, 0.263, 0.62) : Qt.rgba(0.92, 0.92, 0.96, 0.6)
    readonly property color text3: light ? Qt.rgba(0.235, 0.235, 0.263, 0.36) : Qt.rgba(0.92, 0.92, 0.96, 0.32)
    readonly property color sep: light ? Qt.rgba(0, 0, 0, 0.1) : Qt.rgba(1, 1, 1, 0.1)
    // Superfícies (menus, janelinhas, cartões)
    readonly property color s0: light ? "#F7F7F8" : "#232325"
    readonly property color s1: light ? "#F2F2F5" : "#2A2A2C"
    readonly property color s2: light ? "#E8E8ED" : "#323234"
    readonly property color s3: light ? "#DCDCE0" : "#3A3A3C"
    readonly property color s4: light ? "#D1D1D6" : "#48484A"
    readonly property color menuBg: light ? Qt.rgba(0.97, 0.97, 0.97, 0.98) : Qt.rgba(0.2, 0.2, 0.21, 0.98)
    readonly property color rowAlt: light ? Qt.rgba(0, 0, 0, 0.035) : Qt.rgba(1, 1, 1, 0.035)
    readonly property color sideSel: light ? Qt.rgba(0, 0, 0, 0.09) : Qt.rgba(1, 1, 1, 0.12)
    readonly property color iconSel: light ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.14)
    // Semáforo (fechar, minimizar, tela cheia)
    readonly property color tlRed: "#FF5F57"
    readonly property color tlYellow: "#FEBC2E"
    readonly property color tlGreen: "#28C840"

    // Ícones MacTahoe: índice nome → arquivo (files.py macicons gera)
    property var index: ({})
    readonly property var themeIdx: index[light ? "MacTahoe" : "MacTahoe-dark"] ?? {}
    FileView {
        id: idxFile
        path: Quickshell.env("HOME") + "/.cache/orbe/mactahoe-icons.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { f.index = JSON.parse(text()) } catch (e) {} }
        onLoadFailed: gen.running = true
    }
    Process { id: gen; command: ["python3", Paths.lib + "/files.py", "macicons"]; onExited: idxFile.reload() }
    readonly property var alias: ({ "inode-directory": "folder", "user-home": "user-home", "drive-harddisk": "drive-harddisk" })
    function icon(name, fallback) {
        const n = alias[name] ?? name
        const p = themeIdx[n] ?? (fallback ? themeIdx[fallback] : undefined)
        if (p) return "file://" + p
        return ShellState.icon(name, fallback)
    }
}
