pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import "."

// The same menu handles a short pinned-app list and many running windows.
// Rows stay a natural height at large font sizes. Focus scrolls into view.
M3.Surface {
    id: root

    required property var model
    required property real maxWidth
    required property real maxHeight
    property bool keyboardMode: false
    property int currentIndex: -1
    readonly property bool hasIcons: model.some(entry => !!entry?.iconName || !!entry?.applicationId)
    readonly property real padding: M3Tokens.padding.small
    readonly property real innerRadius: M3Tokens.innerRadius(radius, padding)
    readonly property real rowHeight: Math.max(M3Tokens.size.controlS,
        M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.lineHeight) + 2 * M3Tokens.padding.small)

    signal dismissRequested()

    surfaceColor: M3Tokens.color.m3surfaceContainerHigh
    radius: M3Tokens.resolvedRadius(M3Tokens.shape.large, width, height)
    border.width: M3Tokens.size.divider
    border.color: M3Tokens.surfaceBorder(M3Tokens.color.m3outlineVariant)
    animateRadius: false
    elevation: 2
    implicitWidth: Math.min(root.maxWidth, Math.max(M3Tokens.dp(204),
        Math.min(M3Tokens.dp(352), menuColumn.implicitWidth + 2 * root.padding)))
    implicitHeight: Math.min(root.maxHeight, menuColumn.implicitHeight + 2 * root.padding)

    function activate(entry, closeWindow) {
        const action = closeWindow ? entry?.closeAction : entry?.action;
        if (!root.enabled || entry?.enabled === false || !action)
            return;
        root.dismissRequested();
        action();
    }

    function reveal(index) {
        const entry = rows.itemAt(index);
        if (!entry)
            return;
        root.currentIndex = index;
        const y = entry.y;
        if (y < viewport.contentY)
            viewport.contentY = Math.max(0, y);
        else if (y + entry.height > viewport.contentY + viewport.height)
            viewport.contentY = Math.max(0, y + entry.height - viewport.height);
    }

    function moveFocus(delta, fromEnd) {
        const count = rows.count;
        if (!count)
            return;
        let index = fromEnd || root.currentIndex < 0 ? (delta > 0 ? -1 : count) : root.currentIndex;
        for (let i = 0; i < count; ++i) {
            index = (index + delta + count) % count;
            const row = rows.itemAt(index);
            if (row?.selectable) {
                row.focusAction(false);
                return;
            }
        }
    }

    Keys.onPressed: event => {
        const key = event.key;
        root.keyboardMode = true;
        if (key === Qt.Key_Escape)
            root.dismissRequested();
        else if (key === Qt.Key_Up || key === Qt.Key_Down || key === Qt.Key_Home || key === Qt.Key_End)
            root.moveFocus(key === Qt.Key_Up || key === Qt.Key_End ? -1 : 1, key === Qt.Key_Home || key === Qt.Key_End);
        else if (key === Qt.Key_Left || key === Qt.Key_Right)
            rows.itemAt(root.currentIndex)?.focusAction(key === Qt.Key_Right);
        else
            return;
        event.accepted = true;
    }

    StyledFlickable {
        id: viewport
        anchors.fill: parent
        anchors.margins: root.padding
        contentWidth: width
        contentHeight: menuColumn.implicitHeight + (menuColumn.implicitHeight > height + 0.5 ? root.innerRadius : 0)
        interactive: contentOverflows
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds

        layer.enabled: visible && contentOverflows && root.innerRadius > 0 && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSpreadAtMin: 1
            maskThresholdMin: 0.5
            maskSource: roundedMask
            Rectangle {
                id: roundedMask
                visible: false
                layer.enabled: viewport.layer.enabled
                width: viewport.width
                height: viewport.height
                radius: root.innerRadius
                antialiasing: true
            }
        }

        ColumnLayout {
            id: menuColumn
            width: viewport.width - (viewport.contentOverflows ? M3Tokens.spacing.small : 0)
            spacing: M3Tokens.dp(2)

            Repeater {
                id: rows
                model: root.model

                delegate: Item {
                    id: entry
                    required property int index
                    required property var modelData
                    readonly property bool separator: modelData?.type === "separator"
                    readonly property bool selectable: !separator && modelData?.enabled !== false
                    readonly property bool selected: modelData?.active === true
                    readonly property color tone: modelData?.destructive ? M3Tokens.color.m3error
                        : selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface

                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitWidth: separator ? 0 : actions.implicitWidth
                    implicitHeight: separator ? M3Tokens.spacing.small + M3Tokens.size.divider : root.rowHeight

                    function focusAction(closeWindow) {
                        if (!entry.selectable)
                            return;
                        const target = closeWindow && closeButton.visible ? closeButton : mainButton;
                        target.forceActiveFocus(Qt.TabFocusReason);
                        root.reveal(entry.index);
                    }

                    Rectangle {
                        visible: entry.separator
                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - M3Tokens.padding.medium * 2)
                        height: M3Tokens.size.divider
                        color: M3Tokens.color.m3outlineVariant
                    }

                    RowLayout {
                        id: actions
                        anchors.fill: parent
                        visible: !entry.separator
                        spacing: M3Tokens.dp(2)

                        DockButton {
                            id: mainButton
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumWidth: 0
                            enabled: entry.selectable
                            opacity: enabled ? 1 : M3Tokens.stateOpacity.disabledContent
                            accessibleName: String(entry.modelData?.text ?? "")
                            implicitWidth: labelRow.implicitWidth + 2 * M3Tokens.padding.medium
                            implicitHeight: root.rowHeight
                            buttonRadius: root.innerRadius
                            buttonColor: entry.selected ? M3Tokens.color.m3secondaryContainer : "transparent"
                            accent: entry.tone
                            onClicked: root.activate(entry.modelData, false)
                            onActiveFocusChanged: if (activeFocus) root.reveal(entry.index)
                            onButtonHoveredChanged: if (buttonHovered) root.keyboardMode = false

                            RowLayout {
                                id: labelRow
                                anchors.fill: parent
                                anchors.leftMargin: M3Tokens.padding.medium
                                anchors.rightMargin: M3Tokens.padding.medium
                                spacing: M3Tokens.spacing.small

                                Loader {
                                    active: !entry.separator && (!!entry.modelData?.iconName || !!entry.modelData?.applicationId)
                                    visible: root.hasIcons
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredWidth: M3Tokens.size.iconS
                                    Layout.preferredHeight: M3Tokens.size.iconS
                                    sourceComponent: entry.modelData?.monochromeIcon ? symbol : themeIcon

                                    Component {
                                        id: symbol
                                        MaterialSymbol {
                                            text: entry.modelData?.iconName ?? ""
                                            iconSize: M3Tokens.size.iconS
                                            color: entry.tone
                                        }
                                    }
                                    Component {
                                        id: themeIcon
                                        ApplicationIcon {
                                            applicationId: entry.modelData?.applicationId ?? ""
                                            iconPath: entry.modelData?.iconName ?? ""
                                            fallbackSymbol: entry.modelData?.fallbackSymbol || ""
                                            ink: entry.tone
                                        }
                                    }
                                }

                                M3.Label {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: mainButton.accessibleName
                                    textFormat: Text.PlainText
                                    role: "labelLarge"
                                    emphasized: entry.selected
                                    color: entry.tone
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        DockButton {
                            id: closeButton
                            visible: !!entry.modelData?.closeAction
                            enabled: visible && entry.selectable
                            Layout.preferredWidth: root.rowHeight
                            Layout.preferredHeight: root.rowHeight
                            buttonRadius: root.innerRadius
                            accent: M3Tokens.color.m3error
                            accessibleName: I18n.tr("Close window") + " · " + mainButton.accessibleName
                            onClicked: root.activate(entry.modelData, true)
                            onActiveFocusChanged: if (activeFocus) root.reveal(entry.index)
                            onButtonHoveredChanged: if (buttonHovered) root.keyboardMode = false

                            MaterialSymbol {
                                anchors.centerIn: parent
                                iconSize: M3Tokens.size.iconXS
                                text: "close"
                                color: closeButton.buttonHovered || closeButton.activeFocus
                                    ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
                            }
                        }
                    }
                }
            }
        }
    }
}
