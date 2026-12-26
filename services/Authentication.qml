pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pam
import qs.common

Singleton {
    id: root

    signal shouldReFocus
    signal unlocked
    signal failed

    property string currentPassword: ""
    property bool unlockInProgress: false
    property bool showFailure: false

    readonly property int cooldownSeconds: 5
    property int cooldownRemaining: 0
    readonly property bool coolingDown: cooldownRemaining > 0
    readonly property bool canAttempt: !unlockInProgress && !coolingDown && currentPassword.length > 0

    function clearPassword() {
        root.currentPassword = "";
    }

    function reset() {
        root.clearPassword();
        root.unlockInProgress = false;
    }

    function tryUnlock() {
        if (!root.canAttempt)
            return;
        root.unlockInProgress = true;
        pam.start();
    }

    function startCooldown() {
        root.cooldownRemaining = root.cooldownSeconds;
        cooldownTimer.restart();
    }

    Timer {
        id: cooldownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.cooldownRemaining = Math.max(0, root.cooldownRemaining - 1);
            if (root.cooldownRemaining === 0) {
                cooldownTimer.stop();
                root.showFailure = false;
                root.shouldReFocus();
            }
        }
    }

    Timer {
        id: passwordClearTimer
        interval: 10000
        onTriggered: root.reset()
    }

    onCurrentPasswordChanged: {
        if (currentPassword.length > 0)
            showFailure = false;
        passwordClearTimer.restart();
    }

    PamContext {
        id: pam

        onPamMessage: {
            if (this.responseRequired)
                this.respond(root.currentPassword);
        }

        onCompleted: result => {
            if (result == PamResult.Success) {
                root.unlocked();
            } else {
                root.clearPassword();
                root.unlockInProgress = false;
                root.showFailure = true;
                root.startCooldown();
                root.failed();
            }
        }
    }
}
