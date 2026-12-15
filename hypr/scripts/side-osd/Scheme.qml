pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: scheme

    // Misma fuente exacta que usa Lucid en ~/.config/quickshell/Theme.qml
    readonly property string matugenPath: Quickshell.env("HOME") + "/.cache/quickshell/matugen.json"
    readonly property string schemePath: Quickshell.env("HOME") + "/.local/state/lucid/scheme.json"

    property string rawPrimary: ""
    property string rawBackground: ""
    property string rawSurface: ""
    property string rawOnSurface: ""
    property string rawInverseSurface: ""

    readonly property bool loaded: rawPrimary !== ""

    readonly property color accent: asColor(rawPrimary, "#23aae7")
    readonly property color railColor: alpha(asColor(rawSurface || rawBackground, "#0b1a0b"), 0.92)
    readonly property color ink: asColor(rawOnSurface, "#c3c5c8")
    readonly property color knobColor: asColor(rawInverseSurface || rawOnSurface, "#c3c5c8")
    readonly property color knobInk: asColor(rawBackground, "#0b1a0b")

    function asColor(value: string, fallback: string): color {
        if (!value || value === "")
            return fallback;
        return value.charAt(0) === "#" ? value : "#" + value;
    }

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    // Soporta tanto el formato plano { "primary": "#..." } como el anidado { "colors": { "primary": { "dark": "#..." } } }
    function extractTone(obj: var, key: string, mode: string): string {
        if (!obj)
            return "";
        const val = obj[key];
        if (!val)
            return "";
        if (typeof val === "string")
            return val;
        if (typeof val === "object")
            return val[mode] || val.default || val.dark || "";
        return "";
    }

    function applyFromMatugen(text: string): bool {
        if (!text)
            return false;
        try {
            const parsed = JSON.parse(text);
            const rootObj = parsed.colors || parsed.colours || parsed;
            const primary = extractTone(rootObj, "primary", "dark");
            if (!primary)
                return false;

            scheme.rawPrimary = primary;
            scheme.rawBackground = extractTone(rootObj, "background", "dark");
            scheme.rawSurface = extractTone(rootObj, "surface_container", "dark")
                || extractTone(rootObj, "surfaceContainer", "dark")
                || scheme.rawBackground;
            scheme.rawOnSurface = extractTone(rootObj, "on_surface", "dark")
                || extractTone(rootObj, "onSurface", "dark");
            scheme.rawInverseSurface = extractTone(rootObj, "inverse_surface", "dark")
                || extractTone(rootObj, "inverseSurface", "dark")
                || scheme.rawOnSurface;
            return true;
        } catch (e) {
            return false;
        }
    }

    function applyFromScheme(text: string): bool {
        if (!text)
            return false;
        try {
            const parsed = JSON.parse(text);
            const c = parsed.colours || parsed.colors;
            if (!c || !c.primary)
                return false;

            scheme.rawPrimary = c.primary;
            scheme.rawBackground = c.background || "";
            scheme.rawSurface = c.surfaceContainer || c.background || "";
            scheme.rawOnSurface = c.onSurface || "";
            scheme.rawInverseSurface = c.inverseSurface || c.onSurface || "";
            return true;
        } catch (e) {
            return false;
        }
    }

    function syncAll() {
        matugenView.reload();
        if (!applyFromMatugen(matugenView.text())) {
            schemeView.reload();
            applyFromScheme(schemeView.text());
        }
    }

    FileView {
        id: matugenView
        path: scheme.matugenPath
        watchChanges: true
        blockLoading: true

        onLoaded: scheme.applyFromMatugen(text())
        onFileChanged: reload()
    }

    FileView {
        id: schemeView
        path: scheme.schemePath
        watchChanges: true
        blockLoading: true

        onLoaded: {
            if (!scheme.loaded)
                scheme.applyFromScheme(text());
        }
        onFileChanged: reload()
    }

    Timer {
        interval: 1500
        repeat: true
        running: true
        onTriggered: scheme.syncAll()
    }

    Component.onCompleted: syncAll()
}