import QtQuick
import qs.common
import qs.services
import qs.widgets

Item {
    id: disclosure
    required property real heightLimit
    required property bool expanded
    required property string message
    property bool live: false
    property bool available: true
    readonly property bool animate: available && !Power.savingPower
    property real reveal: 0
    onAnimateChanged: if (!animate && animation.running) animation.complete()
    NumberAnimation {
        id: animation
        target: disclosure
        property: "reveal"
        duration: 140
        easing.type: Easing.InOutQuad
    }
    Component.onCompleted: {
        animation.stop();
        reveal = expanded ? 1 : 0;
    }
    onAvailableChanged: if (!available) {
        animation.stop();
        reveal = 0;
    }
    onExpandedChanged: {
        animation.stop();
        if (expanded) {
            viewport.cancelFlick();
            viewport.follow = live;
            viewport.contentY = 0;
            viewport.pin();
        }
        animation.to = expanded ? 1 : 0;
        if (!animate) reveal = animation.to;
        else animation.start();
    }
    width: parent.width
    y: 24 + 4 * reveal
    height: reveal * Math.min(heightLimit, viewport.contentHeight)
    visible: available && (expanded || reveal > 0)

    MouseArea {
        anchors.fill: viewport
        enabled: viewport.contentHeight > viewport.height
        acceptedButtons: Qt.NoButton
        onWheel: event => event.accepted = !!(event.angleDelta.y || event.pixelDelta.y)
    }
    Flickable {
        id: viewport
        objectName: disclosure.live ? "thinkingViewport" : "thoughtViewport"
        anchors.fill: parent
        clip: true
        contentHeight: body.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height && !animation.running
        property bool follow: disclosure.live
        onContentYChanged: if (moving && disclosure.live) follow = atYEnd
        onContentHeightChanged: pin()
        onHeightChanged: pin()
        function pin(): void {
            if (follow && !moving) contentY = Math.max(0, contentHeight - height);
        }
        StyledText {
            id: body
            objectName: disclosure.live ? "thinkingBody" : "thoughtBody"
            opacity: disclosure.reveal
            width: viewport.width
            text: disclosure.message
            textFormat: Text.PlainText
            color: Colors.inkDimmer
            wrapMode: Text.Wrap
            maximumLineCount: 2147483647
            elide: Text.ElideNone
            tooltipWhenTruncated: false
        }
    }
}
