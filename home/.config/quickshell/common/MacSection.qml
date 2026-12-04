// Título de grupo da barra lateral (pequeno, cinza, como no macOS)
import QtQuick
import QtQuick.Layouts
import "../services"

Text {
    Layout.fillWidth: true
    Layout.topMargin: 12
    Layout.bottomMargin: 3
    leftPadding: 8
    elide: Text.ElideRight
    color: ShellState.textFaint
    font.family: ShellState.uiFont; font.pixelSize: 12; font.weight: Font.DemiBold
}
