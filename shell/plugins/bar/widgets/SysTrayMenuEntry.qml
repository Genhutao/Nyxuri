pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.commons
import qs.ui
import qs.services
import "../common"
import "../components"

// One row for a live D-Bus entry or a local bar action. Never reinterpret
// an entry label as markup, a command, or a Material Symbol.
BarAction {
    id: root

    property QsMenuEntry menuEntry: null
    property var localAction: null
    property var widgetBar: null
    property var widgetEntry: null
    property bool forceIconColumn: false
    property bool forceSpecialInteractionColumn: false
    readonly property bool local: root.localAction !== null
    readonly property bool separator: root.local ? root.localAction.type === "separator" : !!root.menuEntry?.isSeparator
    readonly property bool hasSubmenu: !root.local && !!root.menuEntry?.hasChildren
    readonly property string labelText: String(root.local ? root.localAction.text ?? "" : root.menuEntry?.text ?? "")
    readonly property string iconName: String(root.local ? root.localAction.iconName ?? "" : root.menuEntry?.icon ?? "")
    readonly property bool hasIcon: root.iconName.length > 0
    readonly property bool hasSpecialInteraction: !!root.menuEntry && root.menuEntry.buttonType !== QsMenuButtonType.None
    readonly property bool selectable: !root.separator && (root.local
        ? root.localAction.enabled !== false && typeof root.localAction.action === "function"
        : !!root.menuEntry && root.menuEntry.enabled !== false)
    readonly property bool back: root.local && root.localAction.back === true
    readonly property real glyphSize: Math.min(M3Tokens.dp(32), Math.round(M3Tokens.dp(20) * BarScale.iconFor(root.widgetBar, root.widgetEntry)))
    readonly property color ink: root.local && root.localAction.destructive ? M3Tokens.color.m3error : M3Tokens.color.m3onSurface

    signal dismiss()
    signal openSubmenu(handle: QsMenuHandle)

    accessibleName: root.labelText
    Accessible.role: Accessible.MenuItem
    Accessible.checkable: root.hasSpecialInteraction
    Accessible.checked: root.hasSpecialInteraction && root.menuEntry.checkState === Qt.Checked
    Accessible.ignored: root.separator
    enabled: root.selectable
    activateOnPress: root.back
    opacity: root.separator || root.enabled ? 1 : M3Tokens.stateOpacity.disabledContent
    surfaceColor: root.separator ? M3Tokens.color.m3outlineVariant : "transparent"
    stateLayerColor: root.local && root.localAction.destructive ? root.ink : M3Tokens.color.m3primary
    motionGlyph: root.hasIcon ? iconSlot : null
    implicitWidth: root.separator ? 0 : row.implicitWidth + horizontalPadding * 2
    implicitHeight: root.separator ? M3Tokens.size.divider : Math.max(M3Tokens.size.controlS, row.implicitHeight + M3Tokens.padding.small * 2)
    Layout.topMargin: root.separator ? M3Tokens.spacing.extraSmall : 0
    Layout.bottomMargin: root.separator ? M3Tokens.spacing.extraSmall : 0
    Layout.minimumWidth: 0
    Layout.fillWidth: true

    function invoke(): void {
        if (!root.enabled || !root.selectable)
            return;
        if (root.hasSubmenu) {
            root.openSubmenu(root.menuEntry);
            return;
        }
        if (root.local) {
            const action = root.localAction.action;
            if (!root.back)
                root.dismiss();
            action();
            return;
        }
        root.menuEntry.triggered();
        root.dismiss();
    }
    onClicked: root.invoke()

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: root.horizontalPadding
        spacing: M3Tokens.spacing.small
        visible: !root.separator

        Item {
            visible: root.hasSpecialInteraction || root.forceSpecialInteractionColumn
            implicitWidth: root.glyphSize
            implicitHeight: root.glyphSize
            Loader {
                anchors.centerIn: parent
                active: root.hasSpecialInteraction
                sourceComponent: MaterialSymbol {
                    color: M3Tokens.color.m3primary
                    text: {
                        const check = root.menuEntry?.checkState ?? Qt.Unchecked;
                        if (root.menuEntry?.buttonType === QsMenuButtonType.RadioButton)
                            return check === Qt.Checked ? "radio_button_checked" : "radio_button_unchecked";
                        return check === Qt.PartiallyChecked ? "indeterminate_check_box"
                                : check === Qt.Checked ? "check_box" : "check_box_outline_blank";
                    }
                    iconSize: root.glyphSize
                }
            }
        }

        Item {
            id: iconSlot
            visible: root.hasIcon || root.forceIconColumn
            implicitWidth: root.glyphSize
            implicitHeight: root.glyphSize
            scale: root.motionAllowed ? root.renderedSymbolScale : 1

            Loader {
                anchors.centerIn: parent
                active: root.hasIcon
                sourceComponent: root.local ? (root.localAction.monochromeIcon ? glyph : applicationIcon) : themeIcon
            }
            Component {
                id: glyph
                MaterialSymbol {
                    text: root.iconName
                    iconSize: root.glyphSize
                    color: root.ink
                }
            }
            Component {
                id: applicationIcon
                ApplicationIcon {
                    iconName: root.iconName
                    implicitSize: root.glyphSize
                    ink: root.ink
                }
            }
            Component {
                id: themeIcon
                IconImage {
                    asynchronous: true
                    source: root.iconName
                    implicitSize: root.glyphSize
                    mipmap: true
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.labelText
            textFormat: Text.PlainText
            maximumLineCount: 1
            elide: Text.ElideRight
            color: root.ink
            font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * BarScale.fontForPopup(root.widgetBar, root.widgetEntry)
            font.family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
            font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)
        }
        MaterialSymbol {
            visible: root.hasSubmenu
            color: root.ink
            text: "chevron_right"
            iconSize: root.glyphSize
        }
    }
}
