pragma ComponentBehavior: Bound

import QtQuick
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

PopupSurface {
    id: root

    property Item previous: null
    required property Item review
    property bool blockWheel: false
    required property var entries
    property int current: -1
    readonly property PanelReveal reveal: PanelReveal { target: root }
    signal dismissed()
    signal activated(int index)

    compact: true

    function takeFocus(owner: Item, keyboard: bool): void {
        previous = owner.Window.activeFocusItem;
        current = keyboard && entries.length ? 0 : -1;
        owner.forceActiveFocus();
    }

    function navigate(event: var): void {
        const key = event.key;
        switch (key) {
        case Qt.Key_Escape:
            dismissed();
            break;
        case Qt.Key_Up:
        case Qt.Key_Backtab:
        case Qt.Key_Down:
        case Qt.Key_Tab:
            current = P.menuStep(entries, current, key === Qt.Key_Up || key === Qt.Key_Backtab ? -1 : 1);
            break;
        case Qt.Key_Home:
        case Qt.Key_End:
            current = key === Qt.Key_Home ? 0 : entries.length - 1;
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (!event.isAutoRepeat && current >= 0 && current < entries.length)
                activated(current);
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    function restoreFocus(restore: bool): void {
        let target = previous;
        previous = null;
        current = -1;
        if (!restore) return;
        for (let item = target; item; item = item.parent) {
            if (item === review) {
                target = review.shown ? review.firstStop : review.returnTo;
                break;
            }
        }
        if (!target?.visible || !target.enabled) target = review.shown ? review.firstStop : review.returnTo;
        if (target?.visible && target.enabled) target.forceActiveFocus();
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = root.blockWheel
    }
}
