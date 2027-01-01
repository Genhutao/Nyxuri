pragma ComponentBehavior: Bound

import Qt.labs.folderlistmodel
import QtCore
import QtQuick
import QtQuick.Controls.Material
import QtQuick.Effects
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "FilePickerMath.js" as FilePickerMath
import qs.ui.m3 as M3

FloatingWindow {
    id: root

    enum SelectionMode {
        Files,
        Folders,
        FilesAndFolders
    }

    property var targetScreen: null
    property int selectionMode: FilePickerWindow.Files
    property string description: I18n.tr("Choose an image for your user avatar")
    property string dialogTitle: I18n.tr("Choose image")
    property string startPath: picturesDir
    property var nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.bmp", "*.gif"]
    property string windowIconName: "add_photo_alternate"
    property string emptyStateText: I18n.tr("No selectable images in this folder")
    property string selectionPrompt: I18n.tr("Choose an image")
    property string acceptLabel: I18n.tr("Choose")
    property string formatSummary: "JPG · PNG · WebP\nBMP · GIF"
    property var parentModal: null
    property bool requiresParentWindow: false
    property bool allowCurrentFolderSelection: false
    property string currentPath: startPath
    property string selectedPath: ""
    property string selectedName: ""
    property bool selectedIsDir: false
    property bool showHiddenFiles: false
    property bool pathEditing: false
    property string pathDraft: ""
    property bool _completionHandled: true
    property bool _folderModelAttached: false
    property bool destroying: false
    property int _activationAttempts: 0

    readonly property string homeDir: StandardPaths.writableLocation(StandardPaths.HomeLocation)
    readonly property string desktopDir: StandardPaths.writableLocation(StandardPaths.DesktopLocation)
    readonly property string documentsDir: StandardPaths.writableLocation(StandardPaths.DocumentsLocation)
    readonly property string musicDir: StandardPaths.writableLocation(StandardPaths.MusicLocation)
    readonly property string picturesDir: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
    readonly property string videosDir: StandardPaths.writableLocation(StandardPaths.MoviesLocation)
    readonly property string downloadsDir: StandardPaths.writableLocation(StandardPaths.DownloadLocation)
    readonly property bool hasSelection: selectedPath !== ""
    readonly property bool currentFolderIsSelection: folderReady && allowCurrentFolderSelection && selectionMode !== FilePickerWindow.Files && selectedPath === ""
    readonly property bool selectionValid: currentFolderIsSelection || (folderReady && selectedPath !== ""
        && matchesEntry(selectedPath, selectedName) && (selectedIsDir
            ? selectionMode !== FilePickerWindow.Files : selectionMode !== FilePickerWindow.Folders))
    readonly property alias blurController: pickerBlurController
    readonly property alias blurBackground: outerBackground
    readonly property alias fileGridView: fileGrid
    readonly property var folderModel: folderModelLoader.item
    readonly property bool folderResolved: !!folderModel && currentPath !== "" && folderModel.resolvedPath === currentPath
    readonly property bool folderLoading: !folderModel || (folderResolved && folderModel.status !== FolderListModel.Ready)
    readonly property bool folderReady: folderResolved && !folderLoading && (folderModel.count === 0
        || matchesEntry(folderModel.get(0, "filePath"), folderModel.get(0, "fileName")))
    readonly property bool narrow: dialogFocus.width < Math.max(M3Tokens.dp(680), M3Tokens.scaledSize(600))
    readonly property bool shortLayout: dialogFocus.height < M3Tokens.dp(460)
    readonly property int layoutGap: shortLayout ? M3Tokens.spacing.extraSmall
        : narrow ? M3Tokens.spacing.small : M3Tokens.spacing.medium
    readonly property real fileGridInset: M3Tokens.dp(10)
    readonly property real fileGridContainerRadius: M3Tokens.corner(23)
    readonly property real fileGridRadius: M3Tokens.innerRadius(root.fileGridContainerRadius, root.fileGridInset)

    signal accepted(string path, bool isDirectory)
    signal rejected

    visible: false
    parentWindow: root.parentModal
    title: "nyxuri-file-picker"
    implicitWidth: 920
    implicitHeight: 600
    minimumSize: Qt.size(360, 320)
    color: "transparent"
    Material.theme: Appearance.m3colors.darkmode ? Material.Dark : Material.Light
    Material.accent: M3Tokens.color.m3primary

    onTargetScreenChanged: {
        if (targetScreen)
            screen = targetScreen;
    }
    onCurrentPathChanged: {
        if (root.folderModel)
            root.folderModel.openDirectory();
        Qt.callLater(root.refreshBreadcrumbs);
    }
    onVisibleChanged: {
        _folderModelAttached = visible;
        if (visible) {
            Qt.callLater(fileGrid.refreshLayout);
            _activationAttempts = 0;
            activationRetry.restart();
        } else {
            activationRetry.stop();
            _activationAttempts = 0;
        }
    }
    onClosed: {
        if (_completionHandled)
            return;
        _completionHandled = true;
        visible = false;
        pathEditing = false;
        clearSelection();
        rejected();
    }
    Component.onCompleted: {
        ShellStartupService.registerQmlResource("FilePickerWindow", "window", root);
        currentPath = normalizePath(currentPath) || normalizePath(picturesDir) || "/";
        pathDraft = currentPath;
        refreshBreadcrumbs();
    }

    Shortcut {
        enabled: root.visible && (!root.pathEditing || !pathBar.pathEditor.inputMethodComposing)
        sequence: "Escape"
        onActivated: root.handleEscape()
    }
    Shortcut {
        enabled: root.visible && fileGrid.activeFocus && !root.pathEditing
        sequences: ["Return", "Enter"]
        onActivated: root.handleReturn()
    }
    Shortcut {
        enabled: root.visible
        sequence: "Ctrl+L"
        onActivated: root.beginPathEditing()
    }
    Shortcut {
        enabled: root.visible && !root.pathEditing
        sequence: "Ctrl+H"
        onActivated: root.setHiddenFilesVisible(!root.showHiddenFiles)
    }
    Shortcut {
        enabled: root.visible && !root.pathEditing
        sequence: "Alt+Up"
        onActivated: root.navigateUp()
    }
    Shortcut {
        enabled: root.visible && !root.pathEditing && root.selectedIsDir
        sequence: "Alt+Down"
        onActivated: root.navigateTo(root.selectedPath)
    }
    Connections {
        target: dialogFocus.Window
        function onActiveChanged() {
            if (dialogFocus.Window.active)
                root.restoreFocus();
        }
    }
    Connections {
        target: I18n
        function onRevisionChanged() {
            if (root.visible)
                Qt.callLater(root.refreshBreadcrumbs);
        }
    }
    Timer {
        id: activationRetry
        interval: 80
        repeat: true
        onTriggered: root.requestActivation()
    }
    Component.onDestruction: {
        root.destroying = true;
        ShellStartupService.unregisterQmlResource("FilePickerWindow", "window", root);
    }

    function encodeFileUrl(path) {
        return FilePickerMath.encodeFileUrl(path, root.homeDir);
    }

    function normalizePath(path) {
        return FilePickerMath.normalizePath(path, root.homeDir);
    }

    function buildBreadcrumbItems(path) {
        const model = FilePickerMath.breadcrumbModel(path, root.homeDir);
        const items = [];
        if (model.insideHome) {
            items.push({
                label: I18n.tr("Home"),
                path: model.homePath,
                iconName: "home"
            });
        } else {
            items.push({
                label: I18n.tr("File system"),
                path: "/",
                iconName: "hard_drive"
            });
        }
        for (const part of model.parts) {
            items.push({
                label: part.label,
                path: part.path,
                iconName: ""
            });
        }
        return items;
    }

    function refreshBreadcrumbs() {
        if (root.destroying)
            return;
        const items = root.buildBreadcrumbItems(currentPath);
        breadcrumbModel.clear();
        for (const item of items)
            breadcrumbModel.append(item);
        Qt.callLater(() => {
            if (root.destroying || !pathBar)
                return;
            pathBar.revealCurrent();
        });
    }

    function beginPathEditing() {
        if (!pathEditing)
            pathDraft = currentPath;
        pathEditing = true;
        Qt.callLater(() => {
            if (!root || root.destroying || !root.visible || !root.pathEditing)
                return;
            pathBar.pathEditor.forceActiveFocus();
            pathBar.pathEditor.selectAll();
        });
    }

    function cancelPathEditing() {
        if (!pathEditing)
            return;
        pathEditing = false;
        pathDraft = currentPath;
        Qt.callLater(root.restoreFocus);
    }

    function commitPathEditing() {
        const normalized = normalizePath(pathDraft);
        if (normalized !== "")
            navigateTo(normalized);
        else
            cancelPathEditing();
        if (normalized !== "" && visible)
            Qt.callLater(root.restoreFocus);
    }

    function handleEscape() {
        if (!visible || _completionHandled)
            return;
        if (pathEditing)
            cancelPathEditing();
        else
            dismiss();
    }

    function handleReturn() {
        if (!visible || _completionHandled)
            return;
        if (pathEditing) {
            commitPathEditing();
            return;
        }
        if (selectedIsDir && !selectionValid) {
            navigateTo(selectedPath);
            return;
        }
        if (selectionValid)
            acceptSelection();
    }

    function restoreFocus() {
        if (!visible || destroying)
            return;
        if (pathEditing) {
            pathBar.pathEditor.forceActiveFocus();
            return;
        }
        dialogFocus.forceActiveFocus();
        fileGrid.forceActiveFocus();
    }

    function activateWindow() {
        if (!visible || destroying)
            return false;
        const target = ToplevelManager.toplevels.values.find(window => window.title === root.title);
        if (!target)
            return false;
        target.activate();
        return true;
    }

    function requestActivation() {
        if (!visible || destroying || _activationAttempts >= 12 || (dialogFocus.Window.active && dialogFocus.activeFocus)) {
            activationRetry.stop();
            return;
        }
        _activationAttempts += 1;
        const activated = activateWindow();
        restoreFocus();
        if (activated)
            activationRetry.stop();
    }

    function openAt(path) {
        if (root.requiresParentWindow && !root.parentModal) {
            console.warn("FilePickerWindow cannot open without parentModal");
            return;
        }
        currentPath = normalizePath(path && path !== "" ? path : picturesDir) || normalizePath(picturesDir) || "/";
        pathEditing = false;
        pathDraft = currentPath;
        refreshBreadcrumbs();
        clearSelection();
        if (targetScreen)
            screen = targetScreen;
        _completionHandled = false;
        visible = true;
        pickerLight.originEdge = "top";
        Qt.callLater(pickerLight.arrive);
        Qt.callLater(root.restoreFocus);
    }

    function dismiss() {
        if (!visible || _completionHandled)
            return;
        _completionHandled = true;
        visible = false;
        pathEditing = false;
        clearSelection();
        rejected();
    }

    function acceptSelection() {
        if (!visible || _completionHandled || !selectionValid)
            return;
        const path = currentFolderIsSelection ? currentPath : selectedPath;
        const isDirectory = currentFolderIsSelection || selectedIsDir;
        _completionHandled = true;
        visible = false;
        clearSelection();
        accepted(path, isDirectory);
    }

    function clearSelection() {
        selectedPath = "";
        selectedName = "";
        selectedIsDir = false;
    }

    function navigateTo(path) {
        const normalized = normalizePath(path);
        if (normalized === "")
            return;
        if (currentPath !== normalized) {
            pickerLight.originEdge = currentPath.startsWith(normalized === "/" ? "/" : normalized + "/") ? "left" : "right";
            pickerLight.arrive();
        }
        currentPath = normalized;
        pathDraft = normalized;
        pathEditing = false;
        clearSelection();
        fileGrid.positionViewAtBeginning();
    }

    function navigateUp() {
        if (currentPath === "/")
            return;
        const index = currentPath.lastIndexOf("/");
        navigateTo(index <= 0 ? "/" : currentPath.substring(0, index));
    }

    function matchesEntry(path, name) {
        return !!name && normalizePath(path) === (currentPath === "/" ? "/" : currentPath + "/") + name;
    }

    function selectEntry(path, name, isDir) {
        const normalized = normalizePath(path);
        if (!folderReady || !matchesEntry(path, name)) {
            clearSelection();
            return;
        }
        selectedPath = normalized;
        selectedName = String(name || "");
        selectedIsDir = Boolean(isDir);
    }

    function openEntry(path, name, isDir) {
        if (!folderReady || !matchesEntry(path, name))
            return;
        if (isDir)
            navigateTo(path);
        else {
            selectEntry(path, name, false);
            acceptSelection();
        }
    }

    function setHiddenFilesVisible(visible) {
        if (showHiddenFiles === visible || !_folderModelAttached)
            return;

        clearSelection();
        _folderModelAttached = false;
        Qt.callLater(() => {
            if (!root || root.destroying || !root.visible)
                return;
            showHiddenFiles = visible;
            Qt.callLater(() => {
                if (!root || root.destroying || !root.visible)
                    return;
                _folderModelAttached = true;
                fileGrid.positionViewAtBeginning();
                Qt.callLater(fileGrid.refreshLayout);
            });
        });
    }

    function isImageName(name) {
        return FilePickerMath.isImageName(name);
    }

    // An empty or missing initial URL enumerates the process working directory.
    // Start on Qt's resource root. Only attach verified local rows to the grid.
    Loader {
        id: folderModelLoader

        active: root.visible && root._folderModelAttached
        sourceComponent: FolderListModel {
            property bool reparsesPath: false
            property string resolvedPath: ""

            function openDirectory() {
                resolvedPath = "";
                const encoded = FilePickerMath.folderModelUrl(root.currentPath, root.homeDir, reparsesPath);
                if (encoded !== "") {
                    const candidate = Qt.resolvedUrl(encoded);
                    // Qt ignores rootFolder assignments to non-directories.
                    rootFolder = candidate;
                    if (rootFolder.toString() === candidate.toString()) {
                        folder = candidate;
                        resolvedPath = root.currentPath;
                        return;
                    }
                }
                rootFolder = "qrc:/";
                folder = "qrc:/";
            }

            Component.onCompleted: {
                // Qt 6.11/6.12 parse the decoded local path as a second URL.
                // Probe the Qt resource root, without touching a user path.
                rootFolder = "qrc:/%252E";
                reparsesPath = rootFolder.toString() === "qrc:/%252E";
                openDirectory();
            }

            folder: "qrc:/"
            showDirs: true
            showFiles: root.selectionMode !== FilePickerWindow.Folders
            showDirsFirst: true
            showDotAndDotDot: false
            showHidden: root.showHiddenFiles
            caseSensitive: false
            nameFilters: root.nameFilters
            sortField: FolderListModel.Name
        }
    }

    ListModel {
        id: breadcrumbModel
    }

    FocusScope {
        id: dialogFocus

        PointerRelief {
            id: pickerLight
            anchors.fill: parent
            anchors.margins: M3Tokens.dp(5)
            z: 2
        }

        anchors.fill: parent
        focus: root.visible

        Keys.onEscapePressed: event => {
            root.handleEscape();
            event.accepted = true;
        }
        Keys.onReturnPressed: event => {
            root.handleReturn();
            event.accepted = true;
        }
        Keys.onEnterPressed: event => {
            root.handleReturn();
            event.accepted = true;
        }
        Keys.onPressed: event => {
            if (!root.pathEditing && event.key === Qt.Key_Backspace) {
                root.navigateUp();
                event.accepted = true;
            }
        }

        Rectangle {
            id: outerBackground

            anchors.fill: parent
            z: -2
            color: BlurService.backgroundColor(M3Tokens.color.m3surface)
        }

        CompositorBlurRegion {
            id: pickerBlurController

            targetWindow: root
            backgroundItem: outerBackground
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            z: -1
            onPressed: event => {
                if (event.button === Qt.LeftButton && root.pathEditing)
                    root.cancelPathEditing();
                event.accepted = true;
            }
            onClicked: event => event.accepted = true
        }

        TapHandler {
            enabled: root.pathEditing
            acceptedButtons: Qt.LeftButton
            onTapped: eventPoint => {
                if (!root.pathEditing)
                    return;

                const pathEditor = pathBar.pathEditor;
                const topLeft = pathEditor.mapToItem(dialogFocus, 0, 0);
                const position = eventPoint.position;
                const insideEditor = position.x >= topLeft.x && position.x <= topLeft.x + pathEditor.width && position.y >= topLeft.y && position.y <= topLeft.y + pathEditor.height;
                if (!insideEditor)
                    root.cancelPathEditing();
            }
        }

        ColumnLayout {
            readonly property bool animate: M3Motion.detailActiveFor(dialogFocus)
            property real fade: root.visible ? 1 : 0

            anchors.fill: parent
            anchors.margins: root.layoutGap
            spacing: root.layoutGap
            opacity: animate ? fade : root.visible ? 1 : 0

            Behavior on fade {
                enabled: M3Motion.detailActiveFor(dialogFocus)
                M3.EffectsAnim { speed: M3Motion.fast }
            }

            Item {
                id: titleBar

                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(root.shortLayout ? M3Tokens.size.touchTarget : M3Tokens.dp(58),
                    titleContents.implicitHeight)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: M3Tokens.spacing.small
                    anchors.rightMargin: M3Tokens.spacing.extraSmall
                    spacing: M3Tokens.dp(14)

                    Rectangle {
                        Layout.preferredWidth: M3Tokens.dp(44)
                        Layout.preferredHeight: M3Tokens.dp(44)
                        radius: M3Tokens.corner(17)
                        color: M3Tokens.color.m3primaryContainer

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.windowIconName
                            iconSize: M3Tokens.size.iconM
                            fill: 1
                            color: M3Tokens.color.m3onPrimaryContainer
                        }
                    }

                    ColumnLayout {
                        id: titleContents

                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: M3Tokens.dp(1)

                        M3.Label {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: root.dialogTitle
                            textFormat: Text.PlainText
                            role: "titleMedium"
                            emphasized: true
                            elide: Text.ElideRight
                        }

                        M3.Label {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            visible: !root.shortLayout && root.description !== ""
                            text: root.description
                            textFormat: Text.PlainText
                            color: M3Tokens.color.m3onSurfaceVariant
                            role: "bodySmall"
                            elide: Text.ElideRight
                        }
                    }

                    FilePickerToolButton {
                        iconName: "close"
                        tooltipText: I18n.tr("Close")
                        onClicked: root.dismiss()
                    }
                }

                DragHandler {
                    target: null
                    acceptedButtons: Qt.LeftButton
                    onActiveChanged: {
                        if (active)
                            root.startSystemMove();
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 0
                spacing: root.layoutGap

                FilePickerPlacesSidebar {
                    compact: root.narrow
                    currentPath: root.currentPath
                    homeDir: root.homeDir
                    desktopDir: root.desktopDir
                    documentsDir: root.documentsDir
                    musicDir: root.musicDir
                    picturesDir: root.picturesDir
                    videosDir: root.videosDir
                    downloadsDir: root.downloadsDir
                    formatSummary: root.formatSummary
                    onNavigateRequested: path => root.navigateTo(path)
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    Layout.minimumHeight: 0
                    spacing: root.layoutGap

                    FilePickerPathBar {
                        id: pathBar

                        currentPath: root.currentPath
                        pathEditing: root.pathEditing
                        pathDraft: root.pathDraft
                        showHiddenFiles: root.showHiddenFiles
                        breadcrumbModel: breadcrumbModel
                        onNavigateUpRequested: root.navigateUp()
                        onPathDraftEdited: value => root.pathDraft = value
                        onPathCommitRequested: root.commitPathEditing()
                        onPathCancelRequested: root.cancelPathEditing()
                        onBeginEditingRequested: root.beginPathEditing()
                        onHiddenFilesToggled: root.setHiddenFilesVisible(!root.showHiddenFiles)
                        onBreadcrumbRequested: path => {
                            root.navigateTo(path);
                            Qt.callLater(root.restoreFocus);
                        }
                    }

                    M3.Surface {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        Layout.minimumHeight: 0
                        radius: root.fileGridContainerRadius
                        tonalElevation: 2
                        border.width: M3Tokens.surfaceBorders ? M3Tokens.size.divider : 0
                        border.color: M3Tokens.surfaceBorder("transparent")
                        clip: true

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: Math.max(0, parent.width - 2 * root.fileGridInset)
                            spacing: M3Tokens.spacing.small
                            visible: root._folderModelAttached && fileGrid.count === 0

                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                visible: fileGrid.height > M3Tokens.dp(112)
                                text: root.folderLoading ? "hourglass_empty" : root.folderReady ? "folder_open" : "error"
                                iconSize: M3Tokens.size.iconXL
                                color: M3Tokens.color.m3outline
                            }

                            M3.Label {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                role: "bodyMedium"
                                text: root.folderLoading ? I18n.tr("Loading…") : root.folderReady
                                    ? root.emptyStateText : I18n.tr("Cannot open this folder")
                                textFormat: Text.PlainText
                                color: M3Tokens.color.m3onSurfaceVariant
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }

                        StyledGridView {
                            id: fileGrid

                            readonly property bool useMask: root.visible && GraphicsInfo.api !== GraphicsInfo.Software
                                && root.fileGridRadius > 0
                            readonly property bool rowMode: height < Math.max(M3Tokens.dp(116), M3Tokens.scaledSize(88))
                            readonly property real tileWidth: Math.max(M3Tokens.dp(146), M3Tokens.scaledSize(108))
                            readonly property int columns: rowMode ? 1 : Math.max(1, Math.floor(width / tileWidth))

                            function refreshLayout() {
                                if (!root.visible || width <= 0 || height <= 0)
                                    return;
                                forceLayout();
                                if (count > 0 && currentIndex < 0)
                                    currentIndex = 0;
                                if (root.hasSelection && currentIndex >= 0)
                                    positionViewAtIndex(currentIndex, GridView.Contain);
                            }

                            function choose(index) {
                                if (!root.visible || !root._folderModelAttached || !root.folderReady || index < 0 || index >= count)
                                    return;
                                currentIndex = index;
                                root.selectEntry(folderModel.get(index, "filePath"), folderModel.get(index, "fileName"),
                                    folderModel.get(index, "fileIsDir"));
                                positionViewAtIndex(index, GridView.Contain);
                            }

                            function moveByKey(event) {
                                if (count === 0 || root.pathEditing || (event.modifiers & (Qt.AltModifier | Qt.ControlModifier | Qt.MetaModifier)))
                                    return;
                                const page = Math.max(1, Math.floor(height / cellHeight)) * columns;
                                let next = currentIndex;
                                switch (event.key) {
                                case Qt.Key_Home: next = 0; break;
                                case Qt.Key_End: next = count - 1; break;
                                case Qt.Key_PageUp: next -= page; break;
                                case Qt.Key_PageDown: next += page; break;
                                case Qt.Key_Left: --next; break;
                                case Qt.Key_Right: ++next; break;
                                case Qt.Key_Up: next -= columns; break;
                                case Qt.Key_Down: next += columns; break;
                                case Qt.Key_Space: break;
                                default: return;
                                }
                                event.accepted = true;
                                choose(Math.max(0, Math.min(count - 1, next)));
                            }

                            anchors.fill: parent
                            anchors.margins: root.fileGridInset
                            clip: true
                            layer.enabled: fileGrid.useMask
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: fileGrid.width
                                    height: fileGrid.height
                                    color: "white"
                                    antialiasing: true
                                    topLeftRadius: root.fileGridRadius
                                    topRightRadius: root.fileGridRadius
                                    bottomLeftRadius: root.fileGridRadius
                                    bottomRightRadius: root.fileGridRadius
                                }
                            }
                            // Keep thumbnail decoding tied to the viewport. The
                            // populate transition never delays a newly scrolled row.
                            cacheBuffer: 0
                            cellWidth: width > 0 ? width / columns : tileWidth
                            cellHeight: rowMode ? Math.max(1, Math.min(height, M3Tokens.dp(64)))
                                : Math.min(height, Math.max(M3Tokens.dp(142), M3Tokens.scaledSize(90)))
                            model: root._folderModelAttached && root.folderReady ? root.folderModel : null
                            animateAppearance: false
                            animateMovement: false
                            smoothWheelScrolling: M3Motion.detailActiveFor(fileGrid)
                            boundsBehavior: Flickable.StopAtBounds
                            activeFocusOnTab: true
                            keyNavigationEnabled: false
                            Accessible.role: Accessible.List
                            Accessible.name: root.currentPath
                            Accessible.focusable: true
                            Keys.onPressed: event => moveByKey(event)
                            onCountChanged: Qt.callLater(fileGrid.refreshLayout)
                            onWidthChanged: Qt.callLater(fileGrid.refreshLayout)
                            onHeightChanged: Qt.callLater(fileGrid.refreshLayout)
                            onCellWidthChanged: Qt.callLater(fileGrid.refreshLayout)
                            populate: Transition {
                                enabled: M3Motion.detailActiveFor(fileGrid)
                                M3.EffectsAnim {
                                    property: "entryOpacity"
                                    from: 0
                                    to: 1
                                    speed: M3Motion.fast
                                }
                            }
                            footer: Item {
                                width: fileGrid.width
                                height: Math.max(M3Tokens.dp(24), root.fileGridRadius)
                            }

                            delegate: FilePickerButton {
                                id: fileItem

                                required property int index
                                required property string fileName
                                required property string filePath
                                required property bool fileIsDir
                                readonly property string normalizedPath: root.normalizePath(filePath)
                                readonly property bool imageFile: !fileIsDir && root.isImageName(fileName)
                                    && root.matchesEntry(filePath, fileName)
                                readonly property real previewRadius: M3Tokens.corner(17)
                                property real entryOpacity: 1

                                opacity: M3Motion.detailActiveFor(fileGrid) ? entryOpacity : 1
                                width: fileGrid.cellWidth - (fileGrid.rowMode ? 0 : M3Tokens.spacing.small)
                                height: Math.max(1, fileGrid.cellHeight - (fileGrid.rowMode ? M3Tokens.dp(2) : M3Tokens.spacing.small))
                                label: fileName
                                chosen: root.hasSelection && root.selectedPath === fileItem.normalizedPath
                                radius: root.fileGridContainerRadius
                                activeFocusOnTab: false
                                Keys.enabled: false
                                focused: fileGrid.activeFocus && fileGrid.currentIndex === index
                                Accessible.role: Accessible.ListItem
                                Accessible.description: fileIsDir ? I18n.tr("Folder") : I18n.tr("File")
                                Accessible.selectable: true
                                Accessible.selected: chosen
                                Accessible.focused: focused
                                onClicked: {
                                    fileGrid.forceActiveFocus(Qt.MouseFocusReason);
                                    fileGrid.choose(index);
                                }
                                onDoubleClicked: root.openEntry(filePath, fileName, fileIsDir)

                                Item {
                                    id: preview

                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: fileGrid.rowMode ? parent.bottom : caption.top
                                    anchors.margins: M3Tokens.spacing.small
                                    width: Math.max(1, fileGrid.rowMode ? height : parent.width - 2 * M3Tokens.spacing.small)

                                    Image {
                                        id: previewImage

                                        anchors.fill: parent
                                        source: fileItem.imageFile ? root.encodeFileUrl(fileItem.filePath) : ""
                                        sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)),
                                            Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                                        fillMode: fileGrid.useMask ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                        asynchronous: true
                                        cache: true
                                        visible: !fileGrid.useMask && status === Image.Ready
                                    }

                                    Rectangle {
                                        id: previewMask

                                        anchors.fill: parent
                                        radius: fileItem.previewRadius
                                        color: "black"
                                        visible: false
                                        layer.enabled: fileGrid.useMask && previewImage.status === Image.Ready
                                    }

                                    Loader {
                                        anchors.fill: parent
                                        active: fileGrid.useMask && previewImage.status === Image.Ready
                                        sourceComponent: MultiEffect {
                                            source: previewImage
                                            maskEnabled: true
                                            maskSource: previewMask
                                            maskThresholdMin: 0.5
                                            maskSpreadAtMin: 1
                                        }
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: fileItem.previewRadius
                                        color: M3Tokens.color.m3surfaceContainerHighest
                                        visible: fileItem.fileIsDir || previewImage.status !== Image.Ready

                                        MaterialSymbol {
                                            readonly property bool animatePress: M3Motion.detailActiveFor(fileItem) && M3Motion.pressScale > 0
                                            property real press: fileItem.symbolScale

                                            anchors.centerIn: parent
                                            text: fileItem.fileIsDir ? "folder" : fileItem.imageFile ? "image" : "draft"
                                            iconSize: Math.max(1, Math.min(M3Tokens.dp(38), parent.height, parent.width))
                                            fill: fileItem.fileIsDir ? 1 : 0
                                            color: fileItem.fileIsDir ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                                            scale: animatePress ? press : 1

                                            Behavior on press {
                                                enabled: M3Motion.detailActiveFor(fileItem) && M3Motion.pressScale > 0
                                                M3.SpatialAnim { speed: M3Motion.fast }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    id: selectionBadge

                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.rightMargin: M3Tokens.spacing.small + M3Tokens.dp(6)
                                    anchors.topMargin: fileGrid.rowMode ? (parent.height - height) / 2 : anchors.rightMargin
                                    width: M3Tokens.dp(27)
                                    height: width
                                    radius: M3Tokens.shape.full
                                    visible: fileItem.chosen
                                    color: M3Tokens.color.m3primary

                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: "check"
                                        iconSize: M3Tokens.size.iconXS
                                        color: M3Tokens.color.m3onPrimary
                                    }
                                }

                                M3.Label {
                                    id: caption

                                    anchors.left: fileGrid.rowMode ? preview.right : parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: M3Tokens.spacing.small
                                    anchors.rightMargin: fileGrid.rowMode && fileItem.chosen
                                        ? selectionBadge.width + M3Tokens.dp(22) : M3Tokens.spacing.small
                                    anchors.bottomMargin: fileGrid.rowMode ? (parent.height - height) / 2 : M3Tokens.dp(9)
                                    text: fileItem.fileName
                                    textFormat: Text.PlainText
                                    color: fileItem.ink
                                    role: "bodySmall"
                                    emphasized: fileItem.chosen
                                    horizontalAlignment: fileGrid.rowMode ? Text.AlignLeft : Text.AlignHCenter
                                    maximumLineCount: 1
                                    elide: Text.ElideMiddle
                                }

                                Loader {
                                    anchors.fill: parent
                                    active: fileItem.hovered && caption.truncated && !fileGrid.moving
                                    sourceComponent: PopupToolTip {
                                        text: fileItem.fileName
                                        textFormat: Text.PlainText
                                    }
                                }
                            }
                        }
                    }

                    FilePickerActionBar {
                        selectedPath: root.selectedPath
                        selectedName: root.selectedName
                        selectedIsDir: root.selectedIsDir
                        selectedIsImage: root.isImageName(root.selectedName)
                        selectionValid: root.selectionValid
                        currentPath: root.currentPath
                        currentFolderIsSelection: root.currentFolderIsSelection
                        selectionPrompt: root.selectionPrompt
                        acceptLabel: root.acceptLabel
                        hasSelection: root.hasSelection
                        onClearRequested: {
                            root.clearSelection();
                            root.restoreFocus();
                        }
                        onAcceptRequested: root.acceptSelection()
                    }
                }
            }
        }
    }
}
