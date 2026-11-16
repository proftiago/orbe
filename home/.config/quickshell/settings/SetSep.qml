// Linha fina entre itens de um grupo (como os separadores do macOS)
import QtQuick
import QtQuick.Layouts
import "../services"

Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.alpha(ShellState.fg, 0.08) }
