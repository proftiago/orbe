// Aparência da tela de bloqueio e da tela de login (Configurações › Tela de
// bloqueio): fonte, tamanho, espessura e posição do relógio, hora empilhada,
// data e os widgets. Usada por lock/LockClock.qml e lock/LockWidgets.qml; o
// hypr/scripts/greeter-sync leva as mesmas escolhas para a tela de login.
//   qs ipc call locklook set <chave> <valor JSON>   (ex.: set size 1.3)
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property var defaults: ({
        font: "",            // "" = fonte da interface
        size: 1.0,           // 0.6 a 1.6 (1 = 14% da altura da tela)
        weight: "light",     // light | regular | bold
        position: "auto",    // auto (segue o efeito profundidade) | top | middle | left
        stacked: false,      // horas em cima, minutos embaixo
        date: true,
        weather: true,
        event: true,
        battery: false,
        music: true,
        login: true,         // a tela de login copia tudo
        layout: "orb"        // orb (orbe de luz no centro) | classic (relógio grande e pílula de senha) | minimal
    })
    property var prefs: defaults

    readonly property string font: prefs.font || ShellState.uiFont
    readonly property real size: prefs.size
    readonly property int weight: prefs.weight === "bold" ? Font.Bold : prefs.weight === "regular" ? Font.Normal : Font.Light
    readonly property string position: prefs.position
    readonly property bool stacked: prefs.stacked
    readonly property bool left: prefs.position === "left"
    readonly property bool orb: (prefs.layout ?? "orb") === "orb"
    readonly property bool minimal: prefs.layout === "minimal"   // hora fina, senha numa linha (lock/LockMinimal.qml)

    // Fontes boas para relógio grande (as que estiverem instaladas)
    readonly property var clockFonts: ["Bebas Neue", "Anton", "Oswald", "Archivo Black", "Bungee", "Orbitron",
        "Space Grotesk", "Inter", "Montserrat", "Poppins", "Comfortaa", "Rubik", "Righteous", "Major Mono Display",
        "Playfair Display", "DM Serif Display", "Abril Fatface", "Pacifico", "Dancing Script"]
        .filter(f => Qt.fontFamilies().includes(f))

    // Altura do topo do relógio (fração da tela); depthY = a do efeito profundidade
    function clockY(depthY) {
        if (prefs.position === "auto") return depthY >= 0 ? depthY : 0.2
        return ({ top: 0.08, middle: 0.26, left: 0.14 })[prefs.position] ?? 0.2
    }

    function set(key, value) {
        const p = Object.assign({}, prefs)
        p[key] = value
        prefs = p
        file.setText(JSON.stringify(p))
        syncLater.restart()
    }
    function reset() { prefs = defaults; file.setText(JSON.stringify(defaults)); syncLater.restart() }

    FileView {
        id: file
        path: Quickshell.statePath("lock-look.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: { try { prefs = Object.assign({}, defaults, JSON.parse(file.text() || "{}")) } catch (e) {} }

    // Leva para a tela de login (cópia do wallpaper, fontes e escolhas)
    Timer {
        id: syncLater
        interval: 1500
        onTriggered: Quickshell.execDetached([Paths.lib + "/greeter-sync"])
    }

    IpcHandler {
        target: "locklook"
        function set(key: string, value: string): void { try { root.set(key, JSON.parse(value)) } catch (e) { root.set(key, value) } }
        function get(): string { return JSON.stringify(root.prefs) }
        function reset(): void { root.reset() }
    }
}
