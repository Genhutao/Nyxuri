pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

M3.Surface {
    id: root

    property string currentPath: "/"
    property bool pathEditing: false
    property string pathDraft: ""
    property bool showHiddenFiles: false
    property var breadcrumbModel: null
    readonly property alias pathEditor: pathEditorField

    signal navigateUpRequested
    signal pathDraftEdited(string value)
    signal pathCommitRequested
    signal pathCancelRequested
    signal beginEditingRequested
    signal hiddenFilesToggled
    signal breadcrumbRequested(string path)

    function revealCurrent() {
        breadcrumbFlick.revealCurrent();
    }

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: Math.max(M3Tokens.dp(54), M3Tokens.size.touchTarget + M3Tokens.dp(6),
        M3Tokens.scaledSize(22) + M3Tokens.dp(20))
    radius: M3Tokens.shape.full
    tonalElevation: 3
    border.width: M3Tokens.surfaceBorders ? M3Tokens.size.divider : 0
    border.color: M3Tokens.surfaceBorder("transparent")

    RowLayout {
        anchors.fill: parent
        anchors.margins: M3Tokens.dp(7)
        spacing: M3Tokens.spacing.small

        FilePickerToolButton {
            iconName: "arrow_upward"
            tooltipText: I18n.tr("Up one level")
            enabled: root.currentPath !== "/"
            onClicked: root.navigateUpRequested()
        }

        M3.Surface {
            id: pathBar

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.fillHeight: true
            radius: M3Tokens.shape.full
            tonalElevation: 4

            Item {
                anchors.fill: parent
                visible: !root.pathEditing

                Flickable {
                    id: breadcrumbFlick

                    function revealCurrent() {
                        contentX = Math.max(0, contentWidth - width);
                    }

                    function revealButton(button) {
                        const x = button.mapToItem(contentItem, 0, 0).x;
                        if (x < contentX)
                            contentX = Math.max(0, x);
                        else if (x + button.width > contentX + width)
                            contentX = x + button.width - width;
                    }

                    anchors.fill: parent
                    anchors.leftMargin: M3Tokens.spacing.small
                    anchors.rightMargin: M3Tokens.spacing.small
                    contentWidth: breadcrumbRow.implicitWidth
                    contentHeight: height
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    interactive: contentWidth > width
                    clip: true

                    onContentWidthChanged: Qt.callLater(revealCurrent)
                    onWidthChanged: Qt.callLater(revealCurrent)

                    Row {
                        id: breadcrumbRow

                        height: breadcrumbFlick.height
                        spacing: M3Tokens.dp(2)

                        Repeater {
                            model: root.breadcrumbModel

                            delegate: Row {
                                id: breadcrumbEntry

                                required property int index
                                required property string label
                                required property string path
                                required property string iconName
                                readonly property bool current: index === root.breadcrumbModel.count - 1

                                height: breadcrumbRow.height
                                spacing: M3Tokens.dp(2)

                                M3.Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: breadcrumbEntry.index > 0
                                    text: "/"
                                    role: "bodySmall"
                                    fontKind: "mono"
                                    color: M3Tokens.color.m3onSurfaceVariant
                                    Accessible.ignored: true
                                }

                                BreadcrumbButton {
                                    anchors.verticalCenter: parent.verticalCenter
                                    label: breadcrumbEntry.label
                                    path: breadcrumbEntry.path
                                    iconName: breadcrumbEntry.iconName
                                    current: breadcrumbEntry.current
                                }
                            }
                        }

                        Item {
                            width: Math.max(M3Tokens.spacing.medium, breadcrumbFlick.width - x)
                            height: breadcrumbRow.height

                            HoverHandler {
                                cursorShape: Qt.IBeamCursor
                            }
                            TapHandler {
                                onTapped: root.beginEditingRequested()
                            }
                        }
                    }
                }
            }

            TextField {
                id: pathEditorField

                anchors.fill: parent
                visible: root.pathEditing
                text: root.pathDraft
                leftPadding: M3Tokens.dp(14)
                rightPadding: M3Tokens.dp(14)
                topPadding: 0
                bottomPadding: 0
                selectByMouse: true
                selectedTextColor: M3Tokens.color.m3onSecondaryContainer
                selectionColor: M3Tokens.color.m3secondaryContainer
                color: M3Tokens.color.m3onSurface
                verticalAlignment: TextInput.AlignVCenter
                renderType: M3Tokens.font.renderType
                font.family: M3Tokens.font.mono
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.hintingPreference: M3Tokens.font.hintingPreference
                Accessible.name: I18n.tr("Edit path")

                background: Rectangle {
                    radius: M3Tokens.shape.full
                    color: M3Tokens.color.m3surfaceContainerHighest

                    M3.FocusIndicator {
                        active: pathEditorField.activeFocus
                        radius: parent.height / 2
                        inset: true
                    }
                }

                onTextEdited: root.pathDraftEdited(text)
                onAccepted: root.pathCommitRequested()

                Keys.onEscapePressed: event => {
                    root.pathCancelRequested();
                    event.accepted = true;
                }
            }
        }

        FilePickerToolButton {
            iconName: root.showHiddenFiles ? "visibility_off" : "visibility"
            tooltipText: root.showHiddenFiles ? I18n.tr("Hide hidden files") : I18n.tr("Show hidden files")
            active: root.showHiddenFiles
            toggleable: true
            onClicked: root.hiddenFilesToggled()
        }
    }

    component BreadcrumbButton: FilePickerButton {
        id: breadcrumbButton

        required property string path
        property string iconName: ""
        property bool current: false

        implicitWidth: Math.min(Math.max(M3Tokens.size.touchTarget, breadcrumbFlick.width - M3Tokens.spacing.medium),
            Math.max(M3Tokens.size.touchTarget, crumbText.implicitWidth + M3Tokens.dp(22)
                + (iconName === "" ? 0 : M3Tokens.size.iconXS + M3Tokens.dp(6))))
        implicitHeight: Math.min(breadcrumbRow.height, Math.max(M3Tokens.dp(36), M3Tokens.scaledSize(22) + M3Tokens.spacing.small))
        chosen: current
        radius: M3Tokens.shape.medium
        Accessible.description: current ? I18n.tr("Edit path") : path
        onFocusChanged: if (focus) breadcrumbFlick.revealButton(breadcrumbButton)
        onClicked: {
            if (current)
                root.beginEditingRequested();
            else
                root.breadcrumbRequested(path);
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: breadcrumbButton.width < M3Tokens.dp(104) ? M3Tokens.dp(6) : M3Tokens.dp(10)
            anchors.rightMargin: anchors.leftMargin
            spacing: M3Tokens.dp(6)

            MaterialSymbol {
                visible: breadcrumbButton.iconName !== ""
                    && parent.width >= crumbText.implicitWidth + M3Tokens.size.iconXS + M3Tokens.dp(6)
                text: breadcrumbButton.iconName
                iconSize: M3Tokens.size.iconXS
                fill: 1
                color: breadcrumbButton.ink
            }

            M3.Label {
                id: crumbText
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                role: "bodySmall"
                emphasized: breadcrumbButton.current
                textFormat: Text.PlainText
                text: breadcrumbButton.label
                color: breadcrumbButton.ink
                elide: Text.ElideMiddle
                maximumLineCount: 1
                horizontalAlignment: Text.AlignHCenter
            }
        }

        PopupToolTip {
            extraVisibleCondition: breadcrumbButton.hovered && (breadcrumbButton.current || crumbText.truncated)
            text: breadcrumbButton.current ? I18n.tr("Edit path") + "  Ctrl+L" : breadcrumbButton.path
            textFormat: Text.PlainText
        }
    }
}
