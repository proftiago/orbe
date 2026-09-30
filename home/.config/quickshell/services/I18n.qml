// Idioma da interface: segue o idioma do sistema (LANG). Os textos do código
// estão em português; em qualquer outro idioma usa as traduções em inglês de
// strings-en.json (a mesma lista é usada pelos scripts Python).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string lang: (Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "en").slice(0, 2)
    readonly property bool isPortuguese: lang === "pt"
    // Formatos de data/número do sistema
    readonly property var locale: Qt.locale()

    property var en: ({})
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/quickshell/services/strings-en.json"
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: { if (!isPortuguese) { try { en = JSON.parse(file.text()) } catch (e) {} } }

    function t(s) { return isPortuguese ? s : (en[s] ?? s) }
}
