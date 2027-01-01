.pragma library

function normalizePath(path, homeDir) {
    let value = String(path || "");
    // A trailing space can distinguish two real file names on Linux.
    if (!value.startsWith("/"))
        value = value.trim();
    if (value.startsWith("file://")) {
        try {
            value = decodeURIComponent(value.substring(7));
        } catch (error) {
            value = value.substring(7);
        }
    }
    if (value === "~")
        value = normalizePath(homeDir, homeDir);
    else if (value.startsWith("~/"))
        value = normalizePath(homeDir, homeDir) + value.substring(1);
    if (!value.startsWith("/"))
        return "";
    const normalizedParts = [];
    for (const part of value.split("/")) {
        if (part === "" || part === ".")
            continue;
        if (part === "..") {
            normalizedParts.pop();
            continue;
        }
        normalizedParts.push(part);
    }
    return normalizedParts.length === 0 ? "/" : "/" + normalizedParts.join("/");
}

function encodeFileUrl(path, homeDir) {
    const normalized = normalizePath(path, homeDir);
    if (normalized === "")
        return "";
    return "file://" + normalized.split("/").map(segment => encodeURIComponent(segment)).join("/");
}

// Some Qt Labs models turn the local path back into a URL. Only their
// directory input needs the extra quoting. Thumbnails and accepted paths
// must continue to use the original single URL / local path respectively.
function folderModelUrl(path, homeDir, reparsesPath) {
    const url = encodeFileUrl(path, homeDir);
    return reparsesPath ? url.replace(/%(23|25|3F)/gi, "%25$1") : url;
}

function breadcrumbModel(path, homeDir) {
    const normalized = normalizePath(path, homeDir) || "/";
    const normalizedHome = normalizePath(homeDir, homeDir);
    const insideHome = normalized === normalizedHome || normalized.startsWith(normalizedHome + "/");
    const parts = [];
    let cursor = insideHome ? normalizedHome : "";
    const remainder = insideHome ? normalized.substring(normalizedHome.length) : normalized;
    for (const part of remainder.split("/").filter(component => component !== "")) {
        cursor = cursor === "" ? "/" + part : cursor + "/" + part;
        parts.push({
            label: part,
            path: cursor
        });
    }
    return {
        normalized: normalized,
        homePath: normalizedHome,
        insideHome: insideHome,
        parts: parts
    };
}

function isImageName(name) {
    const lower = String(name || "").toLowerCase();
    return [".jpg", ".jpeg", ".png", ".webp", ".bmp", ".gif"].some(extension => lower.endsWith(extension));
}
