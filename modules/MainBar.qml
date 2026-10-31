pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets
import qs.modules.mainbar

Scope {
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: root
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "quickshell:mainbar"

            anchors {
                bottom: true
                left: true
                right: true
            }

            implicitHeight: Theme.ui.mainBarHeight
            exclusiveZone: Preferences.focusedMode ? 0 : implicitHeight
            visible: !Preferences.focusedMode

            color: "transparent"

            Rectangle {
                anchors.fill: parent
                color: Colors.barBg

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: Theme.ui.mainBarHairWidth
                    color: Colors.hair
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    width: 220
                    height: Theme.ui.mainBarHairWidth
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.alpha(Colors.barAccent, 0.55) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                RowLayout {
                    id: leftGroup
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    spacing: 0

                    RowLayout {
                        spacing: 0
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX
                        AiButton {}
                    }

                    Rectangle { Layout.preferredWidth: Theme.ui.mainBarHairWidth; Layout.fillHeight: true; color: Colors.hair }

                    RowLayout {
                        spacing: 10
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX

                        LiveDot {
                            pulseColor: syncProc.running ? Colors.busy : Colors.live
                        }

                        ClockView {
                            syncing: syncProc.running
                            onActivated: syncProc.running = true
                        }
                    }

                    Rectangle { Layout.preferredWidth: Theme.ui.mainBarHairWidth; Layout.fillHeight: true; color: Colors.hair }

                    RowLayout {
                        spacing: 0
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX
                        Workspaces { id: workspaces; screen: root.screen }
                    }

                    // The dock lists running windows the ribbon is not drawing; collapse it when there are none.
                    Rectangle { visible: dock.apps.length > 0; Layout.preferredWidth: Theme.ui.mainBarHairWidth; Layout.fillHeight: true; color: Colors.hair }

                    RowLayout {
                        visible: dock.apps.length > 0
                        spacing: 0
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX
                        Dock { id: dock; ribbonWindowIds: workspaces.ribbonWindowIds }
                    }
                }

                    Text {
                        visible: Preferences.showBarMotto
                        anchors.centerIn: parent
                        text: "PER ASPERA AD ASTRA"
                        color: Colors.inkDimmer
                        font.family: Theme.font.family.inter_medium
                        font.pixelSize: Theme.font.size.xs
                        font.weight: Font.Medium
                        font.letterSpacing: 1.8
                    }

                RowLayout {
                    id: rightGroup
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    spacing: 0

                    RowLayout {
                        spacing: 0
                        visible: Fcitx.ready
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX
                        LangButton {}
                    }

                    Rectangle {
                        visible: Fcitx.ready
                        Layout.preferredWidth: Theme.ui.mainBarHairWidth
                        Layout.fillHeight: true
                        color: Colors.hair
                    }

                    RowLayout {
                        spacing: 0
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX
                        ControlCenterButton {}
                    }

                    Rectangle { Layout.preferredWidth: Theme.ui.mainBarHairWidth; Layout.fillHeight: true; color: Colors.hair }

                    RowLayout {
                        spacing: 0
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX
                        NetworkButton { screen: root.screen }
                    }

                    Rectangle { Layout.preferredWidth: Theme.ui.mainBarHairWidth; Layout.fillHeight: true; color: Colors.hair }

                    RowLayout {
                        spacing: 0
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX

                        BrightnessButton  {}
                        VolumeButton      {}
                    }

                    Rectangle { Layout.preferredWidth: Theme.ui.mainBarHairWidth; Layout.fillHeight: true; color: Colors.hair }

                    RowLayout {
                        spacing: 6
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX

                        MaterialSymbol {
                            visible: GlobalStates.caffeinated
                            Layout.alignment: Qt.AlignVCenter
                            icon: "coffee"
                            iconSize: 12
                            fontColor: Colors.inkDim
                        }

                        BatteryButton { screen: root.screen }
                    }

                    Rectangle { Layout.preferredWidth: Theme.ui.mainBarHairWidth; Layout.fillHeight: true; color: Colors.hair }

                    RowLayout {
                        spacing: 0
                        Layout.fillHeight: true
                        Layout.leftMargin: Theme.ui.mainBarSubGroupPadX
                        Layout.rightMargin: Theme.ui.mainBarSubGroupPadX
                        NotificationButton {}
                    }
                }
            }

            Process {
                id: syncProc
                command: ["sh", "-c", `tz=$(curl -s --max-time 5 https://ipapi.co/timezone) && [ -n "$tz" ] && timedatectl set-timezone "$tz"`]
                onExited: exitCode => {
                    if (exitCode === 0) DateTime.refresh();
                }
            }
        }
    }
}
