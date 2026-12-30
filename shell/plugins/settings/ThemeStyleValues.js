// A style is a value, never a second source of truth or an arbitrary config
// patch. Detect the selected tile by comparing these keys with the live UI.
var effectKeys = [
    "shellDensityScale", "shellFontScale", "shellStrongText",
    "shellCornerRadiusScale", "shellBackgroundOpacity", "shellContentTransparency",
    "shellGlobalBorderEnabled", "shellGlobalBorderOpacity", "shellBlurEnabled",
    "shellMotionScheme", "shellMotionSpeedScale"
];
var savedLimit = 8;
var nameLimit = 32;

function snapshot(config) {
    const effects = {};
    for (const key of effectKeys)
        effects[key] = config[key];
    return { theme: { matugenScheme: config.matugenScheme }, effects: effects };
}

// Only copy these values. In particular, a saved style name, wallpaper path
// and unrelated config tables must never enter the clipboard fragment.
function serialize(config, schema, toml) {
    if (!config.ready)
        return "";
    const record = snapshot(config);
    if (!valid(record, schema))
        return "";
    for (const key of effectKeys) {
        const value = record.effects[key];
        if (typeof value !== "number")
            continue;
        // Contrast sliders invert percentages, e.g. 1 - 0.9. Drop floating
        // point noise without rounding more precise user-authored values.
        const rounded = Math.round(value * 100) / 100;
        if (Math.abs(value - rounded) < 1e-12)
            record.effects[key] = rounded;
    }
    return toml.stringify(record);
}

function same(a, b) {
    if (!a || !b || a.theme.matugenScheme !== b.theme.matugenScheme)
        return false;
    return effectKeys.every(key => {
        const left = a.effects[key];
        const right = b.effects[key];
        return typeof left === "number" && typeof right === "number"
            ? Math.abs(left - right) < 0.000001 : left === right;
    });
}

function validValue(value, spec) {
    if (spec.type === "real")
        return Number.isFinite(value) && value >= spec.min && value <= spec.max;
    if (spec.type === "bool")
        return typeof value === "boolean";
    return spec.type === "enum" && spec.values.includes(value);
}

function valid(record, schema) {
    return !!record?.theme && !!record.effects
        && validValue(record.theme.matugenScheme, schema.theme.matugenScheme)
        && effectKeys.every(key => validValue(record.effects[key], schema.effects[key]));
}

function nameKey(name) {
    const text = name.trim();
    return (typeof text.normalize === "function" ? text.normalize("NFKC") : text).toLowerCase();
}

function validName(name) {
    return typeof name === "string" && name.length <= nameLimit && name.trim().length > 0
        && !/[\x00-\x1f\x7f-\x9f\u2028\u2029]/.test(name);
}

function validateLibrary(records, schema, builtIn) {
    if (!Array.isArray(records) || records.length > (builtIn ? 24 : savedLimit)
            || (builtIn && records.length === 0))
        return false;
    const names = new Set();
    const ids = new Set();
    for (const row of records) {
        if (!valid(row, schema) || !validName(row.name) || names.has(nameKey(row.name)))
            return false;
        names.add(nameKey(row.name));
        if (builtIn) {
            if (typeof row.id !== "string" || !/^[a-z][a-z0-9-]*$/.test(row.id)
                    || ids.has(row.id) || !validName(row.zh))
                return false;
            ids.add(row.id);
        }
    }
    return true;
}

// Stage the known effects before committing once. The existing scheme setter
// also saves the staged values and queues one palette refresh when needed.
function apply(record, schema, config, theme) {
    if (!valid(record, schema) || !config.ready)
        return false;
    const before = snapshot(config);
    if (same(before, record))
        return false;
    for (const key of effectKeys)
        config.setValue(key, record.effects[key], false);
    if (before.theme.matugenScheme !== record.theme.matugenScheme)
        theme.setMatugenScheme(record.theme.matugenScheme);
    else
        config.save();
    return true;
}
