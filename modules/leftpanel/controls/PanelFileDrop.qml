import QtQuick
import qs.common
import qs.services

DropArea {
    id: root

    signal files(var urls)

    onEntered: drag => drag.accepted = drag.hasUrls && drag.urls.length > 0
    onDropped: drop => {
        if (!drop.hasUrls || !drop.urls.length) return;
        const urls = Array.from(drop.urls, String);
        if (!urls.every(url => url.startsWith("file:"))) {
            Opencode.toast("Drop local files here");
            return;
        }
        drop.accept(Qt.CopyAction);
        root.files(urls);
    }
    Rectangle {
        anchors.fill: parent
        visible: parent.containsDrag
        radius: Theme.ui.radius.sm
        border.color: PanelTheme.primary
        color: Qt.alpha(PanelTheme.primary, 0.08)
    }
}
