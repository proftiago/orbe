// Apps da dock (dock/Dock.qml), escolhidos em Configurações › Aparência › Dock.
// Lista de ids de .desktop, na ordem da dock; fica em statePath("dock.json").
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property var defaults: ["files.desktop", "google-chrome.desktop", "kitty.desktop", "orbe-conversas.desktop",
                                     "orbe-music.desktop", "orbe-photos.desktop", "orbe-store.desktop", "hypr-settings.desktop"]
    property var pinned: defaults

    FileView {
        id: file
        path: Quickshell.statePath("dock.json")
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { const p = JSON.parse(text() || "null"); if (Array.isArray(p)) root.pinned = p.filter(x => typeof x === "string") } catch (e) {} }
    }
    function save(list) { pinned = list; file.setText(JSON.stringify(list)) }
    function has(id) { return pinned.includes(id) }
    function add(id) { if (!has(id)) save(pinned.concat([id])) }
    function remove(id) { save(pinned.filter(x => x !== id)) }
    function toggle(id) { has(id) ? remove(id) : add(id) }
    function move(id, delta) {
        const l = pinned.slice(), i = l.indexOf(id), j = i + delta
        if (i < 0 || j < 0 || j >= l.length) return
        l.splice(i, 1); l.splice(j, 0, id); save(l)
    }
    function reset() { save(defaults) }

    // ---------- Aparência e comportamento (Configurações › Aparência › Dock) ----------
    readonly property var cfgDefaults: ({
        position: "bottom",    // left | right | bottom (Tahoe: embaixo)
        size: 48,              // tamanho dos ícones (px) — o padrão do macOS
        spacing: 2,            // espaço entre os ícones
        margin: 6,             // distância da borda da tela
        autohide: false,       // esconde e aparece ao encostar o mouse na borda
        magnify: false,        // ícone cresce ao passar o mouse
        magnifyScale: 1.4,
        showRunning: true,     // mostra também os apps abertos que não estão na dock
        indicators: true,      // pontinho nos apps abertos
        labels: true,          // nome ao passar o mouse
        style: "glass",        // glass | solid | none
        screens: "external",   // external | all
        launcher: false,       // botão de apps (Launchpad) no começo
        trash: true,           // Lixeira no fim (depois de um separador)
        hideFullscreen: true   // some com app em tela cheia
    })
    property var cfg: cfgDefaults
    FileView {
        id: cfgFile
        path: Quickshell.statePath("dock-config.json")
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.cfg = Object.assign({}, root.cfgDefaults, JSON.parse(text() || "{}")) } catch (e) {} }
    }
    function set(k, v) { const c = Object.assign({}, cfg); c[k] = v; cfg = c; cfgFile.setText(JSON.stringify(c)) }
    function resetCfg() { cfg = cfgDefaults; cfgFile.setText(JSON.stringify(cfgDefaults)) }
}
