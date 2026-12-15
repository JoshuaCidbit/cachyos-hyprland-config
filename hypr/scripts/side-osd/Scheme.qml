pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// the palette pywal leaves behind, read the way wal/lib/colors.sh applies it:
// wal-to-hyprland.py turns every wallpaper into ~/.local/state/lucid/scheme.json
// and ~/.cache/wal/colors.json keeps the raw terminal palette behind it. the
// fallbacks only stand in until the first theme has been applied.
Singleton {
    id: scheme

    readonly property string schemePath: Quickshell.env("HOME") + "/.local/state/lucid/scheme.json"
    readonly property string walPath: Quickshell.env("HOME") + "/.cache/wal/colors.json"

    property var colours: ({})
    property var wal: ({})

    readonly property bool loaded: scheme.colours && Object.keys(scheme.colours).length > 0

    readonly property color accent: tone("primary")
    // lucid's palette, the one the shell colours itself with: the accent is
    // the pywal "primary" role, and the rail carries the same punch dial
    readonly property color railColor: alpha(tone("surfaceContainerHigh"), 0.92)
    readonly property color ink: tone("onSurface")
    readonly property color knobColor: tone("inverseSurface")
    readonly property color knobInk: tone("inverseOnSurface")

    // lucid's dark theme, the one the shell ships with
    readonly property var fallbackColours: ({
            "primary": "#d87f8c",
            "surfaceContainerHigh": "#27354e",
            "onSurface": "#c3c5c8",
            "inverseSurface": "#c3c5c8",
            "inverseOnSurface": "#233148"
        })

    // scheme.json holds bare hex, the wal cache holds it with the "#"
    function asHex(value) {
        if (!value || value === "")
            return "";

        const text = String(value);
        return text.charAt(0) === "#" ? text : "#" + text;
    }

    // the raw pywal cache has no M3 roles: map the slots colors.sh reads
    function walTone(key) {
        const colours = scheme.wal ? scheme.wal.colors : null;
        const special = scheme.wal ? scheme.wal.special : null;
        if (!colours || !special)
            return "";

        if (key === "primary")
            return asHex(colours.color4);

        if (key === "surfaceContainerHigh")
            return asHex(colours.color0);

        if (key === "onSurface")
            return asHex(special.foreground);

        if (key === "inverseSurface")
            return asHex(special.foreground);

        if (key === "inverseOnSurface")
            return asHex(special.background);

        return "";
    }

    function tone(key): color {
        const fromScheme = scheme.colours ? scheme.colours[key] : null;
        if (fromScheme)
            return asHex(fromScheme);

        const fromWal = walTone(key);
        if (fromWal)
            return fromWal;

        return scheme.fallbackColours[key];
    }

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    FileView {
        id: schemeView

        path: scheme.schemePath
        watchChanges: true
        blockLoading: true

        // 0.3.2's FileView exposes the body through text(), not a text
        // property: JSON.parse(text) would parse a function and silently
        // leave the fallbacks up
        function ingest() {
            try {
                const parsed = JSON.parse(schemeView.text());
                scheme.colours = parsed.colours || ({});
            } catch (e) {
                // unreadable, or half written: the wal cache and fallbacks answer
            }
        }

        onLoaded: ingest()
        onFileChanged: reload()
    }

    FileView {
        id: walView

        path: scheme.walPath
        watchChanges: true
        blockLoading: true

        function ingest() {
            try {
                scheme.wal = JSON.parse(walView.text());
            } catch (e) {
                // same as above: fall through to the shipped colours
            }
        }

        onLoaded: ingest()
        onFileChanged: reload()
    }

    // a FileView cannot watch a path that does not exist yet, and a cold
    // start has no scheme: poll slowly until the first theme lands, then let
    // the watcher take over
    Timer {
        interval: 2000
        repeat: true
        running: !scheme.loaded

        onTriggered: {
            schemeView.reload();
            walView.reload();
        }
    }
}
