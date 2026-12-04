// Campo para renomear no lugar (Enter, F2 ou clicar de novo no nome), como no
// Finder: já vem com o nome sem a extensão selecionado; Enter confirma, Esc
// desiste, clicar fora confirma.
import QtQuick
import "../services"

Rectangle {
    id: ir
    property var e
    property var fm
    property int pixelSize: 12
    property bool center: true
    property bool done: false
    color: Finder.light ? "white" : Finder.s1
    radius: 4
    border.width: 2; border.color: Finder.accent
    implicitHeight: input.contentHeight + 6
    z: 30

    TextInput {
        id: input
        anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: ir.center ? TextInput.AlignHCenter : TextInput.AlignLeft
        color: Finder.fg; selectionColor: Finder.accent; selectedTextColor: Finder.accentText
        font.family: ir.fm.font; font.pixelSize: ir.pixelSize
        clip: true
        selectByMouse: true
        Keys.onReturnPressed: ir.commit()
        Keys.onEnterPressed: ir.commit()
        Keys.onEscapePressed: { ir.done = true; ir.fm.renaming = ""; ir.fm.focusMain() }
        Keys.onTabPressed: ir.commit()
        onActiveFocusChanged: if (!activeFocus && !ir.done) ir.commit()
    }
    function commit() {
        if (done) return
        done = true
        fm.finishRename(e, input.text.trim())
    }
    Component.onCompleted: {
        const n = fm.label(e)
        input.text = n
        input.forceActiveFocus()
        const dot = e.dir ? -1 : n.lastIndexOf(".")
        input.select(0, dot > 0 ? dot : n.length)
    }
}
