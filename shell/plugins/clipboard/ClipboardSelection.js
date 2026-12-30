.pragma library

const LIMIT = 32;
const SEPARATORS = ["\n", " ", ", "];

function selectable(entry) {
    return !!entry && entry.payloadKind === "text" &&
        (entry.isPin ? String(entry.id || "").startsWith("pin:") : /^[0-9]{1,20}$/.test(String(entry.id || "")));
}

function toggle(ids, entry, extend) {
    if (!selectable(entry))
        return {ids: ids, error: "type"};
    const id = String(entry.id);
    const pos = ids.indexOf(id);
    if (pos >= 0)
        return {ids: extend ? ids : ids.filter(value => value !== id)};
    if (ids.length >= LIMIT)
        return {ids: ids, error: "limit"};
    return {ids: ids.concat(id)};
}

function originals(ids, byId) {
    return ids.map(id => byId[id]?.isPin ? byId[id].searchText : byId[id]?.rawLine);
}

function stillSelected(ids, byId, previous) {
    if (ids.length !== previous.length)
        return false;
    const current = originals(ids, byId);
    return ids.every((id, i) => selectable(byId[id]) && current[i] === previous[i]);
}

function request(ids, byId, separatorIndex) {
    if (!ids.length || ids.length > LIMIT || !SEPARATORS[separatorIndex])
        return "";
    const items = [];
    for (let i = 0; i < ids.length; i++) {
        const id = ids[i];
        const entry = byId[id];
        if (!selectable(entry) || String(entry.id) !== id || ids.indexOf(id) !== i)
            return "";
        // Never use the clipped preview. Only pinned text is already complete.
        if (entry.isPin) {
            const text = String(entry.searchText || "");
            if (!text || text.length > 8000)
                return "";
            items.push({text: text});
        } else {
            items.push({id: id});
        }
    }
    return JSON.stringify({items: items, separator: SEPARATORS[separatorIndex]});
}
