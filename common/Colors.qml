pragma Singleton

import QtQuick
import Quickshell
import qs.common
import "Palette.js" as P

Singleton {
    id: root

    readonly property color primary:            GlobalStates.darkMode ? P.palette.dark.primary : P.palette.light.primary
    readonly property color fgPrimary:          GlobalStates.darkMode ? P.palette.dark.fgPrimary : P.palette.light.fgPrimary
    readonly property color primaryContainer:   GlobalStates.darkMode ? P.palette.dark.primaryContainer : P.palette.light.primaryContainer
    readonly property color fgPrimaryContainer: GlobalStates.darkMode ? P.palette.dark.fgPrimaryContainer : P.palette.light.fgPrimaryContainer

    readonly property color secondary:            GlobalStates.darkMode ? P.palette.dark.secondary : P.palette.light.secondary
    readonly property color fgSecondary:          GlobalStates.darkMode ? P.palette.dark.fgSecondary : P.palette.light.fgSecondary
    readonly property color secondaryContainer:   GlobalStates.darkMode ? P.palette.dark.secondaryContainer : P.palette.light.secondaryContainer
    readonly property color fgSecondaryContainer: GlobalStates.darkMode ? P.palette.dark.fgSecondaryContainer : P.palette.light.fgSecondaryContainer

    readonly property color tertiary:            GlobalStates.darkMode ? P.palette.dark.tertiary : P.palette.light.tertiary
    readonly property color fgTertiary:          GlobalStates.darkMode ? P.palette.dark.fgTertiary : P.palette.light.fgTertiary
    readonly property color tertiaryContainer:   GlobalStates.darkMode ? P.palette.dark.tertiaryContainer : P.palette.light.tertiaryContainer
    readonly property color fgTertiaryContainer: GlobalStates.darkMode ? P.palette.dark.fgTertiaryContainer : P.palette.light.fgTertiaryContainer

    readonly property color error:            GlobalStates.darkMode ? P.palette.dark.error : P.palette.light.error
    readonly property color fgError:          GlobalStates.darkMode ? P.palette.dark.fgError : P.palette.light.fgError
    readonly property color errorContainer:   GlobalStates.darkMode ? P.palette.dark.errorContainer : P.palette.light.errorContainer
    readonly property color fgErrorContainer: GlobalStates.darkMode ? P.palette.dark.fgErrorContainer : P.palette.light.fgErrorContainer

    property color surface:                 GlobalStates.darkMode ? P.palette.dark.surface : P.palette.light.surface
    property color fgSurface:               GlobalStates.darkMode ? P.palette.dark.fgSurface : P.palette.light.fgSurface
    readonly property color surfaceVariant:   GlobalStates.darkMode ? P.palette.dark.surfaceVariant : P.palette.light.surfaceVariant
    readonly property color fgSurfaceVariant: GlobalStates.darkMode ? P.palette.dark.fgSurfaceVariant : P.palette.light.fgSurfaceVariant
    property color surfaceContainerLowest:  GlobalStates.darkMode ? P.palette.dark.surfaceContainerLowest : P.palette.light.surfaceContainerLowest
    property color surfaceContainerLow:     GlobalStates.darkMode ? P.palette.dark.surfaceContainerLow : P.palette.light.surfaceContainerLow
    property color surfaceContainer:        GlobalStates.darkMode ? P.palette.dark.surfaceContainer : P.palette.light.surfaceContainer
    property color surfaceContainerHigh:    GlobalStates.darkMode ? P.palette.dark.surfaceContainerHigh : P.palette.light.surfaceContainerHigh

    Behavior on surface                 { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on fgSurface               { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on surfaceContainerLowest  { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on surfaceContainerLow     { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on surfaceContainer        { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on surfaceContainerHigh    { ColorAnimation { duration: Theme.anim.durations.sm } }

    readonly property color outline:        GlobalStates.darkMode ? P.palette.dark.outline : P.palette.light.outline
    readonly property color outlineVariant: GlobalStates.darkMode ? P.palette.dark.outlineVariant : P.palette.light.outlineVariant
    readonly property color scrim: GlobalStates.darkMode ? P.palette.dark.scrim : P.palette.light.scrim
    readonly property color shadow: GlobalStates.darkMode ? P.palette.dark.shadow : P.palette.light.shadow

    readonly property color success: GlobalStates.darkMode ? P.palette.dark.success : P.palette.light.success
    property color warning:    GlobalStates.darkMode ? P.palette.dark.warning : P.palette.light.warning

    property color panelBg:    GlobalStates.darkMode ? P.palette.dark.panelBg : P.palette.light.panelBg
    property color barBg:      GlobalStates.darkMode ? P.palette.dark.barBg : P.palette.light.barBg
    property color hair:       GlobalStates.darkMode ? P.palette.dark.hair : P.palette.light.hair
    property color hairHot:    GlobalStates.darkMode ? P.palette.dark.hairHot : P.palette.light.hairHot
    property color inkDim:     GlobalStates.darkMode ? P.palette.dark.inkDim : P.palette.light.inkDim
    property color inkDimmer:  GlobalStates.darkMode ? P.palette.dark.inkDimmer : P.palette.light.inkDimmer
    property color inkFaint:   GlobalStates.darkMode ? P.palette.dark.inkFaint : P.palette.light.inkFaint
    property color barAccent:  GlobalStates.darkMode ? P.palette.dark.barAccent : P.palette.light.barAccent
    property color live:       GlobalStates.darkMode ? P.palette.dark.live : P.palette.light.live
    property color busy:       GlobalStates.darkMode ? P.palette.dark.busy : P.palette.light.busy
    property color stale:      GlobalStates.darkMode ? P.palette.dark.stale : P.palette.light.stale
    property color hairCatch:  GlobalStates.darkMode ? P.palette.dark.hairCatch : P.palette.light.hairCatch
    readonly property color criticalHalo:     GlobalStates.darkMode ? P.palette.dark.criticalHalo : P.palette.light.criticalHalo
    readonly property color criticalChipFill: GlobalStates.darkMode ? P.palette.dark.criticalChipFill : P.palette.light.criticalChipFill

    Behavior on warning   { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on panelBg   { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on barBg     { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on hair      { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on hairHot   { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on inkDim    { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on inkDimmer { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on inkFaint  { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on barAccent { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on live      { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on busy      { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on stale     { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on hairCatch { ColorAnimation { duration: Theme.anim.durations.sm } }

    property color raised:     GlobalStates.darkMode ? P.palette.dark.raised : P.palette.light.raised
    property color raisedSide: GlobalStates.darkMode ? P.palette.dark.raisedSide : P.palette.light.raisedSide
    property color well:       GlobalStates.darkMode ? P.palette.dark.well : P.palette.light.well
    property color wellHot:    GlobalStates.darkMode ? P.palette.dark.wellHot : P.palette.light.wellHot
    property color wellOn:     GlobalStates.darkMode ? P.palette.dark.wellOn : P.palette.light.wellOn
    property color line:       GlobalStates.darkMode ? P.palette.dark.line : P.palette.light.line
    property color lineOn:     GlobalStates.darkMode ? P.palette.dark.lineOn : P.palette.light.lineOn

    Behavior on raised     { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on raisedSide { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on well       { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on wellHot    { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on wellOn     { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on line       { ColorAnimation { duration: Theme.anim.durations.sm } }
    Behavior on lineOn     { ColorAnimation { duration: Theme.anim.durations.sm } }
}
