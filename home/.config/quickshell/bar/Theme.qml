// Cores e fontes compartilhadas (Catppuccin Mocha)
pragma Singleton
import QtQuick
import Quickshell
import "../services"

Singleton {
    readonly property color bg:       "#cc1e1e2e"
    readonly property color surface:  "#313244"
    readonly property color overlay:  "#6c7086"
    readonly property color text:     "#cdd6f4"
    readonly property color accent:   "#89b4fa"
    readonly property color accent2:  "#cba6f7"
    readonly property color green:    "#a6e3a1"
    readonly property color yellow:   "#f9e2af"
    readonly property color red:      "#f38ba8"

    readonly property string font:    ShellState.uiFont
    readonly property int fontSize:   13
    readonly property int height:     34
    readonly property int radius:     ShellState.rSm
    readonly property int margin:     8
}
