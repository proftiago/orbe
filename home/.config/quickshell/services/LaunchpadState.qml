// Launchpad (Aparência › Launcher › Launchpad): os apps em tela cheia.
// A ilha pede para abrir; a janela (bar/LaunchpadWindow.qml) mostra.
pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property bool open: false
    property var screen: null
    function toggle(scr) { if (open) open = false; else { screen = scr; open = true } }
    // Spotlight (Aparência › Launcher › Spotlight): barra flutuando no meio da tela
    property bool spotOpen: false
    function toggleSpot(scr) { if (spotOpen) spotOpen = false; else { screen = scr; spotOpen = true } }
}
