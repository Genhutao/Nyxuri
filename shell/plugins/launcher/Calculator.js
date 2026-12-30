.pragma library

// Accept only arithmetic before passing a single argument to the existing
// restricted AST calculator. Never forward ordinary search queries or URLs.
function expression(text) {
    return String(text || "").trim().replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-");
}

function command(backend, input) {
    if (!input || input.length > 256 || /[^0-9eE+*./%() \t-]/.test(input))
        return [];
    return [backend, "tool", "calculator", "--expression=" + input];
}

function result(text, input, exitCode) {
    try {
        const response = JSON.parse(text);
        if (response.schemaVersion === 1 && response.command === "tool.calculator"
                && response.expression === input) {
            if (exitCode === 0 && response.ok === true && response.state === "valid"
                    && typeof response.answer === "string" && /^-?\d+(?:\.\d+)?(?:e[+-]?\d+)?$/i.test(response.answer)
                    && isFinite(Number(response.answer)))
                return {answer: response.answer};
            if (response.ok === false && response.error?.code === "invalid_expression")
                return {invalid: true};
        }
    } catch (_) {
        // The backend may be unavailable or from an incompatible release.
    }
    return {};
}
