import QtQuick
import Quickshell
import qs.commons
import qs.services
import "../../commons/FileUtils.js" as FileUtils
import qs.commons.i18n

Item {
    id: root
    property bool active: false
    property string query: ""
    readonly property bool reviewOpen: review.active
    readonly property string searchState: FileSearchService.state
    readonly property var error: FileSearchService.error
    readonly property var results: FileSearchService.entries.map(entry => ({
                provider: "files",
                id: entry.path,
                title: entry.name,
                subtitle: metadataLine(entry),
                icon: entry.icon,
                program: FileSearchService.isProgram(entry),
                actions: ["open", "reveal"],
                file: entry,
                location: compactPath(entry.parentPath)
            }))
    signal activated
    signal reviewClosed
    WineBackend {
        id: review
        enabled: root.active
        onLaunched: root.activated()
        onDismissed: root.reviewClosed()
    }

    function compactPath(path) {
        const home = String(Paths.homeDir).replace(/\/+$/, "");
        return path === home || path.startsWith(home + "/") ? "~" + path.slice(home.length) : path;
    }
    function metadataLine(entry) {
        const type = FileSearchService.isProgram(entry) ? I18n.tr("Windows program") : entry.isDirectory ? I18n.tr("Folder") : entry.mimeType.startsWith("audio/") ? I18n.tr("%1 audio").arg(entry.extension.toUpperCase()) : entry.mimeType.startsWith("image/") ? I18n.tr("%1 image").arg(entry.extension.toUpperCase()) : entry.mimeType.startsWith("video/") ? I18n.tr("%1 video").arg(entry.extension.toUpperCase()) : entry.extension ? I18n.tr("%1 file").arg(entry.extension.toUpperCase()) : I18n.tr("File");
        const parts = [type];
        if (entry.size !== null && !entry.isDirectory)
            parts.push(FileUtils.humanReadableSize(entry.size));
        if (entry.modifiedTime !== null) {
            // The bundled backend emits Unix milliseconds. Some external
            // NYXURI_KEY implementations still return seconds.
            const milliseconds = Paths.stableKey === Paths.shellBackend || Math.abs(entry.modifiedTime) >= 1e11;
            const date = new Date(milliseconds ? entry.modifiedTime : entry.modifiedTime * 1000);
            if (isFinite(date.getTime()))
                parts.push(I18n.tr("%1 %2").arg(date.toLocaleDateString(Qt.locale(), Locale.ShortFormat)).arg(UiPreferences.shortTime(date)));
        }
        parts.push(entry.parentName);
        return parts.join(" · ");
    }
    function execute(index, reveal) {
        const result = results[index];
        if (!active || reviewOpen || !result)
            return false;
        if (!reveal && result.program)
            return review.reviewProgram(result.file.path);
        return FileSearchService.execute(result.file.path, reveal);
    }
    function copyPath(index) {
        const result = results[index];
        if (!active || reviewOpen || !result || !result.file.path)
            return false;
        Quickshell.clipboardText = result.file.path;
        root.activated();
        return true;
    }
    onActiveChanged: FileSearchService.active = active
    onQueryChanged: FileSearchService.query = query
    Component.onDestruction: FileSearchService.active = false
    Connections {
        target: FileSearchService
        function onActivated() {
            root.activated();
        }
    }
}
