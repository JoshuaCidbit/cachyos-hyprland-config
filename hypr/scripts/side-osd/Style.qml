pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// lucid's design tokens, mirrored. singletons do not cross quickshell
// instances, and this strip runs in its own, so the few tokens the bands need
// are repeated here with the values ~/.config/quickshell/Theme.qml uses.
Singleton {
    id: style

    readonly property string fontFamily: "Google Sans Flex"
    readonly property string iconFont: "Material Symbols Rounded"

    FontLoader {
        source: "file://" + Quickshell.env("HOME") + "/.config/quickshell/assets/fonts/GoogleSansFlex.ttf"
    }

    property real uiScale: 1.05
    property real cornerScale: 1
    property real fontScale: 1
    readonly property real typeBaseline: 0.9
    readonly property real effectiveFontScale: style.fontScale * style.typeBaseline * style.uiScale

    // the corner rounding dial: a radius through both the dial and the size,
    // and a pill that is half its short side and never rounder than that
    function dp(px: real): real {
        return Math.round(px * style.uiScale);
    }
    function rad(px: real): real {
        return px < 8 ? style.dp(px) : Math.round(px * style.uiScale * style.cornerScale);
    }
    function pill(size: real): real {
        return size / 2 * Math.min(1, style.cornerScale);
    }
    function fs(px: real): real {
        return Math.round(px * style.effectiveFontScale);
    }

    // the ui scale, corner rounding and font scale come from the same prefs
    // Theme.qml reads; watching the file keeps this strip in step after a
    // change in Settings > General without a restart
    FileView {
        id: prefsJson

        path: Quickshell.env("HOME") + "/.config/quickshell/lucidprefs/prefs.json"
        watchChanges: true
        blockLoading: true

        function ingest() {
            try {
                const p = JSON.parse(prefsJson.text());
                style.uiScale = Math.max(0.7, Math.min(1.3, p.uiScale || 1));
                style.cornerScale = Math.max(0, Math.min(1.5, p.cornerScale === undefined ? 1 : p.cornerScale));
                style.fontScale = p.fontScale || 1;
            } catch (e) {
                // unreadable, or half written: the shipped defaults stay up
            }
        }

        onLoaded: ingest()
        onFileChanged: reload()
    }
}
