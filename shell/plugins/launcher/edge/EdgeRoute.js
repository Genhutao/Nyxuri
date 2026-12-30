.pragma library
.import "../../../commons/SpotlightCommands.js" as Commands
.import "../SpotlightSession.js" as Session

// Keep typed prefixes in the field. Only the payload enters the provider,
// including when the user pastes an entire "/search …" or "/files …".
function route(mode, text) {
    if (Session.tools.includes(mode))
        return {mode: mode, query: text};
    if (mode === "apps" && text.startsWith("="))
        return {mode: "calculator", query: text.slice(1)};
    const parsed = Session.route({mode: mode, tool: "", literal: false}, text);
    if (parsed.kind === "commands")
        return {mode: "commands", query: parsed.query};
    if (parsed.kind !== "slash")
        return {mode: mode, query: parsed.query};
    const command = Commands.exact(parsed.name);
    if (command && (command.kind === "tool" || command.kind === "mode"))
        return {mode: command.value === "search" ? "apps" : command.value, query: parsed.arguments};
    return {mode: "commands", query: parsed.name, arguments: parsed.arguments};
}
