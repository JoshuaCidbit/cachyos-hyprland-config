import QtQuick
import Quickshell
import Quickshell.Io

// brightness for one screen: ddcutil for a desktop monitor, or a real
// backlight through brightnessctl when the connector answers no ddc (a laptop
// panel). each strip owns one of these, so its bands read and write the
// display they sit on. with neither backend on that screen, the band steps
// aside and the card shows the sound alone. the probe runs once at startup:
// the bus is picked from the connector ddcutil reports for this screen's
// output name, so nothing about a particular monitor is hardcoded
Item {
    id: brightness

    property string screenName: ""
    property string backend: ""
    property string device: ""
    property string bus: ""
    property int percent: 0
    property int maximum: 100
    property int pendingLevel: -1
    property bool reRead: false

    readonly property bool available: brightness.backend !== ""

    Process {
        id: backlightProbe

        command: ["sh", "-c", "ls -1 /sys/class/backlight 2>/dev/null | head -n 1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.trim();
                if (found) {
                    brightness.backend = "backlight";
                    brightness.device = found;
                    brightness.read();
                }
            }
        }
    }

    // ddcutil's brief discovery lists one block per display with its i2c bus
    // and drm connector, e.g. "card1-<output>". the connector ends with the
    // wayland output name, which is what the strip is given
    function busFor(text, screen) {
        if (!screen)
            return "";

        const blocks = text.split(/^Display\s+\d+\s*$/m);
        for (let i = 0; i < blocks.length; i++) {
            const b = blocks[i];
            const found = /I2C bus:\s*\/dev\/i2c-(\d+)/.exec(b);
            const connector = /DRM[_ ]connector:\s*(\S+)/.exec(b);
            if (found && connector && connector[1].endsWith("-" + screen))
                return found[1];
        }
        return "";
    }

    Process {
        id: ddcProbe

        command: ["ddcutil", "detect", "--brief"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const found = brightness.busFor(text, brightness.screenName);
                if (found !== "") {
                    brightness.backend = "ddc";
                    brightness.bus = found;
                    brightness.read();
                } else {
                    backlightProbe.running = true;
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
            brightnessRead.command = ["ddcutil", "getvcp", "10", "--bus", brightness.bus, "--terse"];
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
            brightnessSet.command = ["ddcutil", "setvcp", "10", String(raw), "--bus", brightness.bus, "--terse"];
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
