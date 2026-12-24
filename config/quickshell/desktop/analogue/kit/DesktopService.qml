pragma Singleton
import QtQuick
import Quickshell
import qs.common as Our

// impasto's ink for a widget (the colours an instrument draws in), from our
// theme: the widgets' glass behind, the text and the accent on it.
Singleton {
    function inkFor(widget: var): var {
        return {
            ground: Our.Theme.surfaceContainerLowest,
            border: Our.Theme.withAlpha(Our.Theme.text, 0.14),
            text: Our.Theme.text,
            muted: Our.Theme.textMuted,
            accent: Our.Theme.primary,
            accentText: Our.Theme.primaryContent,
            raised: Our.Theme.tileFillHigh,
            dim: Our.Theme.withAlpha(Our.Theme.text, 0.3),
            red: Our.Theme.error,
            green: "#5fcf86",
            yellow: "#ffc94d",
            blue: "#6f9cff",
            paper: "#fbf7ee"
        };
    }
}
