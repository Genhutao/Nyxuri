pragma Singleton

import QtQuick
import Quickshell
import qs.services

// Bridge singleton adapting PowerService to end4/iNiR Battery contracts
Singleton {
    id: root

    readonly property bool available: PowerService.present
    // Keep numeric fallbacks for existing widgets. Use the validity flags for
    // alarms and labels so an unavailable sample cannot masquerade as zero.
    readonly property bool hasPercentage: root.available && Number.isFinite(PowerService.percentage)
    readonly property real percentage: root.hasPercentage ? PowerService.percentage : 0
    readonly property string percentageLabel: root.hasPercentage ? String(Math.round(root.percentage * 100)) : "—"
    readonly property string percentageText: root.hasPercentage ? root.percentageLabel + "%" : root.percentageLabel
    readonly property bool isCharging: PowerService.charging
    readonly property bool isFull: PowerService.full
    readonly property bool isPluggedIn: PowerService.powerConnected || PowerService.charging || PowerService.full
    readonly property int chargeState: PowerService.state
    readonly property bool hasHealth: root.available && Number.isFinite(PowerService.healthPercentage)
    readonly property real health: root.hasHealth ? PowerService.healthPercentage : 100
    readonly property int chargeCycles: 0
    readonly property bool hasEnergyRate: root.available && Number.isFinite(PowerService.changeRate)
    readonly property real energyRate: root.hasEnergyRate ? Math.abs(PowerService.changeRate) : 0
    readonly property real timeToFull: isFinite(PowerService.timeToFull) ? PowerService.timeToFull : 0
    readonly property real timeToEmpty: isFinite(PowerService.timeToEmpty) ? PowerService.timeToEmpty : 0
    readonly property bool isCriticalAndNotCharging: root.hasPercentage && root.percentage <= 0.1 && !root.isCharging
    readonly property bool isLowAndNotCharging: root.hasPercentage && root.percentage <= 0.2 && !root.isCharging
}
