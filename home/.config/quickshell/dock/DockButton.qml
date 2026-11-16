// Botão fixo da dock (apps, Lixeira, adicionar): quadrado arredondado com símbolo
import QtQuick
import "../services"

Item {
    id: db
    property string glyph
    property string icon: ""             // ícone do tema (ex.: a Lixeira, como no macOS)
    property string name
    property int size: 42
    signal clicked()
    width: size + 10; height: size + 10
    Image {
        visible: db.icon !== ""
        anchors.centerIn: parent
        width: db.size; height: db.size
        sourceSize: Qt.size(db.size * 2, db.size * 2)
        source: db.icon !== "" ? ShellState.icon(db.icon, "user-trash") : ""
        scale: dbA.pressed ? 0.9 : 1
    }
    Rectangle {
        visible: db.icon === ""
        anchors.centerIn: parent
        width: db.size; height: db.size; radius: db.size * 0.26
        color: dbA.containsMouse ? Qt.alpha(ShellState.fg, 0.16) : Qt.alpha(ShellState.fg, 0.08)
        Text { anchors.centerIn: parent; text: db.glyph; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: db.size * 0.5 }
    }
    MouseArea { id: dbA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: db.clicked() }
}
