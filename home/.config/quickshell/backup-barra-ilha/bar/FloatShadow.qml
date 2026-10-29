// Sombra de um objeto flutuando sob uma luz de verdade (ilha, bolinhas e
// painéis da barra). Três camadas, como na vida real:
//   contato  — escura, curta e nítida, colada embaixo (o que "segura" o objeto)
//   luz      — mais longa e suave, empurrada para longe da luz
//   ambiente — bem difusa em volta (a luz que vem de todo lado)
// A luz fica acima da tela e anda com o sol ao longo do dia (de manhã vem da
// esquerda, à tarde da direita; à noite, do meio e mais fraca): cada objeto
// projeta a sombra para longe dela, conforme onde ele está na tela.
// Mais alto (painel aberto, mouse em cima) = sombra mais longa, suave e clara.
import QtQuick
import QtQuick.Effects
import Quickshell
import "../services"

Item {
    id: fs
    required property Item target
    property real lift: 0                  // 0 = pousado (fechado) … 1 = no alto (painel aberto)
    property real screenWidth: 1920

    Behavior on lift { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

    // Posição da luz (fração da largura da tela) e força, pelo horário
    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property real hour: clock.hours + clock.minutes / 60
    readonly property bool day: hour >= 6 && hour < 18.5
    readonly property real lightX: day ? 0.15 + 0.7 * (hour - 6) / 12.5 : 0.5
    readonly property real strength: day ? 1 : 0.75

    // Deslocamento lateral: objeto à direita da luz -> sombra para a direita
    readonly property real side: ((target.x + target.width / 2) / screenWidth - lightX)
    readonly property real dx: Math.max(-14, Math.min(14, side * 22 * (1 + lift)))

    x: target.x; y: target.y
    width: target.width; height: target.height
    z: target.z - 1
    visible: target.visible
    opacity: target.opacity * strength
    // Acompanha o "pulo" do hover (mesma escala e origem do objeto)
    scale: target.scale
    transformOrigin: Item.Top
    readonly property real r: target.radius ?? height / 2

    // Ambiente
    RectangularShadow {
        anchors.fill: parent
        radius: fs.r
        offset.x: fs.dx * 0.3
        offset.y: 4 + 6 * fs.lift
        blur: 26 + 18 * fs.lift
        spread: -4
        color: Qt.rgba(0, 0, 0, 0.16 + 0.06 * fs.lift)
    }
    // Luz principal
    RectangularShadow {
        anchors.fill: parent
        radius: fs.r
        offset.x: fs.dx
        offset.y: 7 + 9 * fs.lift
        blur: 12 + 12 * fs.lift
        spread: -3 - 2 * fs.lift
        color: Qt.rgba(0, 0, 0, 0.34 - 0.08 * fs.lift)
    }
    // Contato (some aos poucos quando o objeto sobe)
    RectangularShadow {
        anchors.fill: parent
        radius: fs.r
        offset.x: fs.dx * 0.12
        offset.y: 1.5
        blur: 3
        spread: -1
        color: Qt.rgba(0, 0, 0, 0.5 * (1 - 0.6 * fs.lift))
    }
}
