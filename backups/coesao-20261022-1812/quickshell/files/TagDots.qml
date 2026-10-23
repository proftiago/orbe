// Bolinhas das etiquetas de um arquivo (como no Finder), sobrepostas de leve
import QtQuick

Row {
    id: dots
    property var tags: []
    property int size: 9
    property color ring: "#000000"          // contorno para separar as bolinhas
    spacing: -size / 3
    visible: tags.length > 0

    // Cores das etiquetas (mesmas do menu de contexto e da barra lateral)
    readonly property var palette: ({
        red: "#ff453a", orange: "#ff9f0a", yellow: "#ffd60a", green: "#30d158",
        blue: "#0a84ff", purple: "#bf5af2", gray: "#8e8e93"
    })

    Repeater {
        model: dots.tags
        Rectangle {
            required property string modelData
            width: dots.size; height: dots.size; radius: dots.size / 2
            color: dots.palette[modelData] ?? "#8e8e93"
            border.width: 1.5
            border.color: dots.ring
        }
    }
}
