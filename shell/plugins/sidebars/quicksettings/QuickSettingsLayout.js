// Keep the visual and Tab orders identical. A wide tile fills a spare cell
// in its own row; compact icons keep their tap targets on partial rows.
function tiles(toggles, width, gap, height, minimumPair) {
    const columns = width >= minimumPair * 2 + gap ? 4 : 2;
    const result = [];
    let cursor = 0;
    let row = 0;
    while (cursor < toggles.length) {
        const start = cursor;
        let used = 0;
        let wide = -1;
        while (cursor < toggles.length) {
            const span = toggles[cursor].size === 2 ? 2 : 1;
            if (used + span > columns)
                break;
            if (span === 2)
                wide = cursor;
            used += span;
            ++cursor;
        }
        const pitch = (width + gap) / columns;
        let slot = 0;
        for (let i = start; i < cursor; ++i) {
            const left = Math.round(slot * pitch);
            slot += (toggles[i].size === 2 ? 2 : 1) + (i === wide ? columns - used : 0);
            const right = Math.round(slot * pitch) - gap;
            result.push({
                row: row,
                x: left,
                y: row * (height + gap),
                width: Math.max(0, right - left)
            });
        }
        ++row;
    }
    return result;
}

function neighbor(cells, index, dx, dy) {
    if (index < 0 || index >= cells.length)
        return -1;
    const cell = cells[index];
    if (dx !== 0) {
        const next = index + dx;
        return cells[next] && cells[next].row === cell.row ? next : -1;
    }
    let distance = Infinity;
    let nearest = -1;
    for (let i = 0; i < cells.length; ++i) {
        const candidate = cells[i];
        if (candidate.row !== cell.row + dy)
            continue;
        const delta = Math.abs(cell.x + cell.width / 2 - candidate.x - candidate.width / 2);
        if (delta < distance) {
            nearest = i;
            distance = delta;
        }
    }
    return nearest;
}

// Reserve a readable slice of the detail view first. Below that threshold
// the detail takes the full column, with its own Back button.
function stack(available, natural, detail, gap, minPrimary, minDetail) {
    if (detail <= 0)
        return { primary: Math.min(available, natural), secondary: 0 };
    if (available < minPrimary + gap + minDetail)
        return { primary: 0, secondary: available };
    const shared = available - gap;
    const preferred = Math.max(minDetail, Math.round(shared * 0.56), shared - natural);
    const secondary = Math.min(shared - minPrimary, detail, preferred);
    return { primary: Math.min(natural, shared - secondary), secondary: secondary };
}

// The lower portion adjusts software dimming. The upper portion controls
// only this output's hardware brightness.
function brightnessPosition(value, dimming, lowerLimit, cutoff) {
    if (dimming >= 1 || lowerLimit >= 1)
        return cutoff + Math.min(1, Math.max(0, value)) * (1 - cutoff);
    return Math.max(0, (dimming - lowerLimit) / (1 - lowerLimit)) * cutoff;
}

function brightnessLevels(position, lowerLimit, cutoff) {
    const ratio = Math.min(1, Math.max(0, position));
    if (ratio >= cutoff)
        return { hardware: (ratio - cutoff) / (1 - cutoff), dimming: 1 };
    return { hardware: 0, dimming: lowerLimit + ratio / cutoff * (1 - lowerLimit) };
}
