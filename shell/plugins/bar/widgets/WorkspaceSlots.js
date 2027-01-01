.pragma library

// Project compositor snapshots once per change. Lookups by a visible slot
// must not rescan every window or resolve icons for a different output.
function forOutput(workspaces, output) {
    const entries = Object.create(null);
    const numbers = [];
    let active = 1;
    for (const ws of workspaces || []) {
        if (!ws || ws.output !== output || !Number.isInteger(ws.idx) || ws.idx < 1)
            continue;
        if (!entries[ws.idx])
            numbers.push(ws.idx);
        entries[ws.idx] = ws;
        if (ws.isActive)
            active = ws.idx;
    }
    numbers.sort((a, b) => a - b);
    return {entries, numbers, active, last: numbers[numbers.length - 1] ?? 0};
}

function byWorkspace(windows) {
    const preferred = Object.create(null);
    for (const win of windows || []) {
        if (!win || win.workspaceId === null || win.workspaceId === undefined)
            continue;
        const current = preferred[win.workspaceId];
        if (!current || (!current.isFocused && win.isFocused))
            preferred[win.workspaceId] = win;
    }
    return preferred;
}

function occupiedPage(output, preferred, budget) {
    const filled = output.numbers.filter(n => n === output.active || preferred[output.entries[n].id]);
    if (!filled.length)
        return [output.active];
    // The selected workspace may be empty, or on a later page. Keep it
    // visible without sliding all the other targets on each nearby switch.
    const start = Math.floor(Math.max(0, filled.indexOf(output.active)) / budget) * budget;
    return filled.slice(start, start + budget);
}
