pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Los dos colores que pywal deja para el OSD, sin roles raros entremedias:
//   special.background -> rail y tinta del knob
//   colors.color4      -> acento (fill de las tres barras)
// Prioridad ~/.cache/wal/colors.json (pywal puro); el scheme.json de Lucid
// solo se usa de respaldo y se lee con el mismo mapeo (background / term4).
Singleton {
    id: scheme

    readonly property string walPath: Quickshell.env("HOME") + "/.cache/wal/colors.json"
    readonly property string schemePath: Quickshell.env("HOME") + "/.local/state/lucid/scheme.json"

    property string rawBackground: ""
    property string rawAccent: ""
    property string rawForeground: ""

    readonly property bool loaded: rawBackground !== "" && rawAccent !== ""

    readonly property color accent: asColor(rawAccent, "#d87f8c")
    readonly property color railColor: alpha(asColor(rawBackground, "#0b1a0b"), 0.92)
    readonly property color ink: asColor(rawForeground, "#c3c5c8")
    readonly property color knobColor: asColor(rawForeground, "#c3c5c8")
    readonly property color knobInk: asColor(rawBackground, "#0b1a0b")

    function asColor(value: string, fallback: string): color {
        if (!value || value === "")
            return fallback;
        return value.charAt(0) === "#" ? value : "#" + value;
    }

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function applyFromWal(text: string): bool {
        if (!text)
            return false;
        try {
            const parsed = JSON.parse(text);
            const c = parsed.colors;
            const s = parsed.special;
            if (!c || !s || !s.background || !c.color4)
                return false;

            scheme.rawBackground = s.background;
            scheme.rawAccent = c.color4;
            scheme.rawForeground = s.foreground || "";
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
            if (!c || !c.background || !c.term4)
                return false;

            scheme.rawBackground = c.background;
            scheme.rawAccent = c.term4;
            scheme.rawForeground = c.onSurface || "";
            return true;
        } catch (e) {
            return false;
        }
    }

    function syncAll() {
        walView.reload();
        if (!applyFromWal(walView.text())) {
            schemeView.reload();
            applyFromScheme(schemeView.text());
        }
    }

    FileView {
        id: walView
        path: scheme.walPath
        watchChanges: true
        blockLoading: true

        onLoaded: scheme.applyFromWal(text())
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

    // Pywal reemplaza el archivo por inodo nuevo: el Timer reengancha el watch.
    Timer {
        interval: 1500
        repeat: true
        running: true
        onTriggered: scheme.syncAll()
    }

    Component.onCompleted: syncAll()
}
