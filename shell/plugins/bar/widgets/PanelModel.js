.pragma library

// Fork & Trim: DockModel's focus-stable cycle. This widget is available
// even when the separate Dock plugin has not been loaded.
function appKey(value) {
    return String(value || "").replace(/\.desktop$/i, "").toLowerCase();
}

function project(windows, pinned, toplevelFor) {
    const fixed = new Set(pinned.map(appKey));
    const apps = Object.create(null);
    const unpinned = [];
    for (const window of windows || []) {
        if (!window || window.id == null)
            continue;
        const appId = String(window.appId || window.app_id || "");
        const key = appKey(appId);
        if (!key || key === "separator")
            continue;
        if (!apps[key]) {
            apps[key] = {appId, key, toplevels:[]};
            if (!fixed.has(key))
                unpinned.push(apps[key]);
        }
        apps[key].toplevels.push(toplevelFor(window));
    }
    for (const key of Object.keys(apps))
        apps[key].toplevels = cycleOrder(apps[key].toplevels);
    unpinned.sort((a, b) => Number(a.toplevels[0].id) - Number(b.toplevels[0].id));
    return {apps, unpinned};
}

// The MRU head is used to bring an inactive app forward. Cycling needs a
// stable ring instead: sorting by focus on every click traps users at A ↔ B.
function cycleOrder(windows) {
    if (windows.length < 2)
        return windows;
    return windows.slice().sort((a, b) => Number(a.id) - Number(b.id));
}

function cycleTarget(key, ordered, focusedId, mostRecent, step, previous, now) {
    if (!ordered.length)
        return null;
    // Focus IPC is asynchronous. A second notch can arrive before the
    // compositor acknowledges the first one. Accept only our recent chain
    // of requests for this app, never steal an unrelated focus change.
    const continuing = previous && previous.key === key && now >= previous.time && now - previous.time < 500
        && previous.id !== focusedId && previous.seen.includes(focusedId)
        && ordered.some(win => Number(win.id) === previous.id);
    const base = continuing ? previous.id : focusedId;
    const index = ordered.findIndex(win => Number(win.id) === base);
    const n = ordered.length;
    const target = index < 0 ? mostRecent || ordered[0] : ordered[((index + step) % n + n) % n];
    const seen = continuing ? previous.seen.slice(-7) : [focusedId];
    if (continuing)
        seen.push(previous.id);
    return { key: key, id: Number(target.id), time: now, seen: seen };
}


function reorder(values, from, to) {
    if (from === to || from < 0 || to < 0 || from >= values.length || to >= values.length)
        return values;
    const next = values.slice();
    const moved = next.splice(from, 1)[0];
    next.splice(to, 0, moved);
    return next;
}
