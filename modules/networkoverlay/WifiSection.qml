pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: 0

    readonly property bool wifiOn: Network.wifiEnabled
    readonly property bool scanning: Network.wifiScanning
    readonly property var networks: Network.friendlyWifiNetworks || []

    function collapse() { list.expandedSsid = ""; }

    onWifiOnChanged: if (!wifiOn) collapse()

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.topMargin: 14
        Layout.bottomMargin: 10
        spacing: 10

            Text {
                text: "Wi-Fi"
                color: Colors.inkDimmer
                font.family: Theme.font.family.inter_medium
                font.pixelSize: Theme.font.size.caption
                font.weight: Font.Medium
                font.letterSpacing: Theme.font.tracking.none
            }

        Rectangle {
            visible: root.wifiOn && root.scanning
            Layout.preferredWidth: 5
            Layout.preferredHeight: 5
            radius: 2.5
            color: Colors.barAccent
            SequentialAnimation on opacity {
                running: root.wifiOn && root.scanning
                loops: Animation.Infinite
                NumberAnimation { from: 1;    to: 0.25; duration: 600 }
                NumberAnimation { from: 0.25; to: 1;    duration: 600 }
            }
        }

        Text {
            visible: root.wifiOn && root.scanning
            text: "Scanning"
            color: Colors.inkDim
            font.family: Theme.font.family.inter_medium
            font.pixelSize: Theme.font.size.caption
            font.letterSpacing: Theme.font.tracking.none
        }

        Rectangle {
            visible: !root.wifiOn
            Layout.preferredWidth: 5
            Layout.preferredHeight: 5
            radius: 2.5
            color: Colors.inkFaint
        }

        Text {
            visible: !root.wifiOn
            text: "Off"
            color: Colors.inkDim
            font.family: Theme.font.family.inter_medium
            font.pixelSize: Theme.font.size.caption
            font.letterSpacing: Theme.font.tracking.none
        }

        Item { Layout.fillWidth: true }

        Switch {
            checked: root.wifiOn
            onToggled: {
                Network.toggleWifi();
                if (!Network.wifiEnabled) Network.rescanWifi();
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Theme.ui.mainBarHairWidth
        color: Colors.hair
    }

    Item {
        id: body
        Layout.fillWidth: true
        Layout.fillHeight: true

        Item {
            anchors.fill: parent
            visible: !root.wifiOn

            Text {
                anchors.centerIn: parent
                text: "Turn on to scan for networks"
                color: Colors.inkDimmer
                font.family: Theme.font.family.inter_medium
                font.pixelSize: Theme.font.size.body
                font.letterSpacing: Theme.font.tracking.none
            }
        }

        Item {
            anchors.fill: parent
            visible: root.wifiOn && root.networks.length === 0

            Text {
                anchors.centerIn: parent
                text: root.scanning ? "Scanning…" : "No networks"
                color: Colors.inkFaint
                font.family: Theme.font.family.inter_medium
                font.pixelSize: Theme.font.size.body
                font.letterSpacing: Theme.font.tracking.none
            }
        }

        ListView {
            id: list
            anchors.fill: parent
            visible: root.wifiOn && root.networks.length > 0
            clip: true
            spacing: 0
            model: root.networks
            boundsBehavior: Flickable.StopAtBounds

            QQC.ScrollBar.vertical: StyledScrollBar {}

            property string expandedSsid: ""

            delegate: WifiListRow {
                required property var modelData
                ap: modelData
                expanded: ListView.view.expandedSsid === (modelData?.ssid ?? "")
                rowWidth: ListView.view.width
                onExpandRequested: (requestedAp) => {
                    ListView.view.expandedSsid = requestedAp.ssid;
                }
                onCollapseRequested: ListView.view.expandedSsid = ""
            }
        }
    }
}
