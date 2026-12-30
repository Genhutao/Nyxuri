.pragma library

// Keep identifiers, URLs and labels intact. Folding is for local matching only.
function fold(value) {
    const lower = String(value || "").toLocaleLowerCase();
    return /[^\x00-\x7f]/.test(lower) && typeof lower.normalize === "function"
            ? lower.normalize("NFD").replace(/[\u0300-\u036f]/g, "") : lower;
}

function normalized(value) {
    return fold(value).trim();
}

function words(needle) {
    return /\s/.test(needle) ? needle.split(/\s+/) : null;
}

function isWordStart(text, query, firstIndex) {
    for (let i = firstIndex; i >= 0; i = text.indexOf(query, i + 1)) {
        if (i === 0 || /[\s._/-]/.test(text.charAt(i - 1)))
            return true;
    }
    return false;
}
