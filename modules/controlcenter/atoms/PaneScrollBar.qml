pragma ComponentBehavior: Bound

import QtQuick
import qs.widgets

StyledScrollBar {
    id: root

    shown: true
    onShownChanged: if (!shown) shown = true
}
