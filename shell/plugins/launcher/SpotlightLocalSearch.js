.pragma library
.import "SpotlightAppRanking.js" as AppRanking
.import "SearchText.js" as SearchText

function appResults(source, query, options) {
    return AppRanking.appResults(source, query, options);
}

function clearAppSearchCache() {
    AppRanking.clearAppSearchCache();
}

function compareWallpapers(a, b) {
    return b.prefix - a.prefix || a.title.localeCompare(b.title) || a.index - b.index;
}

function wallpaperPaths(source, query, basename, options) {
    const needle = SearchText.normalized(query);
    const limit = Math.max(0, Math.floor(Number(options && options.limit) || 0));
    const retained = options && options.retainedId;
    const matches = [];
    let keep = false;
    for (let i = 0; i < source.length; ++i) {
        const path = source[i];
        if (!path) continue;
        const title = basename(path);
        const offset = needle ? SearchText.normalized(title).indexOf(needle) : 0;
        if (offset < 0) continue;
        const item = {path: path, title: title, prefix: Number(offset === 0), index: i};
        if (!limit) {
            matches.push(item);
            continue;
        }
        // The unified list only shows a few previews. Keep a small sorted
        // prefix instead of constructing thumbnail URLs for the entire folder.
        if (path === retained) keep = true;
        let pos = matches.length;
        while (pos > 0 && compareWallpapers(item, matches[pos - 1]) < 0)
            --pos;
        if (pos < limit) {
            matches.splice(pos, 0, item);
            if (matches.length > limit) matches.pop();
        }
    }
    if (!limit) matches.sort(compareWallpapers);
    const paths = matches.map(item => item.path);
    if (keep && !paths.includes(retained)) paths[limit - 1] = retained;
    return paths;
}

function catalogScore(entry, needle, terms) {
    const title = SearchText.normalized(entry.title);
    const sourceTitle = SearchText.normalized(entry.sourceTitle);
    if (title === needle || sourceTitle === needle) return 4;
    if (title.startsWith(needle) || sourceTitle.startsWith(needle)) return 3;

    const aliases = entry.aliases || [];
    const titleIndex = title.indexOf(needle);
    const sourceIndex = sourceTitle.indexOf(needle);
    if (SearchText.isWordStart(title, needle, titleIndex) || SearchText.isWordStart(sourceTitle, needle, sourceIndex))
        return 2;
    let found = titleIndex >= 0 || sourceIndex >= 0;
    const fields = terms ? [title, sourceTitle] : null;
    for (let index = 0; index < aliases.length; ++index) {
        const alias = SearchText.normalized(aliases[index]);
        const offset = alias.indexOf(needle);
        if (SearchText.isWordStart(alias, needle, offset)) return 2;
        if (offset >= 0) found = true;
        if (terms) fields.push(alias);
    }
    if (found) return 1;
    if (terms && terms.every(word => fields.some(field => field.includes(word)))) return 0;
    return -1;
}
function matchCatalog(entries, query, options) {
    const needle = SearchText.normalized(query);
    if (!needle) return [];
    const terms = SearchText.words(needle);
    const matches = [];
    for (let index = 0; index < entries.length; ++index) {
        const entry = entries[index];
        const score = catalogScore(entry, needle, terms);
        if (score >= 0)
            matches.push({entry: entry, score: score});
    }
    matches.sort((a,b) => b.score - a.score || a.entry.title.localeCompare(b.entry.title)
                       || a.entry.id.localeCompare(b.entry.id));
    if (options && options.limit > 0 && matches.length > options.limit) {
        const retained = matches.find(item => item.entry.id === options.retainedId);
        matches.length = options.limit;
        if (retained && !matches.includes(retained)) matches[options.limit - 1] = retained;
    }
    return matches.map(item => item.entry);
}

var budgets = {apps: 6, settings: 2, actions: 2, wallpapers: 4};
var groups = ["apps", "settings", "actions", "wallpapers"];
function horizontalGroup(group) {
    return group === "apps" || group === "wallpapers";
}
function groupCapacity(group, capacities) {
    return horizontalGroup(group) ? Math.max(2, Math.floor(Number((capacities || {})[group]) || budgets[group]))
                                  : budgets[group];
}
function groupedResults(matches, query, labels, capacities, retainedId) {
    if (!SearchText.normalized(query)) return [];
    const results = [];
    groups.forEach(group => {
        const entries = matches[group] || [];
        const capacity = groupCapacity(group, capacities);
        const visible = entries.slice(0, capacity);
        // Keep an existing selection visible without expanding the compact budget.
        const retained = entries.findIndex(entry => group + ":" + entry.id === retainedId);
        if (retained >= capacity) visible[capacity - 1] = entries[retained];
        for (let i = 0; i < visible.length; ++i) {
            results.push(Object.assign({}, visible[i], {id: group + ":" + visible[i].id,
                sourceId: visible[i].id, provider: group, query: query,
                group: group, groupTitle: i === 0 ? labels[group] : ""}));
        }
    });
    ["files", "web"].forEach((kind, index) => results.push({id: "extension:" + kind, provider: "extension",
        sourceId: kind, query: query, title: labels[kind], subtitle: "", iconKind: "symbol",
        symbol: kind === "files" ? "draft" : "travel_explore", groupTitle: "", separator: index === 0}));
    return results;
}

// Pack selectable identities into visual rows; activation still uses flat IDs.
function visualRows(results, capacities) {
    const rows = [];
    results.forEach((result, index) => {
        const group = result.group || result.provider;
        const horizontal = horizontalGroup(group);
        const previous = rows[rows.length - 1];
        const cell = {result: result, index: index};
        if (horizontal && previous && previous.kind === group
                && previous.cells.length < groupCapacity(group, capacities)) {
            previous.cells.push(cell);
        } else {
            rows.push({kind: horizontal ? group : result.provider, groupTitle: result.groupTitle || "",
                separator: !!result.separator, cells: [cell]});
        }
    });
    return rows;
}

function visualRowIndex(rows, selectedIndex) {
    return rows.findIndex(row => row.cells.some(cell => cell.index === selectedIndex));
}

function navigationIndex(rows, selectedIndex, direction) {
    if (!rows.length) return -1;
    const rowIndex = visualRowIndex(rows, selectedIndex);
    if (rowIndex < 0) return rows[0].cells[0].index;
    const row = rows[rowIndex];
    const column = row.cells.findIndex(cell => cell.index === selectedIndex);
    if (direction === "left" || direction === "right") {
        const next = Math.max(0, Math.min(row.cells.length - 1, column + (direction === "left" ? -1 : 1)));
        return row.cells[next].index;
    }
    const nextRow = rows[Math.max(0, Math.min(rows.length - 1, rowIndex + (direction === "up" ? -1 : 1)))];
    return nextRow.cells[Math.min(column, nextRow.cells.length - 1)].index;
}

// A stale row or a forged ID cannot dispatch a previous query's result.
function activation(results, id, query) {
    const row = results.find(entry => entry.id === id);
    return row && row.query === query ? {provider: row.provider, sourceId: row.sourceId, query: row.query} : null;
}
