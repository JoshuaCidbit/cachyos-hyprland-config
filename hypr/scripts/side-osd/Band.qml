import QtQuick
import qs

// one vertical band: a full-pill rail, the level rising from the bottom, and
// a round handle of the same width carrying its glyph. as in lucid's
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

    readonly property real railHeight: Style.dp(150)
    readonly property real bandWidth: Style.dp(30)
    readonly property real cap: Style.pill(band.bandWidth)
    readonly property string readout: dim ? "--" : Math.round(band.value * 100) + "%"

    width: band.bandWidth
    height: band.railHeight + Style.dp(30)

    Rectangle {
        id: rail

        width: band.bandWidth
        height: band.railHeight
        radius: band.cap
        color: Scheme.railColor
    }

    // the fill runs from the handle down to the bottom of the rail, its top
    // rounded by the same cap, so there is no seam where they meet
    Rectangle {
        id: fill

        anchors.left: rail.left
        anchors.right: rail.right
        y: knob.y
        height: rail.height - y
        radius: band.cap
        color: Scheme.accent
        opacity: band.dim ? 0 : 0.9
    }

    Rectangle {
        id: knob

        y: (1 - band.value) * (band.railHeight - band.bandWidth)
        width: band.bandWidth
        height: band.bandWidth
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
        anchors.top: rail.bottom
        anchors.topMargin: Style.dp(8)
        width: band.bandWidth
        horizontalAlignment: Text.AlignHCenter
        text: band.readout
        color: Scheme.ink
        opacity: band.dim ? 0.5 : 0.9
        font.family: Style.fontFamily
        font.pixelSize: Style.fs(12)
        font.bold: true
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        property bool dragging: false

        function levelAt(y) {
            return Math.max(0, Math.min(1, 1 - y / band.railHeight));
        }

        onPressed: (mouse) => {
            area.dragging = false;
            band.moved(area.levelAt(mouse.y));
        }
        onPositionChanged: (mouse) => {
            if (!area.pressed)
                return;

            area.dragging = true;
            band.moved(area.levelAt(mouse.y));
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
