// Onde o Orbe está. Serviço sem dependências (os outros serviços leem já ao
// carregar, antes do ShellState estar pronto).
//   lib   scripts do Orbe: na home (desenvolvimento) ou /usr/lib/orbe (pacote)
// O orbe-shell e o Hyprland exportam ORBE_LIB; sem ela, vale a pasta da home.
pragma Singleton
import QtQuick
import Quickshell

Singleton {
    readonly property string lib: Quickshell.env("ORBE_LIB") || (Quickshell.env("HOME") + "/.config/hypr/scripts")
    //   data  logo, sons, app Conversas, modelo de cartaz: na home ou /usr/share/orbe/data
    readonly property bool packaged: lib.startsWith("/usr/")
    readonly property string data: packaged ? "/usr/share/orbe/data" : Quickshell.env("HOME") + "/.local/share/orbe"
}
