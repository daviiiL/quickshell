pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    required property string text
    property string variant: "default"
    property bool acronym: false

    readonly property color textColor: {
        switch (root.variant) {
        case "live": return Colors.live;
        case "warn": return Colors.warning;
        case "err":  return Colors.error;
        default:     return Colors.inkDim;
        }
    }
    readonly property color outlineColor: {
        switch (root.variant) {
        case "live": return Qt.alpha(Colors.live, 0.45);
        case "warn": return Qt.alpha(Colors.warning, 0.45);
        case "err":  return Qt.alpha(Colors.error, 0.45);
        default:     return Colors.hairHot;
        }
    }

    implicitWidth: label.implicitWidth + 16
    implicitHeight: label.implicitHeight + 4
    Layout.minimumWidth: root.implicitWidth
    radius: 3
    color: "transparent"
    border.width: 1
    border.color: root.outlineColor

    StyledText {
        id: label
        anchors.centerIn: parent
        role: "label"
        caps: root.acronym
        text: root.text
        color: root.textColor
    }
}
