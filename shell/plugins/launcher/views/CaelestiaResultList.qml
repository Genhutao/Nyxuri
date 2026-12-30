pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import ".."
import qs.ui.m3 as M3

// Fork & Trim from references/caelestia/modules/launcher/AppList.qml
// Authentic Caelestia fluid tracking highlight (8% m3onSurface) + spring transitions + keyboard/mouse harmony.
Item {
    id: root

    required property var results
    required property int selectedIndex
    required property SpotlightStyle style
    property string query: ""
    property bool fileMode: false
    property bool commandList: false
    property bool unifiedSearch: false
    property bool controlHeld: false
    property bool quickKeys: false
    property bool hasMore: false
    property bool keyboardNavActive: false
    property bool _pointerSelecting: false
    property real viewportMaskRadius: M3Tokens.shape.large
    property real bottomSpacer: 0

    onSelectedIndexChanged: {
        if (!_pointerSelecting)
            keyboardNavActive = true;
    }

    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal revealRequested(int index)
    signal copyRequested(int index)
    signal moreRequested
    signal menuOpened
    signal menuClosed

    readonly property int count: listView.count

    // The menu is shared and created on demand. Bind actions to the original
    // path so an asynchronous result refresh cannot open a different file.
    Loader {
        id: contextMenu
        active: false
        property string path: ""
        readonly property int row: active ? root.results.findIndex(item => item.id === path) : -1
        onLoaded: item.popup()
        sourceComponent: Menu {
            parent: listView
            onOpened: root.menuOpened()
            onClosed: {
                root.menuClosed();
                contextMenu.active = false;
            }
            MenuItem {
                text: contextMenu.row >= 0 && root.results[contextMenu.row].program ? I18n.tr("Wine or default app…") : I18n.tr("Open")
                enabled: contextMenu.row >= 0
                onTriggered: root.activationRequested(contextMenu.row)
            }
            MenuItem {
                text: I18n.tr("Show in file manager")
                enabled: contextMenu.row >= 0
                onTriggered: root.revealRequested(contextMenu.row)
            }
            MenuItem {
                text: I18n.tr("Copy path")
                enabled: contextMenu.row >= 0
                onTriggered: root.copyRequested(contextMenu.row)
            }
        }
    }

    ListView {
        id: listView
        anchors.fill: parent
        clip: true
        readonly property real maskRadius: Math.min(root.viewportMaskRadius, width / 2, height / 2)
        layer.enabled: visible && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: listView.width
                height: listView.height
                color: "white"
                antialiasing: true
                topLeftRadius: listView.maskRadius
                topRightRadius: listView.maskRadius
                bottomLeftRadius: listView.maskRadius
                bottomRightRadius: listView.maskRadius
            }
        }
        spacing: root.style.resultRowSpacing
        model: root.results
        currentIndex: count ? root.selectedIndex : -1
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        interactive: !LauncherState.externalDragActive
        preferredHighlightBegin: 0
        preferredHighlightEnd: height
        highlightRangeMode: ListView.ApplyRange
        highlightFollowsCurrentItem: false
        function checkLoadMore() {
            if (!visible || !root.hasMore || contentY <= 0 || contentHeight - contentY - height > root.style.resultRowHeight * 3)
                return;
            const y = contentY;
            const before = count;
            root.moreRequested();
            if (root.results.length > before) {
                listView.forceLayout();
                listView.contentY = y;
            }
        }
        onContentYChanged: if (root.hasMore) Qt.callLater(listView.checkLoadMore)
        footer: Item {
            width: listView.width
            height: root.bottomSpacer
        }

        ScrollBar.vertical: StyledScrollBar {}
        WheelScrollController {
            flickable: listView
        }

        // Keep one tracking selection behind the row content.
        highlight: Rectangle {
            radius: listView.maskRadius
            color: M3Tokens.color.m3secondaryContainer
            y: listView.currentItem ? listView.currentItem.y : 0
            width: listView.width
            height: listView.currentItem ? listView.currentItem.height : 0
            visible: listView.currentItem !== null && root.selectedIndex >= 0

            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: M3Tokens.padding.extraSmall
                anchors.verticalCenter: parent.verticalCenter
                width: M3Tokens.size.focusRingOuter
                height: Math.min(parent.height / 2, M3Tokens.size.iconM)
                radius: width / 2
                color: M3Tokens.color.m3primary
            }

            Behavior on y {
                M3.SpatialAnim {
                    speed: M3Motion.normal
                }
            }

            Behavior on height {
                M3.SpatialAnim {
                    speed: M3Motion.fast
                }
            }
        }

        add: Transition {
            M3.EffectsAnim {
                speed: M3Motion.normal
                property: "opacity"
                from: 0
                to: 1
            }
        }

        displaced: Transition {
            M3.SpatialAnim {
                speed: M3Motion.fast
                property: "y"
            }
        }

        delegate: ExpressiveListItem {
            width: listView.width
            height: root.style.resultRowHeight
            cornerRadius: listView.maskRadius
            selected: index === root.selectedIndex
            query: root.query
            fileMode: root.fileMode
            commandList: root.commandList
            unifiedSearch: root.unifiedSearch
            controlHeld: root.controlHeld
            quickKeys: root.quickKeys
            hoverEnabled: !root.keyboardNavActive
            onSelectionRequested: idx => {
                root._pointerSelecting = true;
                root.keyboardNavActive = false;
                root.selectionRequested(idx);
                root._pointerSelecting = false;
            }
            onActivationRequested: idx => root.activationRequested(idx)
            onRevealRequested: idx => root.revealRequested(idx)
            onMenuRequested: idx => {
                if (!root.fileMode || !root.results[idx]) return;
                contextMenu.path = root.results[idx].id;
                contextMenu.active = true;
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: root.keyboardNavActive
        onPositionChanged: root.keyboardNavActive = false
    }
}
