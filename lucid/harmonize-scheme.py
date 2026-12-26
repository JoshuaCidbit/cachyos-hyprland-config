#!/usr/bin/env python3
"""Use the wallpaper's other dominant colours for secondary and tertiary.

harmonize-scheme.py <in.json> <out.json>
LUCID_HARMONIZE=0 keeps matugen's roles.
"""
import colorsys
import json
import os
import shutil
import subprocess
import sys
from copy import deepcopy

HOME = os.path.expanduser("~")

SOURCE_ROLES = (
    "primary", "on_primary",
    "primary_container", "on_primary_container",
    "primary_fixed", "primary_fixed_dim",
    "on_primary_fixed", "on_primary_fixed_variant",
)
SECONDARY_ROLES = (
    "secondary", "on_secondary",
    "secondary_container", "on_secondary_container",
    "secondary_fixed", "secondary_fixed_dim",
    "on_secondary_fixed", "on_secondary_fixed_variant",
)
TERTIARY_ROLES = (
    "tertiary", "on_tertiary",
    "tertiary_container", "on_tertiary_container",
    "tertiary_fixed", "tertiary_fixed_dim",
    "on_tertiary_fixed", "on_tertiary_fixed_variant",
)

SCHEMES = {
    "scheme-content", "scheme-expressive", "scheme-fidelity",
    "scheme-fruit-salad", "scheme-monochrome", "scheme-neutral",
    "scheme-rainbow", "scheme-tonal-spot", "scheme-vibrant", "scheme-smart",
}

HUE_STEP = 30 / 360
CHROMA_FLOOR = 0.05
HUE_FLOOR = 0.02


def parts(hexs):
    h = hexs.strip().lstrip("#")
    if len(h) == 3:
        h = "".join(ch * 2 for ch in h)
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def chroma(hexs):
    r, g, b = parts(hexs)
    top = max(r, g, b)
    return 0.0 if top <= 0 else (top - min(r, g, b)) / top


def hue_of(hexs):
    r, g, b = parts(hexs)
    if max(r, g, b) - min(r, g, b) <= HUE_FLOOR:
        return None
    h, _l, _s = colorsys.rgb_to_hls(r, g, b)
    return None if h < 0 else h % 1.0


def hue_gap(a, b):
    d = abs(a - b) % 1.0
    return 1.0 - d if d > 0.5 else d


def colour_of(colours, role):
    c = (colours.get(role) or {}).get("default", {}).get("color")
    return c if isinstance(c, str) else None


def generator():
    scheme = os.environ.get("LUCID_MATUGEN_SCHEME", "")
    contrast = os.environ.get("LUCID_MATUGEN_CONTRAST", "")
    if scheme not in SCHEMES or contrast == "":
        try:
            with open(f"{HOME}/.config/quickshell/lucidprefs/prefs.json") as f:
                prefs = json.load(f)
        except (OSError, ValueError):
            prefs = {}
        if scheme not in SCHEMES:
            raw = prefs.get("matugenScheme")
            scheme = raw if raw in SCHEMES else "scheme-tonal-spot"
        if contrast == "":
            contrast = prefs.get("matugenContrast", 0)
    try:
        contrast = min(1.0, max(-1.0, float(contrast)))
    except (TypeError, ValueError):
        contrast = 0
    return scheme, contrast


def scheme_run(image, mode, scheme, contrast, index):
    cmd = ["matugen", "image", image, "-m", mode, "-t", scheme,
           "--contrast", str(contrast), "--source-color-index", str(index),
           "--dry-run", "--json", "hex", "-q"]
    try:
        report = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    if report.returncode != 0:
        return None
    try:
        colours = json.loads(report.stdout).get("colors") or {}
    except ValueError:
        return None
    return colours if colour_of(colours, "primary") else None


def spare_voices(colours, image, mode):
    scheme, contrast = generator()
    own = colour_of(colours, "primary") or colour_of(colours, "source_color") or ""
    own_hue = hue_of(own)
    own_source = colour_of(colours, "source_color") or ""
    found = []
    for index in range(4):
        run = scheme_run(image, mode, scheme, contrast, index)
        if run is None:
            break
        if (colour_of(run, "source_color") or "") == own_source:
            continue
        accent = colour_of(run, "primary") or ""
        c = chroma(accent)
        h = hue_of(accent)
        if c < CHROMA_FLOOR or h is None:
            continue
        if own_hue is not None and hue_gap(h, own_hue) < HUE_STEP:
            continue
        found.append((c, h, run))
    found.sort(key=lambda item: item[0], reverse=True)
    chosen = []
    for c, h, run in found:
        if any(hue_gap(h, other) < HUE_STEP for _c, other, _r in chosen):
            continue
        chosen.append((c, h, run))
        if len(chosen) == 2:
            break
    return [run for _c, _h, run in chosen]


def harmonize(data, colours):
    mode = data.get("mode")
    if mode not in ("dark", "light"):
        mode = "dark" if data.get("is_dark_mode", True) else "light"
    image = data.get("image")
    runs = []
    if isinstance(image, str) and image and os.path.isfile(image) and shutil.which("matugen"):
        runs = spare_voices(colours, image, mode)
    for run, roles in zip(runs, (TERTIARY_ROLES, SECONDARY_ROLES)):
        for dst, src in zip(roles, SOURCE_ROLES):
            if src in run:
                colours[dst] = deepcopy(run[src])
    if runs:
        return
    # single-voice image: keep tertiary tones, take primary's hue
    hue = hue_of(colour_of(colours, "primary") or "") \
        or hue_of(colour_of(colours, "source_color") or "")
    if hue is None:
        return
    for role in TERTIARY_ROLES:
        for entry in (colours.get(role) or {}).values():
            if not isinstance(entry, dict):
                continue
            c = entry.get("color")
            if not isinstance(c, str) or hue_of(c) is None:
                continue
            _h, l, s = colorsys.rgb_to_hls(*parts(c))
            r, g, b = colorsys.hls_to_rgb(hue, min(1, max(0, l)), min(1, max(0, s)))
            entry["color"] = "#{:02x}{:02x}{:02x}".format(
                *(round(x * 255) for x in (r, g, b)))


def main():
    if len(sys.argv) != 3:
        print("usage: harmonize-scheme.py <in.json> <out.json>", file=sys.stderr)
        return 2
    with open(sys.argv[1]) as f:
        data = json.load(f)
    if os.environ.get("LUCID_HARMONIZE", "1") != "0":
        harmonize(data, data.get("colors") or {})
    with open(sys.argv[2], "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
