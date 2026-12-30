pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

Item {
    id: root

    property string locationText: ""
    property string status: ""
    property bool loading: false
    property string updatedText: ""
    property color headerInk
    property color headerInkMuted
    property color headerErrorInk
    property color headerBackdrop
    property real headerHeight: M3Tokens.dp(62)
    property real contentMargin: M3Tokens.padding.large
    readonly property Item firstFocusItem: editButton

    signal editRequested
    signal refreshRequested

    height: root.headerHeight + root.contentMargin

    // The sky varies independently of the desktop theme. Keep action glyphs,
    // ripple and focus visible against that same day/night palette.
    component SkyButton: T.AbstractButton {
        id: action
        required property string symbol
        implicitWidth: M3Tokens.size.touchTarget
        implicitHeight: M3Tokens.dp(40)
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.name: text
        Keys.onEnterPressed: click()
        Keys.onReturnPressed: click()

        background: M3.ButtonSurface {
            id: surface
            anchors.centerIn: parent
            width: Math.min(action.implicitHeight, action.width)
            height: width
            surfaceColor: root.headerBackdrop
            stateLayerColor: root.headerInk
            radius: action.down ? M3Tokens.shape.medium : width / 2
            hovered: action.hovered
            focused: action.visualFocus
            pressed: action.down
        }
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                text: action.symbol
                iconSize: M3Tokens.size.iconS
                color: action.enabled ? root.headerInk : root.headerInkMuted
            }
        }

        HoverHandler {
            cursorShape: action.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        }
        onPressed: surface.startRipple(surface.width / 2, surface.height / 2)
        onReleased: surface.finishRipple()
        onCanceled: surface.clearRipple()
        PopupToolTip {
            text: action.text
            extraVisibleCondition: action.hovered
        }
    }

    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: root.contentMargin
        anchors.rightMargin: root.contentMargin
        anchors.topMargin: root.contentMargin
        height: root.headerHeight
        spacing: M3Tokens.dp(5)

        RowLayout {
            Layout.fillWidth: true
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.dp(7)

                MaterialSymbol {
                    text: "location_on"
                    iconSize: M3Tokens.size.iconS
                    color: root.headerInkMuted
                    Layout.preferredWidth: M3Tokens.dp(20)
                    Layout.alignment: Qt.AlignVCenter
                }

                M3.Label {
                    Layout.fillWidth: true
                    role: "bodyLarge"
                    emphasized: true
                    text: root.locationText || I18n.tr("Weather")
                    color: root.headerInk
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            SkyButton {
                id: editButton
                Layout.alignment: Qt.AlignVCenter
                symbol: "edit"
                text: I18n.tr("Edit weather location")
                onClicked: root.editRequested()
            }

            SkyButton {
                Layout.alignment: Qt.AlignVCenter
                enabled: !root.loading
                symbol: root.loading ? "hourglass_top" : "refresh"
                text: root.loading ? I18n.tr("Refreshing") : I18n.tr("Refresh weather")
                onClicked: root.refreshRequested()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.dp(7)

            MaterialSymbol {
                text: "schedule"
                iconSize: M3Tokens.size.iconS
                color: root.status === "stale" || root.status === "error" ? root.headerErrorInk : root.headerInkMuted
                Layout.preferredWidth: M3Tokens.dp(20)
                Layout.alignment: Qt.AlignVCenter
            }

            M3.Label {
                Layout.fillWidth: true
                role: "bodySmall"
                fontKind: "mono"
                text: root.updatedText
                color: root.status === "stale" || root.status === "error" ? root.headerErrorInk : root.headerInk
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }
    }
}
