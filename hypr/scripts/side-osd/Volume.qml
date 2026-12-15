pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "Audio.js" as Audio

// the default sink, read through the Pipewire service the way lucid's Audio
// singleton does
Singleton {
    id: volume

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: volume.sink ? volume.sink.audio : null
    readonly property int percent: volume.audio ? Math.round(volume.audio.volume * 100) : 0
    readonly property bool muted: volume.audio ? volume.audio.muted : false

    // an unbound node reports a volume of zero forever. the tracker holds the
    // default sink open, the same trick lucid's Audio singleton uses
    PwObjectTracker {
        objects: volume.sink ? [volume.sink] : []
    }

    function setPercent(pct) {
        Audio.setPercent(volume.audio, pct);
    }

    function adjust(delta) {
        volume.setPercent(volume.percent + delta);
    }

    function toggleMute() {
        if (volume.audio)
            volume.audio.muted = !volume.audio.muted;
    }
}
