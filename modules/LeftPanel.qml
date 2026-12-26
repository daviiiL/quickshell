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
    IpcHandler {
        target: "leftpanel"

        function toggle(): void {
            GlobalStates.leftPanelOpen = !GlobalStates.leftPanelOpen;
        }

        function open(): void {
            GlobalStates.leftPanelOpen = true;
        }

        function close(): void {
            GlobalStates.leftPanelOpen = false;
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: root
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:leftpanel"
            WlrLayershell.keyboardFocus: GlobalStates.leftPanelOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
            }

            readonly property int shadowRoom: 60
            implicitWidth: Theme.ui.sidePanelWidth + shadowRoom
            mask: Region { item: maskArea }
            exclusiveZone: 0
            visible: GlobalStates.leftPanelOpen || slideAnim.running

            color: "transparent"

            Item {
                id: maskArea
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: Theme.ui.sidePanelWidth
            }

            PopupSurface {
                id: panelSurface
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: Theme.ui.sidePanelWidth
                dockedEdge: "left"
                focus: true

                Keys.onEscapePressed: GlobalStates.leftPanelOpen = false

                transform: Translate {
                    x: GlobalStates.leftPanelOpen ? 0 : -(Theme.ui.sidePanelWidth + root.shadowRoom)

                    Behavior on x {
                        NumberAnimation {
                            id: slideAnim
                            duration: Theme.anim.durations.sm
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.anim.curves.standard
                        }
                    }
                }

                GeminiChat {
                    anchors.fill: parent
                    anchors.rightMargin: 1
                }
            }
        }
    }
}
