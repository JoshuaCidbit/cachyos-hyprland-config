import QtQuick
import qs

// one horizontal band: a full-pill rail, the level rising from the left, and
// a round handle of the same height carrying its glyph. as in lucid's
// FilledSlider the fill starts at the handle, so handle and rail read as one
// continuous shape instead of a square badge sitting on a bar
Item {
    id: band

    required property real value
    required property string glyph
    property bool dim: false

    // a notch of the wheel: ten percent, the step lucid's osd uses
    property int step: 10

    signal moved(real value)
    signal bumped(int delta)
    signal tapped()
    signal released()

    readonly property real railWidth: Style.dp(180)
    readonly property real bandHeight: Style.dp(30)
    readonly property real gap: Style.dp(8)
    readonly property real readoutWidth: Style.dp(44)
    readonly property real cap: Style.pill(band.bandHeight)
    readonly property string readout: dim ? "--" : Math.round(band.value * 100) + "%"

    width: band.railWidth + band.gap + band.readoutWidth
    height: band.bandHeight

    Rectangle {
        id: rail

        width: band.railWidth
        height: band.bandHeight
        radius: band.cap
        color: Scheme.railColor
    }

    // the fill runs from the handle back to the left end of the rail, its
    // right side rounded by the same cap, so there is no seam where they meet
    Rectangle {
        id: fill

        x: 0
        width: knob.x + knob.width
        height: band.bandHeight
        radius: band.cap
        color: Scheme.accent
        opacity: band.dim ? 0 : 0.9
    }

    Rectangle {
        id: knob

        x: band.value * (band.railWidth - band.bandHeight)
        width: band.bandHeight
        height: band.bandHeight
        radius: band.cap
        color: band.dim ? Scheme.railColor : Scheme.knobColor

        Text {
            anchors.centerIn: parent
            text: band.glyph
            color: band.dim ? Scheme.ink : Scheme.knobInk
            font.family: Style.iconFont
            font.pixelSize: Style.fs(18)

            Behavior on color {
                ColorAnimation {
                    duration: 160
                }
            }
        }
    }

    Text {
        anchors.left: rail.right
        anchors.leftMargin: band.gap
        anchors.verticalCenter: rail.verticalCenter
        width: band.readoutWidth
        horizontalAlignment: Text.AlignLeft
        text: band.readout
        color: Scheme.ink
        opacity: band.dim ? 0.5 : 0.9
        font.family: Style.fontFamily
        font.pixelSize: Style.fs(12)
        font.bold: true
    }

    MouseArea {
        id: area

        x: rail.x
        y: rail.y
        width: band.railWidth
        height: band.bandHeight
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        property bool dragging: false

        function levelAt(x) {
            return Math.max(0, Math.min(1, x / band.railWidth));
        }

        onPressed: (mouse) => {
            area.dragging = false;
            band.moved(area.levelAt(mouse.x));
        }
        onPositionChanged: (mouse) => {
            if (!area.pressed)
                return;

            area.dragging = true;
            band.moved(area.levelAt(mouse.x));
        }
        onReleased: {
            if (!area.dragging)
                band.tapped();

            band.released();
        }
        onWheel: (wheel) => {
            if (wheel.angleDelta.y === 0 && wheel.pixelDelta.y === 0)
                return;

            const up = wheel.angleDelta.y > 0 || (wheel.angleDelta.y === 0 && wheel.pixelDelta.y > 0);
            band.bumped(up ? band.step : -band.step);
            wheel.accepted = true;
        }
    }
}
