import QtQuick
import Quickshell.Io
import qs.services
import "../../services/config/SchemaDefs.js" as SchemaDefs
import "../../services/config/ConfigSchema.js" as Schema
import "../../commons/Toml.js" as Toml
import "ThemeStyleValues.js" as Styles

// Created only by the style tab. All persistent changes go through the
// existing diff-only store; there is no IPC helper, watcher or startup scan.
QtObject {
    id: root

    readonly property bool editable: PersonalizationConfig.ready && !ConfigService.degraded
        && !ConfigService.loading && !ConfigService.promotePending
    readonly property var current: Styles.snapshot(PersonalizationConfig)
    readonly property var declared: {
        const base = ConfigService.userBase;
        const shape = SchemaDefs.SCHEMA;
        const effects = {};
        for (const key of Styles.effectKeys)
            effects[key] = Schema.normalizeLeaf(base.effects?.[key], shape.effects[key], key, {}, null);
        return {
            theme: { matugenScheme: Schema.normalizeLeaf(base.theme?.matugenScheme, shape.theme.matugenScheme, "matugenScheme", {}, null) },
            effects: effects
        };
    }
    readonly property bool canRestore: root.editable && !Styles.same(root.current, root.declared)
    readonly property bool canUndo: root.editable && !!ThemeService.previousInterfaceStyle
        && !Styles.same(root.current, ThemeService.previousInterfaceStyle)

    property var presets: []
    property bool loadFailed: false
    readonly property var savedSource: ConfigService.getSection("interfaceStyles.saved", [])
    readonly property bool libraryValid: Styles.validateLibrary(root.savedSource, SchemaDefs.SCHEMA, false)
    readonly property var saved: root.libraryValid ? root.savedSource : []
    readonly property bool canSave: root.editable && root.libraryValid && root.activeSaved < 0
        && root.saved.length < Styles.savedLimit
    readonly property int activePreset: root.presets.findIndex(row => Styles.same(row, root.current))
    readonly property int activeSaved: root.saved.findIndex(row => Styles.same(row, root.current))

    readonly property FileView catalogFile: FileView {
        path: Paths.shareRoot + "/commons/assets/style-presets.json"
        watchChanges: false
        onLoaded: {
            let rows = null;
            try {
                rows = JSON.parse(this.text());
            } catch (e) {
                root.loadFailed = true;
                return;
            }
            root.loadFailed = !Styles.validateLibrary(rows, SchemaDefs.SCHEMA, true);
            root.presets = root.loadFailed ? [] : rows;
        }
        onLoadFailed: root.loadFailed = true
    }

    function styleToml() {
        return Styles.serialize(PersonalizationConfig, SchemaDefs.SCHEMA, Toml);
    }

    function activate(record, undo) {
        const previous = root.current;
        if (!root.editable || !Styles.apply(record, SchemaDefs.SCHEMA, PersonalizationConfig, ThemeService))
            return false;
        ThemeService.previousInterfaceStyle = undo ? null : previous;
        return true;
    }

    function nameTaken(name) {
        return root.saved.some(row => Styles.nameKey(row.name) === Styles.nameKey(name));
    }

    function saveCurrent(name) {
        if (!root.canSave || !Styles.validName(name) || root.nameTaken(name))
            return false;
        const style = Styles.snapshot(PersonalizationConfig);
        if (!Styles.valid(style, SchemaDefs.SCHEMA))
            return false;
        style.name = name.trim();
        ConfigService.updateSection("interfaceStyles.saved", root.saved.concat([style]));
        return true;
    }

    function remove(record) {
        if (!root.editable || !record)
            return false;
        // A reload may have reordered or replaced the record while its
        // confirmation dialog was open. Never remove by a stale row number.
        const index = root.saved.findIndex(item => item.name === record.name && Styles.same(item, record));
        if (index < 0)
            return false;
        const next = root.saved.slice();
        next.splice(index, 1);
        ConfigService.updateSection("interfaceStyles.saved", next);
        return true;
    }
}
