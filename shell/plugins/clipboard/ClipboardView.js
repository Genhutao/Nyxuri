.pragma library

const LAYOUT_ORDER = ["notes", "details", "default"];

function indexOfEntryId(entries, id) {
    const target = String(id || "");
    if (target === "")
        return -1;
    const list = Array.isArray(entries) ? entries : [];
    for (let i = 0; i < list.length; i++) {
        if (String(list[i]?.id || "") === target)
            return i;
    }
    return -1;
}

function menuIndex(entries, menuEntryId) {
    return indexOfEntryId(entries, menuEntryId);
}

function nextLayout(current) {
    const idx = LAYOUT_ORDER.indexOf(current);
    return LAYOUT_ORDER[(idx + 1) % LAYOUT_ORDER.length];
}

function categoryCounts(source, categoryOf) {
    const counts = {
        text: 0,
        pinned: 0,
        image: 0,
        link: 0,
        code: 0,
        color: 0,
        file: 0
    };
    const list = Array.isArray(source) ? source : [];
    for (let i = 0; i < list.length; i++) {
        const item = list[i];
        if (item.isPin || item.pinned)
            counts.pinned += 1;
        const cat = item.payloadKind === "binary" ? "binary" : categoryOf(item);
        if (counts[cat] !== undefined)
            counts[cat] += 1;
    }
    return counts;
}

function resolveEffectiveCategory(activeCategory, counts) {
    return activeCategory !== "all" && (counts[activeCategory] || 0) === 0 ? "all" : activeCategory;
}

function visibleCategories(catDefs, counts, effectiveCategory) {
    const visible = [];
    for (let i = 0; i < catDefs.length; i++) {
        const c = catDefs[i];
        if (c.value === "all" || c.value === effectiveCategory || (counts[c.value] || 0) > 0)
            visible.push(c);
    }
    return visible;
}

// Cache only on rows owned by the current window. ClipboardService entries are
// immutable here, and closing the window releases the lower-case search index.
function indexedRow(previous, entry, detail, pinFactory) {
    if (previous && previous._entry === entry && previous._detail === detail)
        return previous;
    const base = pinFactory ? pinFactory(entry) : entry;
    return Object.assign({}, base, detail || {}, {_entry: entry, _detail: detail, _indexText: null});
}

function searchHaystack(item) {
    const fileNames = Array.isArray(item.files) ? item.files.map(f => String(f.name || "")).join(" ") : "";
    const preview = String(item.preview || "");
    const full = String(item.searchText || "");
    const text = full.startsWith(preview) ? full : preview + "\n" + full;
    return [text, fileNames, String(item.mimeType || "")].join("\n").toLocaleLowerCase();
}

function matchesSearch(item, words) {
    if (item._indexText === null)
        item._indexText = searchHaystack(item);
    const haystack = item._indexText !== undefined ? item._indexText : searchHaystack(item);
    for (let i = 0; i < words.length; i++) {
        if (haystack.indexOf(words[i]) < 0)
            return false;
    }
    return true;
}

function filterEntries(source, effectiveCategory, needle, categoryOf) {
    const query = String(needle || "").trim().toLocaleLowerCase();
    if (effectiveCategory === "all" && !query)
        return source;
    // A quoted query is literal. Multiple terms may match different fields.
    let words = query.split(/\s+/, 13);
    if (query.length > 2 && query.startsWith('"') && query.endsWith('"'))
        words = [query.slice(1, -1)];
    else if (words.length > 12)
        words = [query];
    const next = [];
    for (let i = 0; i < source.length; i++) {
        const item = source[i];
        if (effectiveCategory === "pinned") {
            if (!item.isPin && !item.pinned)
                continue;
        } else if (effectiveCategory !== "all") {
            if (item.payloadKind === "binary" || categoryOf(item) !== effectiveCategory)
                continue;
        }
        if (!query || matchesSearch(item, words))
            next.push(item);
    }
    return next;
}

function sameRows(before, after) {
    return before === after || (before.length === after.length && before.every((row, i) => row === after[i]));
}

function cycleCategoryValue(items, activeCategory, delta) {
    if (!items || items.length <= 1)
        return activeCategory;
    let idx = items.findIndex(c => c.value === activeCategory);
    if (idx < 0)
        idx = 0;
    const nextIdx = (idx + delta + items.length) % items.length;
    return items[nextIdx].value;
}

function clampIndex(count, idx) {
    return count === 0 ? -1 : Math.max(0, Math.min(count - 1, idx));
}

function findRestoredIndex(entries, previousId) {
    return previousId !== "" ? entries.findIndex(e => String(e.id || "") === previousId) : -1;
}
