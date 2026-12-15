pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "Audio.js" as Audio

// the default source, through the same Pipewire service. its band steps aside
// when there is no source bound (no mic plugged in)
Singleton {
    id: microphone

    readonly property var source: Pipewire.defaultAudioSource
    readonly property var audio: microphone.source ? microphone.source.audio : null
    readonly property int percent: microphone.audio ? Math.round(microphone.audio.volume * 100) : 0
    readonly property bool muted: microphone.audio ? microphone.audio.muted : false
    readonly property bool present: microphone.audio !== null

    PwObjectTracker {
        objects: microphone.source ? [microphone.source] : []
    }

    function setPercent(pct) {
        Audio.setPercent(microphone.audio, pct);
    }

    function adjust(delta) {
        microphone.setPercent(microphone.percent + delta);
    }

    function toggleMute() {
        if (microphone.audio)
            microphone.audio.muted = !microphone.audio.muted;
    }
}
