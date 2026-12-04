// Cantos invertidos da lingueta (Bar.qml, barLayout "tab"): a aba "nasce" da
// borda da tela, como a de uma pasta. Dois quartos de círculo côncavos, um de
// cada lado do pai.
import QtQuick
import QtQuick.Shapes

Item {
    id: fl
    property color fill
    property real r: 10
    anchors.fill: parent
    Repeater {
        model: 2
        Shape {
            required property int index
            x: index === 0 ? -fl.r : fl.width
            width: fl.r; height: fl.r
            preferredRendererType: Shape.CurveRenderer
            transform: Scale { xScale: index === 0 ? 1 : -1; origin.x: fl.r / 2 }
            ShapePath {
                fillColor: fl.fill
                strokeWidth: -1
                strokeColor: "transparent"
                startX: 0; startY: 0
                PathLine { x: fl.r; y: 0 }
                PathLine { x: fl.r; y: fl.r }
                PathArc { x: 0; y: 0; radiusX: fl.r; radiusY: fl.r; direction: PathArc.Counterclockwise }
            }
        }
    }
}
