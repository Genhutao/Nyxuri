.pragma library

function cardHeight(entry, width, metrics) {
    const kind = entry.payloadKind;
    const body = metrics.body;
    const header = metrics.header;
    if (kind === "image") {
        const ratio = entry.width > 0 && entry.height > 0 ? entry.height / entry.width : 0.65;
        return Math.round(Math.max(header + body * 2, Math.min(header + body * 8, width * ratio)));
    }
    if (entry.colorHex)
        return header + body * 3;
    const preview = String(entry.preview || "").trim().slice(0, 400);
    const chars = Math.max(8, Math.floor((width - metrics.gap * 2) / (body * (entry.textSubtype === "code" ? 0.47 : 0.4))));
    let lines = 0;
    for (const line of preview.split("\n")) {
        lines += Math.max(1, Math.ceil(line.length / chars));
        if (lines >= 6)
            break;
    }
    if (kind === "file" || kind === "file-list")
        lines = Math.max(lines, Math.min(entry.fileCount || 1, 4));
    return header + body * Math.max(2, Math.min(6, lines));
}

function layout(entries, width, metrics) {
    const gap = metrics.gap;
    const available = Math.max(0, width - metrics.inset * 2);
    const columns = Math.min(3, Math.max(1, Math.floor((available + gap) / (metrics.minColumn + gap))));
    const columnWidth = Math.floor((available - gap * (columns - 1)) / columns);
    const left = Math.round((width - columnWidth * columns - gap * (columns - 1)) / 2);
    const heights = [0, 0, 0];
    const positions = [];
    let maxHeight = 0;
    for (let i = 0; i < entries.length; i++) {
        let column = 0;
        for (let c = 1; c < columns; c++) {
            if (heights[c] < heights[column])
                column = c;
        }
        const height = cardHeight(entries[i], columnWidth, metrics);
        maxHeight = Math.max(maxHeight, height);
        positions.push({
            index: i, col: column, x: left + column * (columnWidth + gap),
            y: metrics.inset + heights[column], w: columnWidth, h: height
        });
        heights[column] += height + gap;
    }
    const total = Math.max(...heights) + metrics.inset * 2 - gap;
    return {positions: positions, columns: columns, maxHeight: maxHeight, height: Math.max(0, total)};
}

// Shortest-column placement keeps top edges sorted. Include the tallest
// possible card above the viewport so partially visible notes are never lost.
function lowerBound(positions, y) {
    let start = 0;
    let end = positions.length;
    while (start < end) {
        const mid = (start + end) >> 1;
        if (positions[mid].y < y)
            start = mid + 1;
        else
            end = mid;
    }
    return start;
}

function range(positions, maxHeight, y, height, padding) {
    const first = lowerBound(positions, y - maxHeight - padding);
    const end = lowerBound(positions, y + height + padding * 2);
    return {first: first, end: end};
}
