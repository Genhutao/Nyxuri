// Search terms are normalized once per catalogue revision while a query
// is active. Keep the original entries intact for deep-link activation.
function normalize(value) {
    const text = String(value || "");
    const folded = typeof text.normalize === "function" ? text.normalize("NFKC") : text;
    return folded.toLowerCase().replace(/[\s._:\/\-→]+/g, " ").trim();
}

function indexSettings(entries) {
    const rows = [];
    for (const entry of entries || []) {
        if (!entry)
            continue;
        rows.push({
            entry: entry,
            title: normalize(entry.title),
            source: normalize(entry.sourceTitle),
            aliases: [entry.id].concat(entry.aliases || []).map(normalize),
            description: normalize((entry.description || "") + " " + (entry.sourceDescription || "")),
            breadcrumb: normalize(entry.breadcrumb)
        });
    }
    return rows;
}

function termScore(row, term) {
    if (row.title === term || row.source === term)
        return 100;
    if (row.title.startsWith(term) || row.source.startsWith(term))
        return 80;
    if (row.title.includes(term) || row.source.includes(term))
        return 60;
    if (row.aliases.includes(term))
        return 55;
    if (row.aliases.some(alias => alias.includes(term)))
        return 40;
    if (row.description.includes(term))
        return 30;
    return row.breadcrumb.includes(term) ? 20 : 0;
}

function search(rows, query) {
    const phrase = normalize(query);
    if (!phrase)
        return [];
    const terms = phrase.split(" ");
    const scored = [];
    for (const row of rows) {
        let score = termScore(row, phrase);
        if (score === 0 && terms.length > 1) {
            // Unordered terms may span title, parent, aliases and description.
            // Keep complete title matches above these combinations.
            let total = 0;
            for (const term of terms) {
                const value = termScore(row, term);
                if (!value) {
                    total = 0;
                    break;
                }
                total += value;
            }
            score = total / (terms.length * 2);
        }
        if (score > 0)
            scored.push({ entry: row.entry, score: score + (row.entry.anchor ? 0 : 5) });
    }
    scored.sort((a, b) => b.score - a.score || String(a.entry.title || "").localeCompare(String(b.entry.title || "")));
    return scored.slice(0, 30).map(item => item.entry);
}
