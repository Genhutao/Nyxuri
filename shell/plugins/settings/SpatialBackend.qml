import QtQuick
import qs.services
import "../../services/config/SchemaDefs.js" as SchemaDefs
import "SpatialValues.js" as Spatial

// Only alive on the spatial tab. A slider gesture contributes one history
// entry and one save, irrespective of the number of pointer samples.
QtObject {
    id: root

    readonly property bool editable: PersonalizationConfig.ready && !ConfigService.degraded
        && !ConfigService.loading && !ConfigService.promotePending
    readonly property var current: Spatial.snapshot(PersonalizationConfig)
    readonly property var declared: Spatial.declared(ConfigService.userBase, SchemaDefs.SCHEMA)
    readonly property bool canRestore: root.editable && !Spatial.same(root.current, root.declared)
    readonly property bool canUndo: root.editable && !root.preview && root.past.length > 0
        && Spatial.same(root.current, root.latest)
    readonly property bool canRedo: root.editable && !root.preview && root.future.length > 0
        && Spatial.same(root.current, root.latest)

    property var past: []
    property var future: []
    property var latest: null
    property var preview: null
    property string previewKey: ""
    property var previewValue: null

    function serialize() {
        return Spatial.serialize(root.current, SchemaDefs.SCHEMA);
    }

    function parse(text) {
        return Spatial.parse(text, SchemaDefs.SCHEMA, root.current);
    }

    function changes(values) {
        return values ? Spatial.effectKeys.filter(key => root.current[key] !== values[key]) : [];
    }

    function remember(before) {
        const after = Spatial.snapshot(PersonalizationConfig);
        if (Spatial.same(before, after))
            return;
        // A profile reloaded by another writer starts a new history.
        const previous = Spatial.same(before, root.latest) ? root.past : [];
        root.past = previous.slice(-15).concat([before]);
        root.future = [];
        root.latest = after;
    }

    function change(key, value, persist) {
        if (!root.editable)
            return false;
        if (root.preview && root.previewKey !== key) {
            if (!Spatial.validValue(key, value, SchemaDefs.SCHEMA))
                return false;
            root.finishPreview();
        } else if (root.preview && root.current[key] !== root.previewValue) {
            // Another writer took over this axis. A stale release cannot
            // overwrite it. A new drag sample starts from the external value.
            const stale = persist !== false && value === root.previewValue;
            root.clearPreview();
            if (stale)
                return false;
        }
        // A quick setting can change projection during a slider drag. Preserve
        // those external edits and only rewind the axis the gesture owns.
        const finishing = root.preview !== null && persist !== false;
        const before = finishing ? Spatial.snapshot(root.current) : root.preview || root.current;
        if (finishing)
            before[key] = root.preview[key];
        if (!Spatial.setValue(key, value, SchemaDefs.SCHEMA, PersonalizationConfig, persist !== false))
            return false;
        if (persist === false) {
            root.preview = before;
            root.previewKey = key;
            root.previewValue = root.current[key];
        } else {
            root.clearPreview();
            root.remember(before);
        }
        return true;
    }

    function clearPreview() {
        root.preview = null;
        root.previewKey = "";
        root.previewValue = null;
    }

    function finishPreview() {
        if (!root.preview)
            return;
        if (root.editable && root.current[root.previewKey] === root.previewValue)
            root.change(root.previewKey, root.previewValue, true);
        else
            root.clearPreview();
    }

    function apply(values) {
        if (!root.editable)
            return false;
        if (root.preview) {
            // A rejected or unchanged import leaves the current gesture intact.
            if (!Spatial.valid(values, SchemaDefs.SCHEMA) || Spatial.same(values, root.current))
                return false;
            root.finishPreview();
        }
        const before = root.current;
        if (!Spatial.apply(values, SchemaDefs.SCHEMA, PersonalizationConfig))
            return false;
        root.remember(before);
        return true;
    }

    function step(redo) {
        if (redo ? !root.canRedo : !root.canUndo)
            return;
        const from = redo ? root.future : root.past;
        const before = root.current;
        if (!Spatial.apply(from[from.length - 1], SchemaDefs.SCHEMA, PersonalizationConfig))
            return;
        if (redo) {
            root.past = root.past.concat([before]);
            root.future = from.slice(0, -1);
        } else {
            root.future = root.future.concat([before]);
            root.past = from.slice(0, -1);
        }
        root.latest = Spatial.snapshot(PersonalizationConfig);
    }

    onEditableChanged: {
        if (!root.editable && root.preview) {
            // A cancelled preview must not leak into the next unrelated
            // save. A concurrent quick action may already have persisted it.
            const key = root.previewKey;
            if (root.current[key] === root.previewValue) {
                const saved = ConfigService.rawConfig?.effects?.[key] ?? root.preview[key];
                Spatial.setValue(key, saved, SchemaDefs.SCHEMA, PersonalizationConfig, false);
            }
            root.clearPreview();
        }
    }
}
