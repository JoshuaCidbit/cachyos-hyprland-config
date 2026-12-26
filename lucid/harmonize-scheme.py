#!/usr/bin/env python3
"""Use the wallpaper's own colours for the accents.

Three shapes of picture, one behaviour each. A colourful one: the base keeps
the accent it already sings in and the picture's other colour families take
the two remaining slots (spare_voices, and a pixel scan fills what the
dominant stops missed). A grey one whose colour hides in a patch - a logo, a
livery, a neon sign the quantizer ranked behind acres of wall: the strongest
hidden hue is promoted to the accent, the runner-up takes tertiary and
everything else stays the grey the picture is. A one-family picture - all
fire, all rust, all night-blue: the family's most common colour takes the
accent and its closest siblings take the other families.
LUCID_HARMONIZE=0 keeps matugen's roles.
"""
import colorsys
import json
import os
import shutil
import subprocess
import sys
from collections.abc import Sequence
from copy import deepcopy
from typing import Any, TypedDict, cast

Colours = dict[str, dict[str, Any]]


class Family(TypedDict):
    """One contiguous hue family found by scanning the wallpaper."""

    area: float
    pixels: float
    chroma: float
    seed: str
    hue: float | None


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

# the pixel scan (families). chroma is judged in absolute spread (max-min):
# the relative kind reads a near-black noise pixel as vivid
FAMILY_CHROMA = 0.08
FAMILY_VALUE = 0.06
# a family covering less of the chromatic pixels than this is noise
FAMILY_MIN_AREA = 0.001
# buckets stay one family while their span is within this share of the wheel
FAMILY_SPAN = 30 / 360
# families the scanner hands out, at most
FAMILY_CAP = 10
# what makes a family "colourful" when weighing the picture as a whole
FAMILY_COLOUR_CHROMA = 0.15

# a base accent under this chroma sings in grey, and a hidden hue is worth
# promoting over it - unless the picture is colour all over
BASE_NEUTRAL_CHROMA = 0.15
# chromatic pixels past this share of the picture make it colourful whatever
# the quantized accent says
COLOURFUL_SHARE = 0.30
# a sibling hue this far from the base accent is a real second voice; closer
# than this and the eye reads it as the same colour
MONO_SIBLING_STEP = 20 / 360
# a sibling family smaller than this share of the chromatic pixels is a glint,
# not one of the picture's accents
MONO_SIBLING_AREA = 0.01
# synthetic tones for a one-family picture: (±30°, ±60°, split, triad)
MONO_VARIANTS = {
    "30": (30.0, -30.0),
    "60": (60.0, -60.0),
    "split": (150.0, -150.0),
    "triad": (120.0, -120.0),
}
# matugen seeds any one wallpaper is worth
SEED_CAP = 10


def parts(hexs: str) -> tuple[float, float, float]:
    """Parse '#rgb' or '#rrggbb' into a 0..1 RGB float triple."""
    h = hexs.strip().lstrip("#")
    if len(h) == 3:
        h = "".join(ch * 2 for ch in h)
    return (
        int(h[0:2], 16) / 255,
        int(h[2:4], 16) / 255,
        int(h[4:6], 16) / 255,
    )


def chroma(hexs: str) -> float:
    """Return HSV-style chroma ``(max - min) / max`` in 0..1."""
    r, g, b = parts(hexs)
    top = max(r, g, b)
    return 0.0 if top <= 0 else (top - min(r, g, b)) / top


def hue_of(hexs: str) -> float | None:
    """Return hue as a 0..1 fraction, or None for near-grey colours."""
    r, g, b = parts(hexs)
    if max(r, g, b) - min(r, g, b) <= HUE_FLOOR:
        return None
    h, _l, _s = colorsys.rgb_to_hls(r, g, b)
    return None if h < 0 else h % 1.0


def hue_gap(a: float, b: float) -> float:
    """Shortest circular distance between two 0..1 hue fractions."""
    d = abs(a - b) % 1.0
    return 1.0 - d if d > 0.5 else d


def colour_of(colours: Colours, role: str) -> str | None:
    """Return the default colour string for a role, if present."""
    c = (colours.get(role) or {}).get("default", {}).get("color")
    return c if isinstance(c, str) else None


def generator() -> tuple[str, float]:
    """Resolve the matugen scheme and contrast from the env or saved prefs."""
    scheme = os.environ.get("LUCID_MATUGEN_SCHEME", "")
    contrast = os.environ.get("LUCID_MATUGEN_CONTRAST", "")
    if scheme not in SCHEMES or contrast == "":
        try:
            with open(f"{HOME}/.config/quickshell/lucidprefs/prefs.json") as f:
                prefs: dict[str, Any] = json.load(f)
        except (OSError, ValueError):
            prefs = {}
        if scheme not in SCHEMES:
            raw = prefs.get("matugenScheme")
            scheme = raw if raw in SCHEMES else "scheme-tonal-spot"
        if contrast == "":
            contrast = prefs.get("matugenContrast", 0)
    try:
        contrast_value: float = min(1.0, max(-1.0, float(contrast)))
    except (TypeError, ValueError):
        contrast_value = 0
    return scheme, contrast_value


def scheme_run(image: str, mode: str, scheme: str, contrast: float,
               index: int) -> Colours | None:
    """Run matugen for one wallpaper seed index and return its colours."""
    cmd = ["matugen", "image", image, "-m", mode, "-t", scheme,
           "--contrast", str(contrast), "--source-color-index", str(index),
           "--dry-run", "--json", "hex", "-q"]
    try:
        report = subprocess.run(cmd, capture_output=True, text=True,
                                timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    if report.returncode != 0:
        return None
    try:
        colours: Colours = json.loads(report.stdout).get("colors") or {}
    except ValueError:
        return None
    return colours if colour_of(colours, "primary") else None


def colour_run(hexs: str, mode: str, scheme: str, contrast: float) -> Colours | None:
    """Run matugen for a source hex colour and return its colours."""
    cmd = ["matugen", "color", "hex", hexs, "-m", mode, "-t", scheme,
           "--contrast", str(contrast), "--dry-run", "--json", "hex", "-q"]
    try:
        report = subprocess.run(cmd, capture_output=True, text=True,
                                timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    if report.returncode != 0:
        return None
    try:
        colours: Colours = json.loads(report.stdout).get("colors") or {}
    except ValueError:
        return None
    return colours if colour_of(colours, "primary") else None


def spare_voices(colours: Colours, image: str, mode: str) -> list[Colours]:
    """Runs for the dominant stops the base does not sing from."""
    scheme, contrast = generator()
    own = colour_of(colours, "primary") \
        or colour_of(colours, "source_color") or ""
    own_hue = hue_of(own)
    own_source = colour_of(colours, "source_color") or ""
    found: list[tuple[float, float, Colours]] = []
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
    chosen: list[tuple[float, float, Colours]] = []
    for c, h, run in found:
        if any(hue_gap(h, other) < HUE_STEP for _c, other, _r in chosen):
            continue
        chosen.append((c, h, run))
        if len(chosen) == 2:
            break
    return [run for _c, _h, run in chosen]


def read_pixels(image: str) -> bytes | None:
    """The picture, small, as raw rgb triplets, or None when unreadable."""
    reader = shutil.which("magick") or shutil.which("convert")
    if not reader:
        return None
    try:
        report = subprocess.run(
            [reader, image, "-resize", "256x256!", "-depth", "8", "rgb:-"],
            capture_output=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        return None
    if report.returncode != 0 or not report.stdout:
        return None
    return report.stdout


def scan_families(image: str) -> list[Family]:
    """The picture's colour families: runs of neighbouring hues that carry
    real chroma.

    Each comes back with its share of the chromatic pixels, its share of the
    whole picture, its mean chroma and a seed - the run's most common hue
    with its vivid pixels leading - ready to hand to matugen. Runs are cut at
    their emptiest hue until each spans one family, so a jpeg-smeared band
    does not split into three voices while red still stays itself beside
    orange. Sorted by area, widest first.
    """
    raw = read_pixels(image)
    if not raw:
        return []
    n = 36
    seen = len(raw) // 3
    buckets: list[list[float]] = [[0.0, 0.0, 0.0, 0.0, 0.0] for _ in range(n)]
    for i in range(0, len(raw) - 2, 3):
        r, g, b = (raw[i] / 255, raw[i + 1] / 255, raw[i + 2] / 255)
        top, low = max(r, g, b), min(r, g, b)
        chroma = top - low
        if chroma < FAMILY_CHROMA or top < FAMILY_VALUE:
            continue
        h, _l, _s = colorsys.rgb_to_hls(r, g, b)
        if h < 0:
            continue
        e = buckets[int(h * n) % n]
        e[0] += 1.0
        e[1] += r * chroma
        e[2] += g * chroma
        e[3] += b * chroma
        e[4] += chroma
    total = sum(e[0] for e in buckets)
    if total <= 0 or seen <= 0:
        return []
    start = 0
    if not all(e[0] for e in buckets):
        while buckets[start % n][0]:
            start += 1
    runs: list[list[int]] = []
    i = 0
    while i < n:
        if not buckets[(start + i) % n][0]:
            i += 1
            continue
        run: list[int] = []
        while i < n and buckets[(start + i) % n][0]:
            run.append((start + i) % n)
            i += 1
        runs.append(run)
    families: list[Family] = []
    stack = runs
    while stack:
        run = stack.pop()
        if len(run) > 1 and hue_gap(run[0] / n, run[-1] / n) > FAMILY_SPAN:
            # cut at the emptiest interior hue: the valley between families
            k = min(range(1, len(run) - 1), key=lambda j: buckets[run[j]][0])
            stack.append(run[k + 1:])
            stack.append(run[:k + 1])
            continue
        count = sum(buckets[k][0] for k in run)
        if count / total < FAMILY_MIN_AREA:
            continue
        weight = sum(buckets[k][4] for k in run)
        modal = max(run, key=lambda k: buckets[k][0])
        top = buckets[modal]
        seed = "#{:02x}{:02x}{:02x}".format(round(top[1] / top[4] * 255),
                                            round(top[2] / top[4] * 255),
                                            round(top[3] / top[4] * 255))
        families.append({
            "area": count / total,
            "pixels": count / seen,
            "chroma": weight / count,
            "seed": seed,
            "hue": hue_of(seed),
        })
    families.sort(key=lambda f: f["area"], reverse=True)
    return families[:FAMILY_CAP]


def ranked_families(families: Sequence[Family],
                    own_hue: float | None) -> list[Family]:
    """Families ranked as promotion candidates: how coloured it is, how far
    its hue sits from the one the base sings in and - because a colour the
    picture spends few pixels on is the tell of the detail that matters - a
    bonus for scarcity."""
    def score(f: Family) -> float:
        """Score one family for promotion as an accent."""
        novelty = 1.0 if own_hue is None else hue_gap(cast(float, f["hue"]), own_hue) / 0.5
        scarce = min(1.0, 0.02 / max(f["area"], 1e-6))
        return f["chroma"] * novelty * (0.35 + 0.65 * scarce)
    return sorted(families, key=score, reverse=True)[:SEED_CAP]


def voice_runs(candidates: Sequence[Family], mode: str, scheme: str,
               contrast: float, taken: list[float], step: float,
               need: int) -> list[Colours]:
    """Matugen runs for the strongest candidates whose hue parts from every
    taken one, and from each other, by at least step."""
    runs: list[Colours] = []
    for fam in candidates:
        if len(runs) == need:
            break
        h = fam["hue"]
        if h is None or any(hue_gap(h, t) < step for t in taken):
            continue
        run = colour_run(fam["seed"], mode, scheme, contrast)
        if run is None:
            continue
        hp = hue_of(colour_of(run, "primary") or "")
        if hp is None or any(hue_gap(hp, t) < step for t in taken):
            continue
        taken = taken + [hp]
        runs.append(run)
    return runs


def rotate_hex(hexs: str, degrees: float) -> str:
    """The same colour with its hue turned by degrees."""
    r, g, b = parts(hexs)
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    r, g, b = colorsys.hls_to_rgb((h + degrees / 360) % 1.0,
                                  min(1, max(0, l)), min(1, max(0, s)))
    return "#{:02x}{:02x}{:02x}".format(*(round(x * 255) for x in (r, g, b)))


def apply_run(colours: Colours, run: Colours, roles: Sequence[str]) -> None:
    """Copy a matugen run's source roles into the destination role family."""
    for dst, src in zip(roles, SOURCE_ROLES):
        if src in run:
            colours[dst] = deepcopy(run[src])


def mono_voices(colours: Colours, families: list[Family], mode: str,
                scheme: str, contrast: float) -> None:
    """Accents for a picture that is one family of colour.

    The base keeps the family's most common colour as its accent. Real
    siblings in the picture - a gold highlight behind fire-orange, a pink
    neon in a blue city - take the two accent slots at the base seed's own
    strength. Any slot left over gets a synthetic neighbour of the base hue
    from the chosen variant, so a yellow or orange wallpaper still has two
    accents that stand out from its primary.
    """
    primary = colour_of(colours, "primary") or ""
    source = colour_of(colours, "source_color") or ""
    own = source if hue_of(source) is not None else (
        primary if hue_of(primary) is not None else "")
    if not own:
        return
    own_hue = hue_of(own)
    lead = max(families, key=lambda f: f["area"] * (0.5 + f["chroma"]))
    if lead["hue"] is None or own_hue is None:
        return

    # the base accent must sing the lead family's hue; if matugen picked a
    # grey or a stray stop, rebuild primary from the family's common colour
    if hue_gap(own_hue, lead["hue"]) > 60 / 360:
        lead_run = colour_run(lead["seed"], mode, scheme, contrast)
        if lead_run is not None:
            apply_run(colours, lead_run, SOURCE_ROLES)
            own = colour_of(lead_run, "source_color") or own
            own_hue = hue_of(own) or own_hue

    runs: list[Colours] = []
    taken = [own_hue]
    others = sorted(
        (f for f in families
         if f is not lead and f["hue"] is not None
         and f["area"] >= MONO_SIBLING_AREA
         and hue_gap(cast(float, f["hue"]), own_hue) >= MONO_SIBLING_STEP),
        key=lambda f: f["chroma"] * f["area"], reverse=True)
    for fam in others:
        if len(runs) == 2:
            break
        delta = (cast(float, fam["hue"]) - own_hue) % 1.0
        if delta > 0.5:
            delta -= 1.0
        run = colour_run(rotate_hex(own, delta * 360), mode, scheme, contrast)
        if run is None:
            continue
        hp = hue_of(colour_of(run, "primary") or "")
        if hp is None or any(hue_gap(hp, t) < MONO_SIBLING_STEP
                             for t in taken):
            continue
        runs.append(run)
        taken.append(hp)

    variant = os.environ.get("LUCID_MONO_VARIANT", "30")
    offsets = MONO_VARIANTS.get(variant, MONO_VARIANTS["30"])
    fallback = (30.0, -30.0, 60.0, -60.0, 120.0, -120.0,
                150.0, -150.0, 180.0)
    for degrees in offsets + fallback:
        if len(runs) == 2:
            break
        run = colour_run(rotate_hex(own, degrees), mode, scheme, contrast)
        if run is None:
            continue
        hp = hue_of(colour_of(run, "primary") or "")
        if hp is None or any(hue_gap(hp, t) < 15 / 360 for t in taken):
            continue
        runs.append(run)
        taken.append(hp)

    if runs:
        apply_run(colours, runs[0], TERTIARY_ROLES)
        if len(runs) > 1:
            apply_run(colours, runs[1], SECONDARY_ROLES)


def harmonize(data: dict[str, Any], colours: Colours) -> None:
    """Rewrite matugen's accent role families in place using the wallpaper."""
    mode = data.get("mode")
    if mode not in ("dark", "light"):
        mode = "dark" if data.get("is_dark_mode", True) else "light"
    image = data.get("image")
    if not (isinstance(image, str) and image and os.path.isfile(image)
            and shutil.which("matugen")):
        # no picture to look at: keep the tertiary tones, take primary's hue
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
                r, g, b = colorsys.hls_to_rgb(hue, min(1, max(0, l)),
                                              min(1, max(0, s)))
                entry["color"] = "#{:02x}{:02x}{:02x}".format(
                    *(round(x * 255) for x in (r, g, b)))
        return

    scheme, contrast = generator()
    families = scan_families(image)
    primary = colour_of(colours, "primary") or ""
    source = colour_of(colours, "source_color") or ""
    own_hue = hue_of(primary) or hue_of(source)
    colourful = chroma(primary) >= BASE_NEUTRAL_CHROMA \
        or sum(f["pixels"] for f in families
               if f["chroma"] >= FAMILY_COLOUR_CHROMA) >= COLOURFUL_SHARE

    if not colourful:
        # a grey base defers to whatever colour the picture hides in it: the
        # strongest hue becomes the accent - the one thing that stands out -
        # the runner-up takes tertiary, everything else stays grey
        runs = voice_runs(ranked_families(families, own_hue), mode, scheme,
                          contrast, [], HUE_STEP, 2)
        if runs:
            apply_run(colours, runs[0], SOURCE_ROLES)
            if len(runs) > 1:
                apply_run(colours, runs[1], TERTIARY_ROLES)
            return
        if not families:
            # a picture without any colour of its own: keep it that way
            return

    # a colourful picture: the base keeps its accent and the other dominant
    # stops take the two remaining slots, the scan filling in whatever the
    # stops buried
    runs = spare_voices(colours, image, mode)
    if not runs and families:
        # one family owns the picture - all fire, all rust, all night-blue
        mono_voices(colours, families, mode, scheme, contrast)
        return
    taken_raw = [own_hue] + [hue_of(colour_of(r, "primary") or "") for r in runs]
    taken = [t for t in taken_raw if t is not None]
    if len(runs) < 2 and families:
        runs += voice_runs(ranked_families(families, own_hue), mode, scheme,
                           contrast, taken, HUE_STEP, 2 - len(runs))
    if runs:
        for run, roles in zip(runs, (TERTIARY_ROLES, SECONDARY_ROLES)):
            apply_run(colours, run, roles)
        return

    # nothing trustworthy came out of the scan: keep the base as matugen made
    # it rather than inventing a hue of our own


def main() -> int:
    """CLI entry point: harmonize ``<in.json>`` into ``<out.json>``."""
    if len(sys.argv) != 3:
        print("usage: harmonize-scheme.py <in.json> <out.json>",
              file=sys.stderr)
        return 2
    with open(sys.argv[1]) as f:
        data: dict[str, Any] = json.load(f)
    if os.environ.get("LUCID_HARMONIZE", "1") != "0":
        harmonize(data, data.get("colors") or {})
    with open(sys.argv[2], "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
