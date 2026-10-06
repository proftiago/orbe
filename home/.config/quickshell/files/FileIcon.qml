// Ícone de um arquivo: foto (a própria imagem), miniatura gerada (vídeo, PDF,
// documento) ou o ícone do tipo no tema. Pastas usam o ícone de pasta.
import QtQuick
import Quickshell
import "../services"

Item {
    id: root
    property var e                       // entrada vinda do files.py
    property int size: 64
    property bool rounded: true          // fotos/miniaturas com cantos arredondados
    implicitWidth: size
    implicitHeight: size

    readonly property string picture: !e ? ""
        : e.image && e.path.startsWith("/") ? "file://" + e.path
        : e.thumb ? "file://" + e.thumb : ""
    readonly property string iconName: {
        if (!e) return "text-x-generic"
        for (const n of (e.icon ?? [])) if (n && !n.endsWith("-symbolic")) return n
        return e.dir ? "folder" : "text-x-generic"
    }

    Image {
        id: pic
        anchors.fill: parent
        visible: root.picture !== "" && status === Image.Ready
        source: root.picture
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: true
    }
    // Moldura arredondada por cima da foto (leve, sem máscara)
    Rectangle {
        visible: pic.visible && root.rounded
        anchors.centerIn: parent
        width: pic.paintedWidth + 2; height: pic.paintedHeight + 2
        radius: Math.min(10, root.size / 8)
        color: "transparent"
        border.width: 1
        border.color: ShellState.s4
    }
    Image {
        id: themed
        anchors.fill: parent
        visible: !pic.visible
        // Pastas: o SVG recolorido do tema (o cache de ícones do Qt não percebe a troca)
        property bool own: root.e?.dir ?? false
        source: own ? "file://" + Quickshell.env("HOME") + "/.local/share/icons/MacTahoe-accent/places/scalable/"
                      + root.iconName + ".svg?" + ShellState.iconRev
                    : Quickshell.iconPath(root.iconName, root.e?.dir ? "folder" : "text-x-generic")
        onStatusChanged: if (status === Image.Error && own) own = false
        Connections { target: ShellState; function onIconRevChanged() { themed.own = root.e?.dir ?? false } }
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
    }
    // Atalho (link simbólico)
    Rectangle {
        visible: root.e?.link ?? false
        anchors.left: parent.left; anchors.bottom: parent.bottom
        width: Math.max(12, root.size / 4); height: width; radius: width / 2
        color: ShellState.bg
        Text { anchors.centerIn: parent; text: "↗"; color: ShellState.fg; font.pixelSize: parent.width * 0.7 }
    }
}
