// The service stores oldest first. Keep the existing 20-message expansion
// limit, but copy only the visible tail of a potentially long history.
function visibleMessages(messages, expanded) {
    return messages.slice(expanded ? -20 : -2).reverse();
}

function selectedIndex(messages, id, fallback) {
    if (!messages.length)
        return -1;
    const index = messages.findIndex(message => message.notificationId === id);
    return index < 0 ? Math.max(0, Math.min(messages.length - 1, fallback)) : index;
}

// Only move enough to expose the selected row. A message may be taller
// than the entire viewport, in which case keep its beginning on screen.
function revealOffset(origin, offset, viewport, content, start, length) {
    if (viewport <= 0 || content <= viewport)
        return origin;
    const end = start + length;
    let next = offset;
    if (start < offset || length > viewport)
        next = start;
    else if (end > offset + viewport)
        next = end - viewport;
    return Math.max(origin, Math.min(origin + content - viewport, next));
}
