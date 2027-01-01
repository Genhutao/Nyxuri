.import "../../services/config/ConfigSchema.js" as ConfigSchema

// Spatial preferences are distinct from the twelve values in a style.
// Use only this list for reads and writes, including older partial snippets.
var effectKeys = Object.freeze([
    "shellDetailMotion", "shellTravelScale", "shellPressScale", "shellStaggerScale",
    "shellShakeScale", "shellDefocusScale",
    "shellFocusWidth", "shellStateLayerScale", "shellSpatialDepth", "shellPointerTilt", "shellSpatialView"
]);
var maxLength = 4096;
var format = "nyxuri.spatial";
var version = 1;

function snapshot(config) {
    const values = {};
    for (const key of effectKeys)
        values[key] = config[key];
    return values;
}

function declared(base, schema) {
    const values = {};
    for (const key of effectKeys)
        values[key] = ConfigSchema.normalizeLeaf(base?.effects?.[key], schema.effects[key], key, {}, null);
    return values;
}

function defaults(schema) {
    return declared(null, schema);
}

// Exact comparison lets Restore remove a near-equal numeric override too.
function same(a, b) {
    return !!a && !!b && effectKeys.every(key => a[key] !== undefined && a[key] === b[key]);
}

function validValue(key, value, schema) {
    if (!effectKeys.includes(key))
        return false;
    const spec = schema.effects[key];
    if (spec.type === "real")
        return Number.isFinite(value) && value >= spec.min && value <= spec.max;
    return spec.type === "enum" && typeof value === "string" && spec.values.includes(value);
}

function valid(values, schema) {
    if (!ConfigSchema.isPlainObject(values))
        return false;
    const keys = Object.keys(values);
    return keys.length === effectKeys.length
        && keys.every(key => validValue(key, values[key], schema));
}

function serialize(values, schema) {
    if (!valid(values, schema))
        return "";
    return JSON.stringify({ format: format, version: version, effects: snapshot(values) });
}

// JSON.parse validates the structure. Scan the original tokens for repeated
// names (including escaped spellings) and values accepted only by Qt's JSON
// reader, e.g. .5 or 1.e-3. Older Qt JS engines have no String.matchAll.
function validTokens(text) {
    const objects = [];
    const pattern = /[{}]|"(?:[^"\\]|\\.)*"\s*:?|(-?[\d.]+(?:[eE][+-]?\d+)?)/g;
    let match;
    while ((match = pattern.exec(text)) !== null) {
        const token = match[0];
        if (match[1]) {
            if (!/^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$/.test(token)
                    || (Number(token) === 0 && /[1-9]/.test(token.split(/[eE]/, 1)[0])))
                return false;
        } else if (token === "{") {
            objects.push(new Set());
        } else if (token === "}") {
            objects.pop();
        } else if (token.endsWith(":")) {
            const key = JSON.parse(token.slice(0, -1));
            const fields = objects[objects.length - 1];
            if (fields.has(key))
                return false;
            fields.add(key);
        }
    }
    return true;
}

function parse(text, schema, base) {
    if (typeof text !== "string" || !text || text.length > maxLength)
        return null;
    let record;
    try {
        record = JSON.parse(text);
        if (!validTokens(text))
            return null;
    } catch (error) {
        return null;
    }
    if (!ConfigSchema.isPlainObject(record))
        return null;
    // Unversioned maps and {effects: ...} fragments may be partial. New
    // writers can add fields to a new minor version under shellSpatial*.
    // Unknown major versions and unrelated config sections never apply.
    const keys = Object.keys(record);
    const wrapped = keys.includes("effects");
    const versioned = wrapped && keys.length > 1;
    if (versioned && (record.format !== format || record.version !== version
            || !keys.every(key => ["format", "version", "minor", "effects"].includes(key))))
        return null;
    const minor = versioned && keys.includes("minor") ? record.minor : 0;
    if (!Number.isSafeInteger(minor) || minor < 0)
        return null;
    const input = wrapped ? record.effects : record;
    if (!ConfigSchema.isPlainObject(input))
        return null;
    const values = base == null ? defaults(schema) : snapshot(base);
    let found = false;
    for (const key of Object.keys(input)) {
        const value = input[key];
        if (effectKeys.includes(key)) {
            if (!validValue(key, value, schema))
                return null;
            values[key] = value;
            found = true;
        } else if (minor === 0 || !/^shellSpatial[A-Z][A-Za-z0-9]*$/.test(key)
                || !(Number.isFinite(value) || typeof value === "boolean" || typeof value === "string")) {
            return null;
        }
    }
    return found && valid(values, schema) ? values : null;
}

function setValue(key, value, schema, config, persist) {
    if (!config.ready || !validValue(key, value, schema))
        return false;
    // The final slider event can equal the last preview. Let the store flush it.
    config.setValue(key, value, persist);
    return true;
}

function apply(values, schema, config) {
    if (!config.ready || !valid(values, schema))
        return false;
    const before = snapshot(config);
    if (same(values, before))
        return false;
    for (const key of effectKeys) {
        if (values[key] !== before[key])
            config.setValue(key, values[key], false);
    }
    config.save();
    return true;
}
