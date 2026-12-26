import QtQuick
import QtQuick.Effects

Image {
    id: root

    required property string name
    required property color color

    source: Qt.resolvedUrl("../assets/icons/gray100/" + name + ".svg")
    sourceSize.width: width * 2
    sourceSize.height: height * 2
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true

    layer.enabled: true
    layer.smooth: true
    layer.effect: MultiEffect {
        brightness: (255 - 0xe3) / 255
        colorization: 1.0
        colorizationColor: root.color
    }
}
