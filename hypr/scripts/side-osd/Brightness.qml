pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// brightness follows whatever the machine offers: a real backlight through
// brightnessctl, or ddcutil for a desktop monitor. with neither, the band
// steps aside and the card shows the sound alone. the probe runs once at
// startup: a laptop keeps a backlight, a monitor over hdmi usually answers
// only ddc
Singleton {
    id: brightness

    property string backend: ""
    property string device: ""
    property int percent: 0
    property int maximum: 100
    property int pendingLevel: -1
    property bool reRead: false

    readonly property bool available: brightness.backend !== ""

    Process {
        id: backlightProbe

        command: ["sh", "-c", "ls -1 /sys/class/backlight 2>/dev/null | head -n 1"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.trim();
                if (found) {
                    brightness.backend = "backlight";
                    brightness.device = found;
                    brightness.read();
                } else {
                    ddcProbe.running = true;
                }
            }
        }
    }

    Process {
        id: ddcProbe

        command: ["ddcutil", "getvcp", "10", "--terse"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (/\d+\s+\d+\s*$/.test(text.trim())) {
                    brightness.backend = "ddc";
                    brightness.read();
                }
            }
        }
    }

    // both tell the same story at the end: "VCP 10 C 45 100" from ddcutil,
    // "432 937" from the sysfs pair
    function parseLevels(text) {
        const found = /(\d+)\s+(\d+)\s*$/.exec(text.trim());
        if (!found)
            return null;

        const current = parseInt(found[1]);
        const max = parseInt(found[2]);
        if (!(max > 0))
            return null;

        return {
            "current": current,
            "max": max
        };
    }

    function read() {
        if (!brightness.available)
            return;

        if (brightnessRead.running) {
            brightness.reRead = true;
            return;
        }

        if (brightness.backend === "backlight") {
            const base = "/sys/class/backlight/" + brightness.device;
            brightnessRead.command = ["sh", "-c", "printf '%s %s' \"$(cat " + base + "/brightness)\" \"$(cat " + base + "/max_brightness)\""];
        } else {
            brightnessRead.command = ["ddcutil", "getvcp", "10", "--terse"];
        }
        brightnessRead.running = true;
    }

    Process {
        id: brightnessRead

        stdout: StdioCollector {
            onStreamFinished: {
                const found = brightness.parseLevels(text);
                if (found) {
                    brightness.maximum = found.max;
                    brightness.percent = Math.round(found.current * 100 / found.max);
                }
            }
        }

        onExited: {
            if (brightness.reRead) {
                brightness.reRead = false;
                brightness.read();
            }
        }
    }

    function setPercent(pct) {
        const clamped = Math.max(0, Math.min(100, pct));
        brightness.percent = clamped;

        if (!brightness.available)
            return;

        const raw = Math.round(clamped * brightness.maximum / 100);
        if (brightness.backend === "backlight") {
            brightnessSet.command = ["brightnessctl", "-d", brightness.device, "s", String(raw)];
        } else {
            brightnessSet.command = ["ddcutil", "setvcp", "10", String(raw), "--terse"];
        }
        brightness.pendingLevel = clamped;
        brightnessSet.running = true;
    }

    Process {
        id: brightnessSet

        onExited: {
            if (brightness.pendingLevel >= 0) {
                brightness.pendingLevel = -1;
                brightness.read();
            }
        }
    }
}
