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
    property bool preview: true          // Opções de Visualização › Mostrar prévia do ícone
    implicitWidth: size
    implicitHeight: size

    readonly property string picture: !e || !preview ? ""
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
        border.color: Finder.s4
    }
    Image {
        id: themed
        anchors.fill: parent
        visible: !pic.visible
        source: (root.e?.dir ? Finder.folderIcon(root.e.path) : "") || Finder.icon(root.iconName, root.e?.dir ? "folder" : "text-x-generic")
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
    }
    // Símbolo da pasta personalizada (emoji ou ícone), no meio da pasta, como no macOS 26
    Text {
        readonly property string sym: root.e?.dir ? (Finder.folderLooks[root.e.path]?.symbol ?? "") : ""
        visible: sym !== "" && !pic.visible
        anchors.centerIn: parent; anchors.verticalCenterOffset: root.size * 0.07
        text: sym
        font.pixelSize: Math.max(8, root.size * 0.34)
        color: Qt.rgba(0.1, 0.35, 0.65, 0.75)
    }
    // Atalho (link simbólico)
    Rectangle {
        visible: root.e?.link ?? false
        anchors.left: parent.left; anchors.bottom: parent.bottom
        width: Math.max(12, root.size / 4); height: width; radius: width / 2
        color: Finder.bg
        Text { anchors.centerIn: parent; text: "↗"; color: Finder.fg; font.pixelSize: parent.width * 0.7 }
    }
}
