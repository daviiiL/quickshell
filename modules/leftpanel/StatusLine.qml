pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

Rectangle {
    id: root

    implicitHeight: Math.max(40, Theme.font.roles.label.lineHeight + 18)
    color: "transparent"

    readonly property color stColor: {
        switch (Gemini.state) {
        case "idle":
            return Colors.live;
        case "connecting":
            return Colors.warning;
        case "thinking":
        case "responding":
            return Colors.primary;
        case "offline":
            return Colors.error;
        case "needs-key":
        case "keyring-locked":
            return Colors.warning;
        case "no-keyring":
            return Colors.error;
        default:
            return Colors.inkFaint;
        }
    }
    readonly property string stLabel: {
        switch (Gemini.state) {
        case "idle":
            return "online";
        case "connecting":
            return "connecting";
        case "thinking":
            return "thinking";
        case "responding":
            return "responding";
        case "offline":
            return "offline";
        case "needs-key":
            return "no api key";
        case "keyring-locked":
            return "keyring locked";
        case "no-keyring":
            return "no keyring";
        default:
            return Gemini.state;
        }
    }

    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: Theme.ui.mainBarHairWidth
        color: Colors.hair
    }
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: Theme.ui.mainBarHairWidth
        color: Colors.hair
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 10

        StyledText {
            role: "label"
            caps: true
            text: "Gemini"
            color: Colors.fgSurface
        }

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            width: 7
            height: 7
            radius: 3.5
            color: root.stColor
        }

        StyledText {
            role: "caption"
            caps: true
            text: root.stLabel
            color: Colors.inkDim
        }

        StyledText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            role: "caption"
            horizontalAlignment: Text.AlignRight
            text: Preferences.geminiModel
            color: Colors.inkDimmer
        }

        StyledText {
            role: "caption"
            text: Gemini.ping > 0 ? Gemini.ping + " ms" : "—"
            color: Colors.inkDim
        }
    }
}
