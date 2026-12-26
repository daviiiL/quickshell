pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

MainBarButton {
    id: root

    property var screen: null

    readonly property bool netOnline:   typeof Network !== "undefined" && Network !== null
    readonly property bool isEthernet:  netOnline && Network.ethernet && Network.ethernetConnected
    readonly property bool isWifiUp:    netOnline && !isEthernet && Network.wifiEnabled
    readonly property int  strength:    netOnline ? (Network.networkStrength ?? 0) : 0
    readonly property string wifiState: netOnline ? (Network.wifiStatus ?? "") : ""
    readonly property bool notConnected: netOnline && !isEthernet && !Network.active
    readonly property bool showScanDot:  notConnected
    readonly property color scanDotColor: (netOnline && Network.wifiScanning) ? Colors.busy : Colors.stale

    readonly property string iconName: {
        if (isEthernet)                    return "ethernet";
        if (isWifiUp && strength > 66)     return "wifi-3";
        if (isWifiUp && strength > 33)     return "wifi-2";
        return "wifi-1";
    }

    readonly property string connectionLabel: {
        if (isEthernet)                                return Network.ethernetDevice || "eth";
        if (isWifiUp && Network.networkName)           return Network.networkName;
        if (isWifiUp)                                  return "offline";
        if (netOnline && wifiState === "disabled")     return "off";
        if (netOnline && wifiState === "connecting")   return "…";
        return "—";
    }

    active: GlobalStates.networkOverlayOpen

    property real selectionT: (root.active || root.hovered) ? 1.0 : 0.0
    Behavior on selectionT { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }

    color: Qt.rgba(
        Colors.surfaceContainer.r * (1 - selectionT) + Colors.surfaceContainerLow.r * selectionT,
        Colors.surfaceContainer.g * (1 - selectionT) + Colors.surfaceContainerLow.g * selectionT,
        Colors.surfaceContainer.b * (1 - selectionT) + Colors.surfaceContainerLow.b * selectionT,
        1.0
    )
    border.color: Qt.rgba(
        Colors.hair.r * (1 - selectionT) + Colors.hairHot.r * selectionT,
        Colors.hair.g * (1 - selectionT) + Colors.hairHot.g * selectionT,
        Colors.hair.b * (1 - selectionT) + Colors.hairHot.b * selectionT,
        1.0
    )

    onActivated: {
        const name = root.screen?.name ?? "";
        _publishCenter();
        if (GlobalStates.networkOverlayOpen && GlobalStates.networkOverlayScreen === name) {
            GlobalStates.networkOverlayOpen = false;
        } else {
            GlobalStates.networkOverlayScreen = name;
            GlobalStates.networkOverlayOpen = true;
        }
    }

    onXChanged:      Qt.callLater(_publishCenter)
    onWidthChanged:  Qt.callLater(_publishCenter)
    onScreenChanged: Qt.callLater(_publishCenter)
    Component.onCompleted: Qt.callLater(_publishCenter)

    function _publishCenter() {
        const g = root.mapToGlobal(root.width / 2, 0);
        if (g && g.x !== undefined && root.screen?.name)
            GlobalStates.setNetworkButtonCenter(root.screen.name, g.x);
    }

    Item {
        id: wifiIcon
        Layout.preferredWidth:  Theme.ui.mainBarIconSize
        Layout.preferredHeight: Theme.ui.mainBarIconSize

        readonly property bool noLink: !root.isEthernet && !root.isWifiUp
        readonly property bool partial: noLink || root.iconName === "wifi-1" || root.iconName === "wifi-2"

        TintedIcon {
            anchors.fill: parent
            visible: !root.showScanDot && wifiIcon.partial
            name: "wifi-3"
            color: wifiIcon.noLink && root.hovered ? Colors.inkDim : Colors.inkDimmer
            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.InOutQuad } }
        }

        TintedIcon {
            anchors.fill: parent
            visible: !root.showScanDot && !wifiIcon.noLink
            name: (root.iconName === "wifi-1" || root.iconName === "wifi-2") ? root.iconName + "-lit" : root.iconName
            color: root.hovered ? Colors.fgSurface : Colors.inkDim
            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.InOutQuad } }
        }

        LiveDot {
            anchors.centerIn: parent
            visible: root.showScanDot
            pulseColor: root.scanDotColor
        }
    }

    StyledText {
        role: "bodyStrong"
        tooltipWhenTruncated: false
        text: root.connectionLabel
        color: root.hovered ? Colors.fgSurface : Colors.inkDim
        Layout.preferredWidth: 80
        horizontalAlignment: Text.AlignHCenter
    }

    TextMetrics { id: pctMetrics; font: Theme.font.fonts.body; text: "100%" }

    StyledText {
        readonly property bool showPct: root.isWifiUp && Network.active
        role: "body"
        tooltipWhenTruncated: false
        visible: showPct
        text: root.strength + "%"
        color: root.hovered ? Colors.fgSurface : Colors.inkDimmer
        Layout.preferredWidth: showPct ? Math.max(26, Math.ceil(pctMetrics.advanceWidth)) : 0
        Layout.alignment: Qt.AlignVCenter
        horizontalAlignment: Text.AlignRight
        Behavior on color { ColorAnimation { duration: 150 } }
    }
}
