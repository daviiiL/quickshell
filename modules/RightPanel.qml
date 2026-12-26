pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets
import qs.modules.rightpanel

Scope {
    IpcHandler {
        target: "rightpanel"

        function toggle(): void {
            if (GlobalStates.rightPanelOpen) {
                GlobalStates.rightPanelOpen = false;
                GlobalStates.rightPanelSource = "";
            } else {
                GlobalStates.rightPanelSource = "ipc";
                GlobalStates.rightPanelOpen = true;
            }
        }

        function open(): void {
            GlobalStates.rightPanelSource = "ipc";
            GlobalStates.rightPanelOpen = true;
        }

        function close(): void {
            GlobalStates.rightPanelOpen = false;
            GlobalStates.rightPanelSource = "";
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: root
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:rightpanel"

            anchors {
                top: true
                bottom: true
                right: true
            }

            readonly property int shadowRoom: 60
            implicitWidth: Theme.ui.sidePanelWidth + shadowRoom
            mask: Region { item: maskArea }
            exclusiveZone: 0
            visible: GlobalStates.rightPanelOpen || slideAnim.running || fadeAnim.running

            color: "transparent"

            Item {
                id: maskArea
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: Theme.ui.sidePanelWidth
            }

            PopupSurface {
                id: panelSurface
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: Theme.ui.sidePanelWidth
                dockedEdge: "right"
                focus: true

                opacity: GlobalStates.rightPanelOpen ? 1 : 0
                Behavior on opacity {
                    NumberAnimation {
                        id: fadeAnim
                        duration: Theme.anim.durations.xs * 1.2
                        easing.type: Easing.OutQuad
                    }
                }

                Keys.onEscapePressed: {
                    GlobalStates.rightPanelOpen = false;
                    GlobalStates.rightPanelSource = "";
                }

                transform: Translate {
                    id: slideT
                    x: GlobalStates.rightPanelOpen ? 0 : Theme.ui.sidePanelWidth + root.shadowRoom

                    Behavior on x {
                        NumberAnimation {
                            id: slideAnim
                            duration: Theme.anim.durations.xs * 1.6
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.topMargin: Theme.ui.mainBarHairWidth
                    anchors.leftMargin: 1
                    spacing: 0

                    Header {
                        userName: Quickshell.env("USER") ?? "unknown"
                    }

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: Theme.ui.mainBarHairWidth; color: Colors.line }

                    QuickToggles {}

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: Theme.ui.mainBarHairWidth; color: Colors.line }

                    BrightnessSection {}

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: Theme.ui.mainBarHairWidth; color: Colors.line }

                    SoundSection {}

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: Theme.ui.mainBarHairWidth; color: Colors.line }

                    NotificationCenter {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }
                }
            }
        }
    }
}
