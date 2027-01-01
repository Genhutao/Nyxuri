// Shared by the Dock, bar and launcher. Fork & Trim: launcher/FileThemeIcon.
// Check theme names before they reach the provider. It may return a Ready
// checkerboard for an unknown name. The fallback needs no installed theme.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import qs.commons
import qs.services
import qs.ui

Item {
    id: root

    property bool active: true
    property string applicationId: ""
    readonly property string desktopId: root.applicationId.trim().replace(/\.desktop$/i, "")
    property var desktopEntry: root.active && root.desktopId ? ApplicationService.findById(root.desktopId) : null
    property string iconName: root.desktopEntry?.icon || ""
    property string iconPath: ""
    property string fallbackSymbol: ""
    property color ink: M3Tokens.color.m3onSurface
    property real implicitSize: M3Tokens.size.iconS
    // Reserve a fixed texture size for magnification. Tracking the actual
    // hover scale would request a fresh image on every frame.
    property real sourceScale: 1
    readonly property string resolvedSource: root.active ? root.resolve() : ""
    readonly property bool hasArtwork: root.resolvedSource !== "" && artwork.status === Image.Ready
    implicitWidth: implicitSize
    implicitHeight: implicitSize

    function resolve(): string {
        const names = [];
        // Only explicit icon hints can be file paths. A window's application
        // ID is a last-resort theme name and must never be loaded as a file.
        const themeId = root.desktopId.includes("/") ? "" : root.desktopId;
        for (const hint of [root.iconName, root.iconPath, themeId]) {
            const value = String(hint || "").trim();
            if (!value)
                continue;
            if (value.startsWith("/") || value.startsWith("file://"))
                return ApplicationService.iconSource(value);
            const name = value.replace(/^image:\/\/icon\//, "").split("?")[0];
            if (name && !name.includes("/") && name !== "image-missing" && name !== "application-x-executable" && !names.includes(name))
                names.push(name);
        }
        return names.length ? (IconThemeService.resolveFileIcons(names)[0] || "") : "";
    }

    ThemeIcon {
        id: artwork
        anchors.fill: parent
        iconSource: root.resolvedSource
        asynchronous: true
        retainWhileLoading: false
        smooth: true
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio * root.sourceScale)),
                            Math.max(1, Math.ceil(height * Screen.devicePixelRatio * root.sourceScale)))
        visible: root.hasArtwork
    }
    MaterialSymbol {
        anchors.centerIn: parent
        visible: root.active && !root.hasArtwork
        text: root.fallbackSymbol || root.desktopEntry?.symbol || "apps"
        iconSize: Math.round(Math.min(root.width, root.height) * 0.9)
        color: root.ink
    }
}
