.pragma library

function constants(qt) {
    return {
        Key_1: qt.Key_1,
        Key_9: qt.Key_9,
        Menu: qt.Key_Menu,
        H: qt.Key_H,
        M: qt.Key_M,
        Comma: qt.Key_Comma,
        PageUp: qt.Key_PageUp,
        PageDown: qt.Key_PageDown,
        Home: qt.Key_Home,
        End: qt.Key_End,
        Escape: qt.Key_Escape,
        Backtab: qt.Key_Backtab,
        Tab: qt.Key_Tab,
        Down: qt.Key_Down,
        Up: qt.Key_Up,
        J: qt.Key_J,
        N: qt.Key_N,
        K: qt.Key_K,
        P: qt.Key_P,
        Left: qt.Key_Left,
        Right: qt.Key_Right,
        Space: qt.Key_Space,
        Return: qt.Key_Return,
        Enter: qt.Key_Enter,
        V: qt.Key_V,
        C: qt.Key_C,
        Z: qt.Key_Z,
        Backslash: qt.Key_Backslash,
        Delete: qt.Key_Delete,
        D: qt.Key_D
    };
}

function resolveKeyAction(event, keys, state) {
    const ctrl = event.ctrl === true;
    const shift = event.shift === true;
    const alt = event.alt === true;
    const key = event.key;
    const count = Number(state.count || 0);
    const currentIndex = Number(state.currentIndex);

    const ignored = {action: "", accepted: true};
    const enter = key === keys.Return || key === keys.Enter;
    const quick = alt && key >= keys.Key_1 && key <= keys.Key_9;
    const remove = key === keys.Delete || (ctrl && key === keys.D);

    // Let the editor own deletion and undo when a search is being edited.
    if (state.editing && ((key === keys.Delete && !shift) || (ctrl && key === keys.Z)))
        return {action: "", accepted: false};
    if (state.repeating && (remove || enter || quick || key === keys.Escape ||
        (ctrl && [keys.D, keys.M, keys.H, keys.P, keys.Z, keys.C, keys.V, keys.Comma].indexOf(key) >= 0)))
        return ignored;
    if (ctrl && key === keys.H)
        return {action: "togglePrivacy", accepted: true};
    if (state.privacy)
        return key === keys.Escape ? {action: "requestClose", accepted: true} : ignored;
    if (key !== keys.Escape) {
        if (state.joining)
            return ignored;
        if (state.showClearConfirm)
            return shift && key === keys.Delete ? {action: "clearAll", accepted: true} : ignored;
        if (!state.quickPreviewOpen && ctrl && key === keys.M)
            return {action: "toggleSelection", index: currentIndex, accepted: true};
        if (state.selecting) {
            if (enter)
                return {action: "copySelection", accepted: true};
            if (ctrl && key === keys.Comma)
                return {action: "cycleSeparator", accepted: true};
            if (quick || (key === keys.Space && (ctrl || !state.searchText)))
                return {action: "toggleSelection", index: quick ? key - keys.Key_1 : currentIndex, accepted: true};
            if (remove || key === keys.Menu || (ctrl && (key === keys.P || key === keys.Z || (shift && (key === keys.C || key === keys.V)))))
                return ignored;
        }
        if (!state.quickPreviewOpen && shift && (key === keys.Up || key === keys.Down))
            return {action: "extendSelection", delta: key === keys.Down ? 1 : -1, accepted: true};
        if (key === keys.PageUp || key === keys.PageDown)
            return {action: "movePage", delta: key === keys.PageDown ? 1 : -1, accepted: true};
        if (!state.searchText && (key === keys.Home || key === keys.End))
            return {action: "moveTo", index: key === keys.Home ? 0 : count - 1, accepted: true};
    }

    if (alt && key >= keys.Key_1 && key <= keys.Key_9) {
        const targetIdx = key - keys.Key_1;
        if (targetIdx < count) {
            return {
                action: "activate",
                select: true,
                index: targetIdx,
                keepOpen: shift,
                plainText: false,
                autoPaste: !shift,
                accepted: true
            };
        }
        return {
            action: "",
            accepted: true
        };
    }

    if (key === keys.Menu) {
        if (currentIndex >= 0 && currentIndex < count)
            return {action: "contextMenu", index: currentIndex, accepted: true};
        return {action: "", accepted: true};
    }

    if (key === keys.Escape) {
        if (state.menuOpened)
            return {action: "closeMenu", accepted: true};
        if (state.quickPreviewOpen)
            return {action: "closePreview", accepted: true};
        if (state.showClearConfirm)
            return {action: "cancelClear", accepted: true};
        if (state.selecting)
            return {action: "cancelSelection", accepted: true};
        if (state.searchText !== "")
            return {action: "clearSearch", accepted: true};
        if (state.activeCategory !== "all")
            return {action: "resetCategory", accepted: true};
        return {action: "requestClose", accepted: true};
    }

    if (key === keys.Backtab || (shift && key === keys.Tab)) {
        if (state.notesMode)
            return {action: "", accepted: true};
        return {action: "cycleCategory", delta: -1, accepted: true};
    }

    if (key === keys.Tab) {
        if (state.notesMode)
            return {action: "", accepted: true};
        return {action: "cycleCategory", delta: 1, accepted: true};
    }

    if (key === keys.Down || (ctrl && (key === keys.J || key === keys.N)))
        return {action: "moveVertical", delta: 1, accepted: true};

    if (key === keys.Up || (ctrl && (key === keys.K || key === keys.P))) {
        if (ctrl && key === keys.P)
            return {action: "pinAt", index: currentIndex, accepted: true};
        return {action: "moveVertical", delta: -1, accepted: true};
    }

    if (state.notesMode && (key === keys.Left || key === keys.Right) && (ctrl || alt || state.searchText === ""))
        return {action: "moveHorizontal", delta: key === keys.Right ? 1 : -1, accepted: true};

    if ((state.notesMode || state.narrowDetails) && key === keys.Space && (ctrl || state.searchText === "")) {
        if (state.selectedEntryId !== "")
            return {action: "toggleQuickPreview", accepted: true};
        return {action: "", accepted: true};
    }

    if (key === keys.Return || key === keys.Enter) {
        return {
            action: "activate",
            select: false,
            index: currentIndex,
            keepOpen: shift,
            plainText: false,
            autoPaste: !shift,
            accepted: true
        };
    }

    if (ctrl && shift && key === keys.V) {
        return {
            action: "activate",
            select: false,
            index: currentIndex,
            keepOpen: false,
            plainText: true,
            autoPaste: true,
            accepted: true
        };
    }

    if (ctrl && shift && key === keys.C) {
        return {
            action: "activate",
            select: false,
            index: currentIndex,
            keepOpen: false,
            plainText: true,
            autoPaste: false,
            accepted: true
        };
    }

    if (ctrl && key === keys.Z)
        return {action: "undoDelete", accepted: true};

    if (ctrl && key === keys.Backslash)
        return {action: "cycleLayout", accepted: true};

    if (key === keys.Delete && shift) {
        if (count > 0 && state.hasHistory !== false)
            return {action: "askClear", accepted: true};
        return {action: "", accepted: true};
    }

    if (key === keys.Delete || (ctrl && key === keys.D))
        return {action: "deleteAt", index: currentIndex, accepted: true};

    return {action: "", accepted: false};
}
