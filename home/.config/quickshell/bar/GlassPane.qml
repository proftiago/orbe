// Vidro "Liquid Glass" (estilo macOS): o fundo atrás bem desfocado, mais vivo
// e mais claro, com brilho na borda de cima, um aro fino de luz e sombra suave.
// backdrop: a imagem do fundo (no Launchpad, a foto da tela), alinhada à janela.
import QtQuick
import QtQuick.Effects

Item {
    id: gp
    property Item backdrop: null
    property point backdropOffset: Qt.point(0, 0)   // onde a janela começa dentro da foto (barra/dock reservam espaço)
    property real radius: 26
    property real frost: 0.08     // branco por cima (vidro mais leitoso)
    property real dim: 0          // escurece por baixo (para textos)

    RectangularShadow {
        anchors.fill: parent
        radius: gp.radius
        blur: 36; spread: 0
        offset.y: 10
        color: Qt.alpha("#000000", 0.32)
    }
    ShaderEffectSource {
        id: gsrc
        sourceItem: gp.backdrop
        sourceRect: Qt.rect(gp.x + gp.backdropOffset.x, gp.y + gp.backdropOffset.y, gp.width, gp.height)
        visible: false
    }
    Rectangle { id: gmask; anchors.fill: parent; radius: gp.radius; visible: false; layer.enabled: true }
    MultiEffect {
        anchors.fill: parent
        visible: !!gp.backdrop
        source: gsrc
        blurEnabled: true; blur: 1.0; blurMax: 64
        saturation: 0.6
        brightness: 0.1
        maskEnabled: true; maskSource: gmask
        autoPaddingEnabled: false
    }
    Rectangle { anchors.fill: parent; radius: gp.radius; color: Qt.alpha("#000000", gp.dim); visible: gp.dim > 0 }
    // Leitoso, mais claro em cima e na borda de baixo (a luz "dobra" no vidro)
    Rectangle {
        anchors.fill: parent; radius: gp.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha("#ffffff", gp.frost + 0.12) }
            GradientStop { position: 0.45; color: Qt.alpha("#ffffff", gp.frost) }
            GradientStop { position: 1.0; color: Qt.alpha("#ffffff", gp.frost + 0.05) }
        }
    }
    // Aro de luz
    Rectangle {
        anchors.fill: parent; radius: gp.radius
        color: "transparent"
        border.width: 1; border.color: Qt.alpha("#ffffff", 0.28)
    }
    // Brilho especular na borda de cima
    Rectangle {
        y: 1; height: 1
        x: gp.radius * 0.7; width: Math.max(0, gp.width - gp.radius * 1.4)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.alpha("#ffffff", 0) }
            GradientStop { position: 0.5; color: Qt.alpha("#ffffff", 0.75) }
            GradientStop { position: 1.0; color: Qt.alpha("#ffffff", 0) }
        }
    }
}
