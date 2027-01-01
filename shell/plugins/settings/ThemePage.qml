pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Keep the tabs independent. A deep link instantiates just its own
// controls, including expensive font/icon discovery only on the desktop tab.
NexusPageBase {
    id: root

    title: {
        const pageTitle = SpotlightCatalog.title("theme");
        if (!root.iconTabs)
            return pageTitle;
        const fullTitle = pageTitle + " · " + root.shortTabName;
        const backSpace = root.showCompactBack || root.isSubPage
            ? M3Tokens.dp(40) + M3Tokens.padding.medium : 0;
        return titleFont.advanceWidth(fullTitle) > root.cappedWidth - backSpace ? root.shortTabName : fullTitle;
    }

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    property var pendingDeleteTemplate: null
    property string activeTab: "styles"
    property string _requestedTab: "styles"
    property string _outgoingTab: ""
    onTabMixChanged: if (tabMix === 1) root._outgoingTab = ""
    property bool _ready: false
    property bool _templatesActivated: false

    readonly property var tabOptions: [
        {
            "label": I18n.tr("Styles"),
            "icon": "style",
            "value": "styles"
        },
        {
            "label": I18n.tr("Spatial"),
            "icon": "view_in_ar",
            "value": "spatial"
        },
        {
            "label": I18n.tr("Colors"),
            "icon": "palette",
            "value": "colors"
        },
        {
            "label": I18n.tr("Surfaces & Motion"),
            "icon": "animation",
            "value": "surfaces"
        },
        {
            "label": I18n.tr("Desktop & Fonts"),
            "icon": "tune",
            "value": "desktop"
        },
        {
            "label": I18n.tr("Templates"),
            "icon": "dashboard_customize",
            "value": "templates"
        }
    ]

    readonly property int activeTabIndex: {
        for (let i = 0; i < root.tabOptions.length; ++i) {
            if (root.tabOptions[i].value === root._requestedTab)
                return i;
        }
        return 0;
    }

    readonly property string shortTabName: root.activeTab === "surfaces" ? I18n.tr("Motion")
        : root.activeTab === "desktop" ? I18n.tr("Desktop") : root.tabOptions[root.activeTabIndex].label
    readonly property real labelWidth: root.tabOptions.reduce((sum, tab) =>
        sum + Math.ceil(tabFont.advanceWidth(tab.label)) + M3Tokens.dp(32) + M3Tokens.dp(2), 0)
    readonly property bool iconTabs: root.labelWidth + M3Tokens.spacing.small > pageColumn.width
    readonly property bool labelTabs: !root.iconTabs && root.labelWidth + root.tabOptions.length * M3Tokens.dp(28)
        + M3Tokens.spacing.small > pageColumn.width
    readonly property var visibleTabs: root.tabOptions.map(tab => ({
        label: root.iconTabs ? "" : tab.label,
        accessibleName: tab.label,
        icon: root.labelTabs ? "" : tab.icon
    }))
    readonly property FontMetrics titleFont: FontMetrics {
        font.family: M3Tokens.font.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
        font.weight: M3Tokens.type.emphasized.titleLarge.weight
    }
    readonly property FontMetrics tabFont: FontMetrics {
        font.family: M3Tokens.font.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.size)
        font.weight: M3Tokens.type.baseline.labelLarge.weight
        font.letterSpacing: M3Tokens.type.baseline.labelLarge.tracking
    }

    function showTab(tab, immediate = false) {
        const valid = tab === "styles" || tab === "spatial" || tab === "surfaces" || tab === "desktop" || tab === "templates" ? tab : "colors";
        if (valid === root._requestedTab && !immediate)
            return;
        if (valid !== "templates" && templatesTabLoader.item)
            templatesTabLoader.item.dismissAddForm();
        if (desktopTab.item)
            desktopTab.item.closeChildWindows();
        if (stylesTab.item)
            stylesTab.item.closeChildWindows();
        if (spatialTab.item)
            spatialTab.item.closeChildWindows();

        const previousIndex = root.activeTabIndex;
        root._requestedTab = valid;
        Qt.callLater(root.revealTab);
        if (immediate || !root._ready) {
            // Search resolves anchors synchronously, even during a turn.
            root.finishTab();
            root.commitTab();
        } else if (valid === root.activeTab) {
            root.settleTab();
        } else {
            root.presentTab(root.activeTabIndex > previousIndex ? 1 : -1, root.commitTab);
        }
    }

    function commitTab() {
        if (root.activeTab === root._requestedTab)
            return;
        if (root._requestedTab === "templates")
            root._templatesActivated = true;
        root._outgoingTab = root.tabMix < 1 ? root.activeTab : "";
        root.activeTab = root._requestedTab;
        root.flickable.cancelFlick();
        root.flickable.contentY = root.flickable.originY;
        Qt.callLater(root.revealTab);
    }

    function revealTab() {
        if (tabScroll)
            tabScroll.revealItem(themeTabBar.segmentItemAt(root.activeTabIndex), M3Tokens.spacing.small);
    }

    function revealControl(item) {
        if (!item || !root._ready)
            return;
        const flick = root.flickable;
        const inset = M3Tokens.padding.small;
        const top = item.mapToItem(flick.contentItem, 0, 0).y;
        const bottom = top + item.height;
        if (top < flick.contentY + inset)
            flick.contentY = Math.max(flick.originY - flick.topMargin, top - inset);
        else if (bottom > flick.contentY + flick.height - inset)
            flick.contentY = Math.min(flick.originY + flick.contentHeight + flick.bottomMargin - flick.height, bottom + inset - flick.height);
    }

    function revealFocusedControl() {
        const focused = root.Window.window?.activeFocusItem;
        if (!root._ready || !focused || !focused.visible || root.flickable.dragging)
            return;
        for (let item = focused; item; item = item.parent) {
            if (item === themeTabBar)
                tabScroll.revealItem(focused, M3Tokens.spacing.small);
            if (item === root.flickable.contentItem) {
                root.revealControl(focused);
                break;
            }
        }
    }

    function tabForAnchor(anchorId) {
        if (!anchorId || anchorId === "theme" || anchorId === "theme.section.styles"
                || anchorId === "theme.section.style-export")
            return "styles";
        if (anchorId === "theme.section.spatial" || anchorId === "theme.section.detail-motion"
                || anchorId === "theme.section.interaction-share")
            return "spatial";
        if (anchorId === "theme.section.matugen-template-generation")
            return "templates";
        if (anchorId === "theme.section.m3-expressive"
                || anchorId === "theme.section.readability"
                || anchorId === "theme.section.transparency-and-blur"
                || anchorId === "theme.section.surfaces")
            return "surfaces";
        if (anchorId === "theme.section.profile"
                || anchorId === "theme.section.lock-screen"
                || anchorId === "theme.section.cursor-theme"
                || anchorId === "theme.section.icon-theme"
                || anchorId === "theme.section.fonts")
            return "desktop";
        return "colors";
    }

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id.indexOf("theme.section.") === 0)
            root.showTab(root.tabForAnchor(id), true);
    }

    function openSearchPath(path, serial) {
        const targetId = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        const nextTab = root.tabForAnchor(targetId);
        root.showTab(nextTab, true);
        if (nextTab === "templates" && !templatesTabLoader.item)
            return "loading";
        return "ready";
    }

    function requestTemplateDeletion(template) {
        root.pendingDeleteTemplate = template;
        templateDialog.open();
    }

    function closeChildWindows() {
        if (desktopTab.item)
            desktopTab.item.closeChildWindows();
        if (stylesTab.item)
            stylesTab.item.closeChildWindows();
        if (spatialTab.item)
            spatialTab.item.closeChildWindows();
        if (templatesTabLoader.item)
            templatesTabLoader.item.closeChildWindows();
        templateDialog.close();
    }

    Component.onCompleted: {
        root.syncTabFromSearch();
        root._ready = true;
        Qt.callLater(root.revealTab);
    }

    Component.onDestruction: deferredThemeScanTimer.stop()

    component PreviewSegmentGroup: Item {
        id: previewGroup

        property bool selected: false
        property bool darkPreview: false
        // Fixed schematic thumbnail fills so Light stays light in dark mode and vice versa.
        property color normalFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.36, 1) : Qt.hsla(0.75, 0.04, 0.87, 1)
        property color selectedFill: M3Tokens.color.m3primary
        property color checkColor: M3Tokens.color.m3onPrimary

        implicitWidth: M3Tokens.dp(260)
        implicitHeight: M3Tokens.dp(34)

        readonly property real gap: M3Tokens.dp(3)
        readonly property real firstWidth: Math.round(width * 0.315)
        readonly property real middleWidth: Math.round(width * 0.34)
        readonly property real lastWidth: width - firstWidth - middleWidth - gap * 2

        Rectangle {
            x: 0
            y: 0
            width: previewGroup.firstWidth
            height: previewGroup.height
            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            color: previewGroup.selected ? previewGroup.selectedFill : previewGroup.normalFill
            opacity: previewGroup.selected ? 1 : 0.82
            antialiasing: true

            MaterialSymbol {
                anchors.centerIn: parent
                text: "check"
                iconSize: M3Tokens.dp(16)
                fill: 1
                color: previewGroup.checkColor
                visible: previewGroup.selected
            }
        }

        Rectangle {
            x: previewGroup.firstWidth + previewGroup.gap
            y: 0
            width: previewGroup.middleWidth
            height: previewGroup.height
            radius: M3Tokens.shape.extraSmall
            color: previewGroup.normalFill
            opacity: 0.82
            antialiasing: true
        }

        Rectangle {
            x: previewGroup.firstWidth + previewGroup.middleWidth + previewGroup.gap * 2
            y: 0
            width: previewGroup.lastWidth
            height: previewGroup.height
            topLeftRadius: M3Tokens.shape.extraSmall
            bottomLeftRadius: M3Tokens.shape.extraSmall
            topRightRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            bottomRightRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            color: previewGroup.normalFill
            opacity: 0.82
            antialiasing: true
        }
    }

    component ThemePreviewCard: M3.Surface {
        id: themeCard

        required property string mode
        required property string title
        property bool darkPreview: false
        readonly property bool active: PersonalizationConfig.themeMode === mode
        readonly property color selectedAccent: M3Tokens.color.m3primary
        readonly property color selectedOnAccent: M3Tokens.color.m3onPrimary
        readonly property color previewSurface: darkPreview ? Qt.hsla(0.75, 0.04, 0.17, 1) : Qt.hsla(0.95, 0.12, 0.98, 1)
        readonly property color avatarFill: darkPreview ? Qt.hsla(0.75, 0.03, 0.52, 1) : Qt.hsla(0.75, 0.04, 0.87, 1)
        readonly property color placeholderFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.55, 1) : Qt.hsla(0.75, 0.04, 0.86, 1)
        readonly property color placeholderAltFill: darkPreview ? Qt.hsla(0.75, 0.03, 0.45, 1) : Qt.hsla(0.75, 0.04, 0.82, 1)
        readonly property color waveFill: active ? selectedAccent : (darkPreview ? Qt.hsla(0.75, 0.04, 0.54, 1) : Qt.hsla(0.75, 0.04, 0.80, 1))
        readonly property color trackFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.42, 1) : Qt.hsla(0.75, 0.04, 0.83, 1)
        readonly property color labelText: active ? selectedOnAccent : M3Tokens.color.m3onSurface

        signal clicked

        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.name: title
        Accessible.checked: active
        Accessible.checkable: true
        Accessible.onPressAction: themeCard.clicked()
        Keys.onSpacePressed: themeCard.clicked()
        Keys.onReturnPressed: themeCard.clicked()
        Keys.onEnterPressed: themeCard.clicked()
        onActiveFocusChanged: if (activeFocus) root.revealControl(themeCard)
        Layout.minimumWidth: 0
        Layout.preferredWidth: M3Tokens.dp(288)
        Layout.preferredHeight: Math.max(M3Tokens.dp(176), M3Tokens.scaledSize(136))
        Layout.fillWidth: true
        surfaceColor: active ? selectedAccent : M3Tokens.color.m3surfaceContainer
        readonly property bool showPress: cardMouse.pressed && M3Motion.pressScale > 0 && M3Motion.detailActiveFor(themeCard)
        radius: showPress ? M3Tokens.shape.medium : M3Tokens.shape.largeIncreased
        scale: showPress ? 1 - 0.015 * M3Motion.pressScale : 1

        Behavior on scale {
            enabled: M3Motion.pressScale > 0 && M3Motion.detailActiveFor(themeCard)
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        M3.Label {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.max(M3Tokens.dp(36), M3Tokens.scaledSize(24))
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            role: "labelLarge"
            emphasized: themeCard.active
            text: themeCard.title
            color: themeCard.labelText
        }

        Rectangle {
            id: previewPane

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: M3Tokens.padding.medium
            anchors.rightMargin: M3Tokens.padding.medium
            anchors.topMargin: M3Tokens.padding.medium
            anchors.bottomMargin: Math.max(M3Tokens.dp(38), M3Tokens.scaledSize(28))
            radius: M3Tokens.innerRadius(M3Tokens.shape.largeIncreased, M3Tokens.padding.medium)
            color: themeCard.previewSurface

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: M3Tokens.padding.medium
                spacing: M3Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    Rectangle {
                        visible: previewPane.width >= M3Tokens.dp(152)
                        Layout.preferredWidth: M3Tokens.dp(40)
                        Layout.preferredHeight: M3Tokens.dp(40)
                        radius: M3Tokens.shape.full
                        color: themeCard.avatarFill
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: M3Tokens.spacing.extraSmall

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.rightMargin: Math.min(M3Tokens.dp(24), previewPane.width * 0.12)
                            Layout.preferredHeight: M3Tokens.dp(14)
                            radius: M3Tokens.shape.extraSmall
                            color: themeCard.placeholderFill
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.rightMargin: Math.min(M3Tokens.dp(56), previewPane.width * 0.26)
                            Layout.preferredHeight: M3Tokens.dp(12)
                            radius: M3Tokens.shape.extraSmall
                            color: themeCard.placeholderAltFill
                        }
                    }
                }

                MiniMaterialWaveLine {
                    Layout.fillWidth: true
                    Layout.preferredHeight: M3Tokens.dp(18)
                    waveColor: themeCard.waveFill
                    trackColor: themeCard.trackFill
                    trackOpacity: themeCard.darkPreview ? 0.42 : 0.54
                    wavePortion: 0.72
                    phaseDuration: 1600
                    flowing: themeCard.active && root.presentationActive && !root.flickable.moving
                    endDotColor: themeCard.waveFill
                }

                Item {
                    Layout.fillHeight: true
                }

                PreviewSegmentGroup {
                    Layout.fillWidth: true
                    Layout.preferredHeight: M3Tokens.dp(30)
                    selected: themeCard.active
                    darkPreview: themeCard.darkPreview
                    selectedFill: themeCard.selectedAccent
                    checkColor: themeCard.selectedOnAccent
                }
            }
        }

        M3.StateLayer {
            id: cardState
            anchors.fill: parent
            focused: themeCard.activeFocus
            focusInset: true
            color: themeCard.active ? themeCard.selectedOnAccent : M3Tokens.color.m3onSurface
            hovered: cardMouse.containsMouse
            pressed: cardMouse.pressed
        }

        MouseArea {
            id: cardMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => cardState.startRipple(mouse.x, mouse.y)
            onReleased: cardState.finishRipple()
            onCanceled: cardState.clearRipple()
            onClicked: themeCard.clicked()
        }
    }

    Item {
        id: contentRoot

        width: parent.width
        implicitHeight: pageColumn.implicitHeight
        // Resize, density and type changes can reflow a focused row after
        // the focus signal. Recheck using its final, polished coordinates.
        onImplicitHeightChanged: if (root._ready) Qt.callLater(root.revealFocusedControl)

        Connections {
            target: root.flickable
            function onHeightChanged() {
                if (root._ready)
                    Qt.callLater(root.revealFocusedControl);
            }
        }

        Connections {
            target: SettingsSearch
            function onSearchTargetChanged() {
                root.syncTabFromSearch();
            }
        }

        Timer {
            id: deferredThemeScanTimer
            interval: 250
            repeat: false
            onTriggered: if (desktopTab.active) IconThemeService.ensureAvailableThemes()
        }

        ColumnLayout {
            id: pageColumn

            anchors.left: parent.left
            anchors.leftMargin: Math.max(0, (contentRoot.width - root.cappedWidth) / 2)
            anchors.top: parent.top
            width: Math.max(0, Math.min(root.cappedWidth, contentRoot.width - M3Tokens.spacing.medium))
            spacing: M3Tokens.spacing.medium

            RowLayout {
                id: tabStrip

                readonly property bool overflow: themeTabBar.implicitWidth > width + 0.5
                Layout.topMargin: M3Tokens.padding.extraSmall
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.extraSmall

                M3.IconButton {
                    visible: tabStrip.overflow
                    enabled: root.activeTabIndex > 0
                    size: "s"
                    icon: "chevron_left"
                    accessibleName: I18n.tr("Previous tab")
                    onClicked: root.showTab(root.tabOptions[root.activeTabIndex - 1].value)
                }

                HorizontalFadeFlickable {
                    id: tabScroll

                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: themeTabBar.implicitHeight
                    contentWidth: themeTabBar.implicitWidth
                    contentHeight: height
                    interactive: horizontalOverflow
                    onWidthChanged: Qt.callLater(root.revealTab)
                    onContentWidthChanged: Qt.callLater(root.revealTab)

                    M3.ButtonGroup {
                        id: themeTabBar

                        variant: "connected"
                        size: root.iconTabs ? "xs" : "s"
                        buttonVariant: "tonal"
                        selectionMode: "single"
                        selectionRequired: true
                        model: root.visibleTabs
                        onItemClicked: idx => root.showTab(String(root.tabOptions[idx].value))
                        Binding {
                            target: themeTabBar
                            property: "selectedIndex"
                            value: root.activeTabIndex
                        }
                    }

                    Connections {
                        target: root.Window.window
                        function onActiveFocusItemChanged() {
                            root.revealFocusedControl();
                        }
                    }
                }

                M3.IconButton {
                    visible: tabStrip.overflow
                    enabled: root.activeTabIndex < root.tabOptions.length - 1
                    size: "s"
                    icon: "chevron_right"
                    accessibleName: I18n.tr("Next tab")
                    onClicked: root.showTab(root.tabOptions[root.activeTabIndex + 1].value)
                }
            }

            // Stack only the incoming and retiring controls in the same
            // rectangle. The tab strip and scroll viewport keep their size.
            Item {
                id: deck
                Layout.fillWidth: true
                implicitHeight: Math.max(stylesTab.implicitHeight, spatialTab.implicitHeight,
                    colorsTab.implicitHeight, surfacesTab.implicitHeight, desktopTab.implicitHeight,
                    templatesPanel.visible ? templatesPanel.implicitHeight : 0)

                function portionFor(key) {
                    if (key === root.activeTab)
                        return root._outgoingTab ? root.tabMix : 1;
                    return key === root._outgoingTab ? 1 - root.tabMix : 0;
                }

                component TabPanel: PageSlice {
                    id: tab
                    required property string key
                    property alias sourceComponent: loader.sourceComponent
                    readonly property alias active: loader.active
                    readonly property alias item: loader.item
                    signal loaded
                    width: deck.width
                    // Incubate only the requested destination during lift.
                    // While two faces overlap, defer any third request.
                    readonly property bool preparing: root._requestedTab === key && root.activeTab !== key
                        && (!root._outgoingTab || root._outgoingTab === root.activeTab)
                    readonly property bool ready: root.activeTab === key && loader.status === Loader.Ready
                    onReadyChanged: if (ready) tab.loaded()
                    implicitHeight: root.activeTab === key || root._outgoingTab === key ? loader.implicitHeight : 0
                    visible: root.activeTab === key || root._outgoingTab === key || preparing
                    warming: preparing
                    enabled: root.activeTab === key && root._requestedTab === key
                    portion: deck.portionFor(key)
                    fromEnd: root.activeTab === key ? root.tabForward : !root.tabForward

                    Loader {
                        id: loader
                        width: parent.width
                        asynchronous: tab.preparing
                        active: root._ready && (root.activeTab === tab.key || root._outgoingTab === tab.key || tab.preparing)
                    }
                }

                TabPanel {
                    id: stylesTab
                    key: "styles"
                    onLoaded: SettingsSearch.retrySearch()
                    sourceComponent: ThemeStylesTab {
                        onCustomize: root.showTab("surfaces")
                        onRevealRequested: target => root.revealControl(target)
                    }
                }

                TabPanel {
                    id: spatialTab
                    key: "spatial"
                    onLoaded: SettingsSearch.retrySearch()
                    sourceComponent: ThemeSpatialTab {
                        onRevealRequested: target => root.revealControl(target)
                    }
                }

                TabPanel {
                    id: colorsTab
                    key: "colors"
                    onLoaded: SettingsSearch.retrySearch()
                    sourceComponent: ColumnLayout {
                        spacing: M3Tokens.dp(2)

                        InlineStatusBanner {
                            Layout.fillWidth: true
                            visible: UiPreferences.systemThemeLastError !== ""
                            tone: "error"
                            message: I18n.tr("Unable to sync the system color scheme")
                            PopupToolTip {
                                extraVisibleCondition: systemThemeErrorHover.hovered
                                text: UiPreferences.systemThemeLastError
                            }
                            HoverHandler {
                                id: systemThemeErrorHover
                            }
                        }

                        RowLayout {
                            Layout.topMargin: M3Tokens.padding.extraSmall
                            Layout.bottomMargin: M3Tokens.padding.small
                            Layout.fillWidth: true
                            spacing: M3Tokens.spacing.medium

                            ThemePreviewCard {
                                title: I18n.tr("Light")
                                mode: "light"
                                darkPreview: false
                                onClicked: ThemeService.setThemeMode("light")
                            }

                            ThemePreviewCard {
                                title: I18n.tr("Dark")
                                mode: "dark"
                                darkPreview: true
                                onClicked: ThemeService.setThemeMode("dark")
                            }
                        }

                        ThemeColorSchemeSection {}
                    }
                }

                TabPanel {
                    id: surfacesTab
                    key: "surfaces"
                    onLoaded: {
                        CompositorDriver.refreshConfig();
                        SettingsSearch.retrySearch();
                    }
                    sourceComponent: ColumnLayout {
                        spacing: M3Tokens.dp(2)

                        ThemeMotionSection {}

                        ThemeTransparencySection {}

                        ThemeSurfacesSection {}
                    }
                }

                TabPanel {
                    id: desktopTab
                    key: "desktop"
                    onLoaded: {
                        CompositorDriver.refreshConfig();
                        deferredThemeScanTimer.restart();
                        SettingsSearch.retrySearch();
                    }
                    sourceComponent: ColumnLayout {
                        function closeChildWindows() {
                            profileSection.closeChildWindows();
                        }

                        spacing: M3Tokens.dp(2)

                        ThemeProfileSection {
                            id: profileSection
                            parentModal: root.parentModal
                        }

                        ThemeSystemAppearanceSection {}

                        ThemeFontsSection {}
                    }
                }

                // Preserve any open template editor until the settings page closes.
                PageSlice {
                    id: templatesPanel
                    width: parent.width
                    enabled: root.activeTab === "templates"
                    visible: enabled || root._outgoingTab === "templates"
                    portion: deck.portionFor("templates")
                    fromEnd: root.activeTab === "templates" ? root.tabForward : !root.tabForward
                    implicitHeight: templatesTabLoader.item ? templatesTabLoader.item.implicitHeight : 0

                    SettingsSearchAnchor {
                        target: templatesTabLoader
                        anchorId: "theme.section.matugen-template-generation"
                    }

                    Loader {
                        id: templatesTabLoader

                        active: root.activeTab === "templates" || root._templatesActivated
                        visible: templatesPanel.visible
                        width: parent.width
                        onLoaded: SettingsSearch.retrySearch()
                        sourceComponent: ThemeTemplatesTab {
                            parentModal: root.parentModal
                            onDeleteRequested: template => root.requestTemplateDeletion(template)
                        }
                    }
                }
            }
        }

        MaterialDialog {
            id: templateDialog

            anchors.centerIn: Overlay.overlay
            width: Math.min(M3Tokens.dp(480), root.width - M3Tokens.padding.extraLargeIncreased)
            dialogTitle: root.pendingDeleteTemplate ? I18n.tr("Delete “%1”?").arg(root.pendingDeleteTemplate.title) : ""
            messageText: I18n.tr("Delete the template and its registration. Keep generated output files.")
            onClosed: root.pendingDeleteTemplate = null
            actionsComponent: Component {
                RowLayout {
                    spacing: M3Tokens.spacing.small

                    Item {
                        Layout.fillWidth: true
                    }

                    M3.Button {
                        size: "s"
                        variant: "text"
                        text: I18n.tr("Cancel")
                        onClicked: templateDialog.close()
                    }

                    M3.Button {
                        size: "s"
                        variant: "filled"
                        tone: "error"
                        text: I18n.tr("Delete")
                        enabled: !TemplateService.busy && PersonalizationConfig.ready
                        onClicked: {
                            if (root.pendingDeleteTemplate)
                                TemplateService.remove(root.pendingDeleteTemplate.id);
                            templateDialog.close();
                        }
                    }
                }
            }
        }
    }
}
