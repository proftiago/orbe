// Um widget solto na tela: posição salva (ou coluna automática),
// arrastar/redimensionar/esconder no modo edição
import QtQuick
import QtQuick.Layouts
import "../services"

Item {
    id: mv
    required property string wid
    required property var ctl          // today/Widgets.qml (layout, modo edição)
    required property var win          // a janela da tela (posição em fração dela)
    property bool has: true             // tem o que mostrar (jogo, tarefas, música…)
    // Visuais à escolha (ex.: relógio): [{ id, name }]; no modo edição aparecem
    // setinhas embaixo do widget para trocar. Salvo em layout[wid].style
    property var styles: []
    readonly property string style: saved?.style ?? (styles[0]?.id ?? "")
    function cycleStyle(d) {
        const i = Math.max(0, styles.findIndex(s => s.id === style))
        ctl.patch(wid, { style: styles[(i + d + styles.length) % styles.length].id })
    }
    default property alias content: holder.data
    readonly property var saved: mv.ctl.layout[wid] ?? null
    readonly property bool placed: saved?.x !== undefined
    property bool dragging: false
    property real dragX: 0
    property real dragY: 0
    property real dragW: 0
    property bool resizing: false

    visible: !(saved?.hidden ?? false) && (has || mv.ctl.editing)
    width: resizing ? dragW : Math.max(mv.ctl.minW, Math.min(mv.ctl.maxW, saved?.w ?? mv.ctl.defaultW[wid]))
    height: has ? holder.implicitHeight : 64
    x: dragging ? dragX : placed ? Math.round(saved.x * mv.win.width) : 48
    y: dragging ? dragY : placed ? Math.round(saved.y * mv.win.height) : mv.win.autoY(wid)
    // Mola do shell ao reorganizar (entrar/sair da edição, restaurar); arrastando, segue o mouse
    Behavior on x { enabled: !mv.dragging; SpringAnimation { spring: ShellState.springOpen; damping: ShellState.dampOpen; epsilon: 0.25 } }
    Behavior on y { enabled: !mv.dragging; SpringAnimation { spring: ShellState.springOpen; damping: ShellState.dampOpen; epsilon: 0.25 } }
    Component.onCompleted: { const it = Object.assign({}, mv.win.items); it[wid] = mv; mv.win.items = it }

    ColumnLayout {
        id: holder
        width: parent.width
        visible: mv.has
    }
    // Sem conteúdo agora (ex.: nenhum jogo marcado): só um contorno no modo edição
    Text {
        visible: !mv.has
        anchors.centerIn: parent
        text: mv.ctl.names[mv.wid] + " · " + I18n.t("aparece quando tiver algo")
        color: "#b3ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12
    }

    // Clique direito: entra no modo edição
    MouseArea {
        anchors.fill: parent
        enabled: !mv.ctl.editing
        acceptedButtons: Qt.RightButton
        onClicked: mv.ctl.startEdit()
    }

    // ---- Modo edição ----
    Rectangle {
        visible: mv.ctl.editing
        anchors.fill: parent
        anchors.margins: -6
        radius: ShellState.rXl + 6
        color: mvArea.containsMouse || mv.dragging ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
        border.width: 2
        border.color: mv.dragging || mv.resizing ? ShellState.accent : Qt.rgba(1, 1, 1, 0.35)
    }
    MouseArea {
        id: mvArea
        visible: mv.ctl.editing
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: mv.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property real ox: 0
        property real oy: 0
        onPressed: m => {
            mv.win.boxItem.forceActiveFocus()
            const p = mapToItem(mv.win.boxItem, m.x, m.y)
            ox = p.x - mv.x; oy = p.y - mv.y
            mv.dragX = mv.x; mv.dragY = mv.y
            mv.dragging = true
        }
        onPositionChanged: m => {
            if (!mv.dragging) return
            const p = mapToItem(mv.win.boxItem, m.x, m.y)
            const s = mv.win.snap(p.x - ox, p.y - oy, mv.width, mv.height, m.modifiers & Qt.ShiftModifier)
            mv.dragX = s.x; mv.dragY = s.y
        }
        onReleased: {
            if (!mv.dragging) return
            mv.ctl.patch(mv.wid, { x: mv.dragX / mv.win.width, y: mv.dragY / mv.win.height })
            mv.dragging = false
            mv.win.guides(false, false)
        }
    }
    // Nome e olhinho (esconder)
    Rectangle {
        visible: mv.ctl.editing
        x: -6; y: -34
        width: nameRow.implicitWidth + 20; height: 26; radius: 13
        color: ShellState.panel
        border.width: 1; border.color: ShellState.s4
        Row {
            id: nameRow
            anchors.centerIn: parent
            spacing: 10
            Text { text: mv.ctl.names[mv.wid]; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
            Text {
                text: "󰈉"   // olho riscado: esconder
                color: hideA.containsMouse ? ShellState.red : ShellState.textDim
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
                MouseArea { id: hideA; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mv.ctl.patch(mv.wid, { hidden: true }) }
            }
        }
    }
    // Estilo (‹ nome ›), embaixo do widget
    Rectangle {
        visible: mv.ctl.editing && mv.styles.length > 1
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height + 14
        width: styleRow.implicitWidth + 10; height: 34; radius: 17
        color: ShellState.panel
        border.width: 1; border.color: ShellState.s4
        Row {
            id: styleRow
            anchors.centerIn: parent
            spacing: 6
            StyleArrow { dir: -1; target: mv; anchors.verticalCenter: parent.verticalCenter }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: mv.styles.find(s => s.id === mv.style)?.name ?? ""
                color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
            }
            StyleArrow { dir: 1; target: mv; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    // Canto: largura (o relógio cresce junto)
    Rectangle {
        visible: mv.ctl.editing
        width: 18; height: 18; radius: 9
        x: parent.width - 3; y: parent.height - 3
        color: rsA.containsMouse || mv.resizing ? ShellState.accent : ShellState.fg
        border.width: 2; border.color: "#80000000"
        MouseArea {
            id: rsA
            anchors.fill: parent; anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.SizeFDiagCursor
            property real sx: 0
            onPressed: m => { sx = mapToItem(mv.win.boxItem, m.x, m.y).x; mv.dragW = mv.width; mv.resizing = true }
            onPositionChanged: m => {
                if (!mv.resizing) return
                let nw = mv.width + (mapToItem(mv.win.boxItem, m.x, m.y).x - sx)
                sx = mapToItem(mv.win.boxItem, m.x, m.y).x
                nw = Math.max(mv.ctl.minW, Math.min(mv.ctl.maxW, nw))
                if (mv.ctl.grid && !(m.modifiers & Qt.ShiftModifier)) nw = Math.round(nw / mv.ctl.gridStep) * mv.ctl.gridStep
                mv.dragW = nw
            }
            onReleased: {
                if (!mv.resizing) return
                const p = mv.placed ? {} : { x: mv.x / mv.win.width, y: mv.y / mv.win.height }   // ao mexer, sai da coluna automática
                mv.ctl.patch(mv.wid, Object.assign(p, { w: mv.dragW }))
                mv.resizing = false
            }
        }
    }
}
