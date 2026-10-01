// Textos rápidos: na busca (SUPER + Espaço), ":" + o nome escreve o texto no
// app que estava aberto (":email" → o seu e-mail). Ficam em
// ~/.config/orbe/snippets.json e são editados em Configurações › Textos rápidos.
// No texto, {data} e {hora} viram a data e a hora do momento.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var list: []                 // [{ key, text }]
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/orbe/snippets.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.list = JSON.parse(text()) } catch (e) {} }
        onLoadFailed: root.list = root.defaults
    }
    readonly property var defaults: [
        { key: "data", text: "{data}" },
        { key: "hora", text: "{hora}" }
    ]
    function save(l) {
        list = l
        file.setText(JSON.stringify(l, null, 1))
    }
    function set(i, key, text) {
        const l = list.slice()
        const k = key.trim().replace(/^:+/, "").replace(/\s+/g, "")
        if (!k) return
        if (i < 0) l.push({ key: k, text: text })
        else l[i] = { key: k, text: text }
        save(l)
    }
    function remove(i) { const l = list.slice(); l.splice(i, 1); save(l) }

    function expand(t) {
        const now = new Date()
        return t.replace(/\{data\}/g, now.toLocaleDateString(I18n.locale, Locale.ShortFormat))
                .replace(/\{hora\}/g, now.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP"))
    }
    // Escreve no app em foco (depois que a busca fecha e o foco volta para ele)
    function type(s) {
        const t = expand(s.text)
        Quickshell.execDetached(["sh", "-c", 'sleep 0.35; wtype -- "$1"', "sh", t])
    }
}
