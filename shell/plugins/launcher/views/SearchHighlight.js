.pragma library
.import "../SearchText.js" as SearchText

function escapeHtml(text) {
    return String(text || "")
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;");
}

// Use complete matches only. Keep combining marks, emoji and HTML escapes
// intact even when folding a character changes its UTF-16 length.
function highlightContent(content, query, accentColor) {
    const raw = String(content || "");
    const needle = SearchText.normalized(query);
    if (needle.length === 0 || !raw)
        return escapeHtml(raw);

    const text = SearchText.fold(raw);
    const hit = text.indexOf(needle);
    const spans = [];
    if (hit >= 0) {
        spans.push([hit, hit + needle.length]);
    } else {
        const terms = SearchText.words(needle);
        if (terms) {
            for (const term of terms) {
                const offset = text.indexOf(term);
                if (offset >= 0) spans.push([offset, offset + term.length]);
            }
            spans.sort((a, b) => a[0] - b[0]);
        } else {
            let offset = 0;
            for (const character of needle) {
                const next = text.indexOf(character, offset);
                if (next < 0) return escapeHtml(raw);
                offset = next + character.length;
                spans.push([next, offset]);
            }
        }
    }
    if (!spans.length) return escapeHtml(raw);
    let boundaries = null;
    if (text.length !== raw.length) {
        boundaries = [0];
        let end = 0;
        for (const character of raw) {
            end += character.length;
            const length = SearchText.fold(character).length;
            if (!length) boundaries[boundaries.length - 1] = end;
            for (let j = 0; j < length; j++) boundaries.push(end);
        }
    }
    const prefix = `<font color="${accentColor}"><b>`;
    const suffix = `</b></font>`;

    let result = "";
    let lastIndex = 0;
    for (let i = 0; i < spans.length; i++) {
        const start = spans[i][0];
        let end = spans[i][1];
        while (i + 1 < spans.length && spans[i + 1][0] <= end)
            end = Math.max(end, spans[++i][1]);
        const from = boundaries ? boundaries[start] : start;
        const to = boundaries ? boundaries[end] : end;
        if (from > lastIndex) result += escapeHtml(raw.slice(lastIndex, from));
        if (to > from) result += prefix + escapeHtml(raw.slice(from, to)) + suffix;
        lastIndex = to;
    }
    if (lastIndex < raw.length)
        result += escapeHtml(raw.slice(lastIndex));
    return result;
}
