// Idioma da interface. Os textos do código estão em português; em qualquer outro
// idioma usa as traduções em inglês de strings-en.json (a mesma lista é usada
// pelos scripts Python). Vale a escolha do Orbe (~/.config/orbe/lang: "pt" ou
// "en", gravada por setLang e lida também pelos scripts); sem ela, o idioma do
// sistema (LANG). Trocar a escolha muda a interface na hora.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string sysLang: (Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "en").slice(0, 2)
    property string pref: ""
    readonly property string lang: pref || sysLang
    readonly property bool isPortuguese: lang === "pt"
    // Formatos de data/número do sistema
    readonly property var locale: Qt.locale()

    property var en: ({})
    FileView {
        id: file
        path: Quickshell.shellPath("services/strings-en.json")
        blockLoading: true
        printErrors: false
    }
    readonly property string prefPath: Quickshell.env("HOME") + "/.config/orbe/lang"
    FileView {
        id: prefFile
        path: root.prefPath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.pref = root.clean(text())
        onLoadFailed: root.pref = ""
    }
    function clean(s) { s = (s ?? "").trim(); return s === "pt" || s === "en" ? s : "" }
    function loadEn() { if (!isPortuguese && Object.keys(en).length === 0) { try { en = JSON.parse(file.text()) } catch (e) {} } }
    onIsPortugueseChanged: loadEn()
    Component.onCompleted: { pref = clean(prefFile.text()); loadEn() }

    // Troca o idioma do Orbe na hora ("pt" ou "en") e guarda a escolha
    function setLang(code) {
        if (code !== "pt" && code !== "en") return
        pref = code
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "$2" > "$1"', "sh", prefPath, code])
    }

    function t(s) { return isPortuguese ? s : (en[s] ?? s) }
}
