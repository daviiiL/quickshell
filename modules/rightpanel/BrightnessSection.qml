pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services

ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: 0

    readonly property real level: Brightness.available ? Brightness.brightness : 72

    SectionHead {
        title: "Display"
        meta: Brightness.available ? Brightness._backlightDevice : "primary"
    }

    SliderRow {
        Layout.bottomMargin: 14
        value: root.level
        from: 0
        to: 100
        valueLabel: Math.round(root.level) + "%"

        onMoved: v => {
            if (Brightness.available) Brightness.setBrightness(v);
        }

        iconName: {
            const frac = root.level / 100;
            if (frac < 0.15) return "brightness-1";
            if (frac < 0.55) return "brightness-2";
            return "brightness-3";
        }
    }
}
