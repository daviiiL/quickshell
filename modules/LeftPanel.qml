pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets
import qs.modules.leftpanel

Scope {
    id: scope

    readonly property Item host: !GlobalStates.leftPanelOpen ? null
        : Opencode.detached ? floatingHost : dock?.host ?? null

    readonly property var dock: {
        const name = SystemNiri.focusedOutput;
        const windows = docks.instances;
        for (const win of windows)
            if (win.modelData.name === name)
                return win;
        return windows[0] ?? null;
    }

    IpcHandler {
        target: "leftpanel"

        function toggle(): void {
            GlobalStates.leftPanelOpen = !GlobalStates.leftPanelOpen;
        }

        function open(): void {
            GlobalStates.leftPanelOpen = true;
            if (Opencode.detached && floating.minimized)
                floating.minimized = false;
        }

        function close(): void {
            GlobalStates.leftPanelOpen = false;
        }

        function detach(): void {
            Opencode.setDetached(true);
        }

        function dock(): void {
            Opencode.setDetached(false);
        }
    }

    Variants {
        id: docks
        model: Quickshell.screens

        PanelWindow {
            id: root
            required property var modelData
            readonly property Item host: dockHost
            screen: modelData

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:leftpanel"
            WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
            }

            readonly property int shadowRoom: 60
            implicitWidth: Theme.ui.aiPanelWidth + shadowRoom
            mask: Region { item: maskArea }
            exclusiveZone: 0
            visible: scope.host === dockHost

            color: "transparent"

            Item {
                id: maskArea
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: Theme.ui.aiPanelWidth
            }

            PopupSurface {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: Theme.ui.aiPanelWidth
                dockedEdge: "left"

                transform: Translate {
                    NumberAnimation on x {
                        running: root.visible
                        from: -(Theme.ui.aiPanelWidth + root.shadowRoom)
                        to: 0
                        duration: Theme.anim.durations.sm
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.anim.curves.standard
                    }
                }

                Item {
                    id: dockHost
                    anchors.fill: parent
                    anchors.rightMargin: Theme.ui.mainBarHairWidth
                }
            }
        }
    }

    FloatingWindow {
        id: floating
        title: "OpenCode"
        implicitWidth: Theme.ui.aiPanelWidth
        implicitHeight: 900
        minimumSize: Qt.size(560, 480)
        color: "transparent"
        readonly property bool requested: scope.host === floatingHost
        visible: requested
        onRequestedChanged: if (requested && minimized) minimized = false
        onClosed: if (Opencode.detached) GlobalStates.leftPanelOpen = false

        PopupSurface {
            anchors.fill: parent
            floating: false

            Item {
                id: floatingHost
                anchors.fill: parent
                anchors.margins: Theme.ui.mainBarHairWidth
            }
        }
    }

    Binding {
        target: Opencode
        property: "panelVisible"
        value: floating.requested ? !floating.minimized : !!scope.host
    }

    FocusScope {
        parent: scope.host
        anchors.fill: parent
        focus: true
        onParentChanged: if (parent) forceActiveFocus()
        Keys.onEscapePressed: GlobalStates.leftPanelOpen = false

        OpencodePanel {
            anchors.fill: parent
            onCloseRequested: GlobalStates.leftPanelOpen = false
        }
    }
}
