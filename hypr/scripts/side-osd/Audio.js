.pragma library

// the same shape lucid's own sliders use: the flag off, the level on every
// channel, so a card left muted long ago still follows the wheel
function setPercent(audio, pct) {
    if (!audio)
        return;

    const level = Math.max(0, Math.min(100, pct)) / 100;
    audio.muted = false;
    audio.volume = level;

    const channels = audio.volumes;
    const out = [];
    for (let i = 0; i < channels.length; i++)
        out.push(level);

    if (out.length > 0)
        audio.volumes = out;
}
