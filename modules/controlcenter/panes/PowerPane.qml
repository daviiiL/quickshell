pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.common
import qs.widgets
import qs.services
import qs.modules.controlcenter.atoms

Flickable {
    id: root

    Component.onCompleted: console.log("[ControlCenter.power] loaded")
    Component.onDestruction: console.log("[ControlCenter.power] unloaded")

    readonly property bool laptop: Power.isLaptopBattery

    contentWidth: width
    contentHeight: column.implicitHeight + column.anchors.topMargin + column.anchors.bottomMargin
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    ScrollBar.vertical: PaneScrollBar {}

    readonly property var profileOptions: [
        { id: "PowerSaver",  label: "Saver",       icon: "eco" },
        { id: "Balanced",    label: "Balanced",    icon: "balance" },
        { id: "Performance", label: "Performance", icon: "speed" }
    ]

    component TimerGroup: GroupBox {
        id: group
        required property string which
        required property var set
        property bool trailing: false
        property bool leading: false

        ToggleRow {
            visible: group.leading
            label: "Caffeine"
            sub: GlobalStates.caffeinated ? "Idle timers paused" : "Pauses the timers below"
            checked: GlobalStates.caffeinated
            showSeparator: true
            onToggled: GlobalStates.toggleCaffeine()
        }
        DurationPicker {
            title: "Lock after"
            seconds: group.set.lock
            available: !GlobalStates.caffeinated
            showSeparator: true
            onPicked: s => Preferences.setIdleTimer(group.which, "lock", s)
        }
        DurationPicker {
            title: "Screen off after"
            seconds: group.set.screenOff
            available: !GlobalStates.caffeinated
            showSeparator: true
            onPicked: s => Preferences.setIdleTimer(group.which, "screenOff", s)
        }
        DurationPicker {
            title: "Suspend after"
            seconds: group.set.suspend
            available: !GlobalStates.caffeinated
            showSeparator: group.trailing
            onPicked: s => Preferences.setIdleTimer(group.which, "suspend", s)
        }
    }

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 26
        anchors.rightMargin: 26
        anchors.topMargin: 22
        anchors.bottomMargin: 26
        spacing: 0

        BatteryCard {
            visible: root.laptop
        }

        GroupLabel {
            Layout.topMargin: root.laptop ? 20 : 0
            text: "Power profile"
        }

        GroupBox {
            Item {
                visible: Power.profilesAvailable || Power.profilesProbing
                Layout.fillWidth: true
                implicitHeight: Math.max(50, modeRow.implicitHeight + 14)

                RowLayout {
                    id: modeRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 1

                        StyledText {
                            Layout.fillWidth: true
                            role: "bodyStrong"
                            text: "Mode"
                            color: Power.profilesProbing ? Colors.inkDimmer : Colors.fgSurface
                        }

                        StyledText {
                            Layout.fillWidth: true
                            role: "caption"
                            text: Power.profilesProbing ? "Checking power-profiles-daemon…" : "power-profiles-daemon"
                        }
                    }

                    SegmentedControl {
                        minWidth: 340
                        options: root.profileOptions
                        current: Power.currentProfile
                        available: Power.profilesAvailable && !Power.profilesProbing
                        onSelected: id => Power.setPowerProfile(id)
                    }
                }
            }

            NoteRow {
                visible: !Power.profilesAvailable && !Power.profilesProbing
                iconSymbol: "bolt"
                label: "Power profiles unavailable"
                sub: Power.profilesUnavailableReason
            }
        }

        GroupLabel { text: root.laptop ? "Plugged in" : "Automatic" }

        TimerGroup { which: "ac"; set: Preferences.idleAc; leading: true }

        GroupLabel { visible: root.laptop; text: "On battery" }

        TimerGroup {
            visible: root.laptop
            which: "battery"
            set: Preferences.idleBattery
            trailing: true

            ToggleRow {
                label: "Show percentage in bar"
                checked: Preferences.showBatteryPercentInBar
                onToggled: Preferences.setShowBatteryPercentInBar(!Preferences.showBatteryPercentInBar)
            }
        }

        GroupLabel { visible: root.laptop && Power.healthSupported; text: "Battery health" }

        GroupBox {
            visible: root.laptop && Power.healthSupported

            Item {
                Layout.fillWidth: true
                implicitHeight: Math.max(50, healthRow.implicitHeight + 14)

                RowLayout {
                    id: healthRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    StyledText {
                        Layout.fillWidth: true
                        role: "bodyStrong"
                        text: "Maximum capacity"
                    }

                    StyledText {
                        role: "caption"
                        text: Math.round(Power.healthPercentage * 100) + "%"
                        color: Colors.fgSurface
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }
}
