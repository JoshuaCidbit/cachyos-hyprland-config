#!/usr/bin/env python3
"""Shared colour maths for Lucid's theme generators.

Both generators reduce to the same problem: a background, a foreground and a
handful of accents -> the 36 roles Theme.qml reads. gen-pywal-palette.py gets
those from a wallpaper, add-theme.py from an imported scheme repo.

M3 "tone" is CIE L*, so re-toning in linear light lands a role at the
lightness the spec asks for while holding the hue it came in with.
"""
import colorsys
import json
import os
import re
from collections.abc import Callable, Sequence
from typing import TypedDict

RGB = tuple[float, float, float]
Palette = dict[str, str]


class PaletteHints(TypedDict, total=False):
    """Optional role hints supplied by a caller.

    A base16 or imported scheme names which accent is red, so the builder does
    not have to rank colours to guess it. Surface rungs may also be supplied
    explicitly.
    """

    primary: str
    secondary: str
    tertiary: str
    error: str
    surfaces: dict[str, str]


class ThemeMeta(TypedDict):
    """Metadata written alongside a saved theme's palette files."""

    id: str
    name: str
    desc: str
    swatchBg: str
    swatchAccent: str
    source: str
    detected: str
    user: bool


class LucidPaletteFile(TypedDict):
    """Contents of a palette exported by Settings -> Palettes -> Export."""

    name: str
    mode: str
    palette: Palette


# ---- tone engine ----
def _lin(c: float) -> float:
    """Convert one sRGB-encoded channel in 0..1 to linear light."""
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _gam(c: float) -> float:
    """Convert one linear-light channel to gamma-encoded sRGB in 0..1."""
    c = max(0.0, min(1.0, c))
    v = c * 12.92 if c <= 0.0031308 else 1.055 * (c ** (1 / 2.4)) - 0.055
    return max(0.0, min(1.0, v))


def P(h: str) -> RGB:
    """'#rrggbb' (or 'rrggbb', or '#rgb') -> 0-1 float triple."""
    h = h.strip().lstrip('#')
    if len(h) == 3:
        h = ''.join(ch * 2 for ch in h)
    h = h[:6]
    return (
        int(h[0:2], 16) / 255,
        int(h[2:4], 16) / 255,
        int(h[4:6], 16) / 255,
    )


def hx(c: str | RGB) -> str:
    """Convert a hex string or a 0..1 float triple to '#rrggbb'."""
    if isinstance(c, str):
        c = P(c)
    return '#' + ''.join(f'{round(x * 255):02x}' for x in c)


def _y(c: RGB) -> float:
    """Relative luminance of a 0..1 gamma-encoded RGB triple."""
    return 0.2126 * _lin(c[0]) + 0.7152 * _lin(c[1]) + 0.0722 * _lin(c[2])


def tone(c: str | RGB) -> float:
    """Return CIE L* (M3 tone, 0..100) for a colour."""
    if isinstance(c, str):
        c = P(c)
    y = _y(c)
    return y * 903.2963 if y <= 0.008856 else 116 * (y ** (1 / 3)) - 16


def _y_at(t: float) -> float:
    """Relative luminance corresponding to CIE L* tone ``t``."""
    return t / 903.2963 if t <= 8 else ((t + 16) / 116) ** 3


def at_tone(c: str | RGB, t: float) -> RGB:
    """Re-tone a colour to an exact M3 tone, holding its hue. Scaling in
    linear light is what preserves the hue; the same scale on gamma-encoded
    channels would drag it.

    Args:
        c: Colour as a hex string or 0..1 RGB triple.
        t: Target CIE L* tone, clamped to 0..100.

    Returns:
        The re-toned colour as a 0..1 gamma-encoded RGB triple.
    """
    if isinstance(c, str):
        c = P(c)
    target = _y_at(max(0, min(100, t)))
    y = _y(c)
    if y <= 0:
        g = _gam(target)
        return (g, g, g)
    l = [_lin(x) * (target / y) for x in c]
    peak = max(l)
    if peak > 1:
        # scaling alone would clip a channel and skew the hue, so desaturate
        # toward white instead - what a tonal palette does near tone 100
        l = [x / peak for x in l]
        yb = 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]
        w = 0 if yb >= 1 else max(0, min(1, (target - yb) / (1 - yb)))
        l = [x + (1 - x) * w for x in l]
    return (_gam(l[0]), _gam(l[1]), _gam(l[2]))


def hue_sat(c: str | RGB) -> tuple[float, float]:
    """Return ``(hue degrees, HLS saturation)`` for a colour."""
    h, _, s = colorsys.rgb_to_hls(*(P(c) if isinstance(c, str) else c))
    return h * 360, s


def hue_gap(a: str | RGB, b: str | RGB) -> float:
    """Shortest angular distance in degrees between two colours' hues."""
    d = abs(hue_sat(a)[0] - hue_sat(b)[0]) % 360
    return min(d, 360 - d)


def build_palette(bg: str, fg: str, accents: Sequence[str],
                  hints: PaletteHints | None = None,
                  reserve_red_for_error: bool = False,
                  mode: str = 'dark') -> Palette:
    """bg/fg/accents (hex strings) -> the 36-role dict Theme.qml reads.

    `hints` names roles the caller already knows - a base16 scheme says which
    slot is red, so `error` should not be guessed. Anything unhinted falls
    back to ranking the accents by chroma, which is all a harvested repo or a
    wallpaper can offer.

    `reserve_red_for_error` keeps red out of `primary`, and places an invented
    error as far from primary as the red band allows. Reds saturate hardest, so
    chroma ranking reaches for them first, and a red accent leaves nothing to
    tell an error state apart. Off by default: a wallpaper's own strongest
    colour should still win, red or not.

    `mode` flips every direction the scheme has: the container ladder walks down
    from the background instead of up, accents land dark instead of light, and
    each on-role swaps to the far end of its tone range. bg/fg are expected to
    already suit the mode - a light scheme wants a light bg and a dark fg.
    """
    hints = hints or {}
    light = mode == 'light'
    # +1 dark, -1 light: the sign of "more elevated means lighter"
    sgn = -1 if light else 1
    bt = tone(bg)

    cand = [c for c in accents if hue_sat(c)[1] > 0.05] or list(accents)
    if not cand:
        cand = [fg]
    ranked = sorted(cand, key=lambda c: -hue_sat(c)[1])

    _sats = sorted(hue_sat(c)[1] for c in ranked)
    BASE_SAT = max(0.30, min(0.70, _sats[len(_sats) // 2] if _sats else 0.4))

    def synth(deg: float, t: float) -> str:
        """Create a synthetic hue at tone ``t`` using the base saturation."""
        return hx(at_tone(colorsys.hls_to_rgb(deg / 360, 0.55, BASE_SAT), t))

    used: list[str] = []

    def take(pred: Callable[[str], bool], fallback: str) -> str:
        """Best remaining candidate matching pred that is not already doing
        another job. A desaturated source gives near-identical slots, and
        without this the same colour landed on both primary and error - an
        error state rendering in the accent colour."""
        for c in ranked:
            if pred(c) and all(hue_gap(c, u) > 25 for u in used):
                return c
        return fallback

    def reddish(c: str) -> bool:
        """Return whether ``c`` sits in the red band with visible saturation."""
        h, sat = hue_sat(c)
        return (h >= 340 or h <= 20) and sat > 0.15

    primary = hints.get('primary')
    if not primary:
        pool = [c for c in ranked if not reddish(c)] if reserve_red_for_error else []
        primary = (pool or ranked)[0]
    # M3 puts primary at tone 80 in a dark scheme and tone 40 in a light one.
    # A scheme's own can land far the wrong side; move it only when it would not
    # read against the background, so most palettes keep the colour their author
    # actually chose.
    if sgn * (tone(primary) - bt) < 45:
        primary = hx(at_tone(primary, min(80, bt + 55) if not light
                             else max(40, bt - 55)))
    used.append(primary)

    PT = tone(primary)
    # secondary has to honour the reservation too - it once took gruvbox's dark
    # red, which left nothing red for `error` and forced an invented one
    secondary = hints.get('secondary') or take(
        lambda c: hue_sat(c)[1] > 0.05 and not (reserve_red_for_error and reddish(c)),
        synth(hue_sat(primary)[0] + 40, PT))
    used.append(secondary)
    # green-ish, so Theme.isGreenish() keeps `success` actually green
    tertiary = hints.get('tertiary') or take(
        lambda c: 55 <= hue_sat(c)[0] <= 175 and hue_sat(c)[1] > 0.15, synth(145, PT))
    used.append(tertiary)
    # red-ish (the range wraps through 0). Never allowed to collapse onto
    # another role - a wrong-coloured error is worse than an invented one.
    # Nothing red left free means the red has to be invented, and `synth` is not
    # subject to the gap check above - a fixed hue once landed 9 degrees off a
    # red primary, making errors indistinguishable from the accent. Callers that
    # reserve red pick the corner of the band furthest from primary instead.
    if reserve_red_for_error:
        ph = hue_sat(primary)[0]
        far = max((350, 10, 20),
                  key=lambda d: min(abs(d - ph) % 360, 360 - abs(d - ph) % 360))
    else:
        far = 10
    error = hints.get('error') or take(lambda c: reddish(c), synth(far, PT))

    def role(c: str, t: float) -> str:
        """Return colour ``c`` re-toned to ``t`` as a hex string."""
        return hx(at_tone(c, t))

    # A scheme that ships its own surface ladder keeps it; anything missing is
    # spaced around bg at M3's dark intervals. The ladder is walked in order
    # with a running floor because the two sources mix: Catppuccin names
    # surface0-2 but its overlay1 is too light to pass as a dark rung, and a
    # derived fallback that ignored the hinted rungs below it would sink under
    # them - an elevated surface rendering darker than the one it sits on.
    surf: dict[str, str] = hints.get('surfaces') or {}
    # a light ladder is tighter than a dark one - the same spread that reads as
    # depth on black reads as dirt on white
    if light:
        rungs: list[tuple[str, float]] = [
            ('low', bt - 3), ('container', bt - 6), ('high', bt - 9),
            ('highest', bt - 12)]
    else:
        rungs = [('low', bt + 5), ('container', bt + 9), ('high', bt + 14),
                 ('highest', bt + 19), ('bright', bt + 22)]
    ladder: dict[str, str] = {}
    edge = bt
    for key, dt in rungs:
        c = surf.get(key)
        if c and sgn * (tone(c) - edge) > 0:
            ladder[key] = hx(c)
            edge = tone(c)
        else:
            t = dt if sgn * (dt - edge) >= 3 else edge + sgn * 3
            ladder[key] = role(bg, t)
            edge = t
    low = surf.get('lowest')
    if light:
        # in a light scheme `bright` is the near-white floor beside `surface`,
        # not the top of the ladder, and `lowest` is the brightest rung
        b = surf.get('bright')
        ladder['bright'] = hx(b) if (b and tone(b) > bt) else role(bg, min(100, bt + 1))
        ladder['lowest'] = hx(low) if (low and tone(low) > bt) else role(bg, min(100, bt + 3))
    else:
        ladder['lowest'] = hx(low) if (low and tone(low) < bt) else role(bg, max(0, bt - 4))

    def layer(key: str, t: float) -> str:
        """Look up a surface rung by role key."""
        return ladder[key]

    # on-roles sit at the far end of their range from the mode's background
    ON_ACCENT = 100 if light else 20
    ACCENT_CONTAINER = 90 if light else 30
    ON_ACCENT_CONTAINER = 10 if light else 90
    INVERSE_PRIMARY = 80 if light else 40
    ON_SURFACE_VARIANT = 30 if light else 80
    OUTLINE = 50 if light else 60
    INVERSE_ON_SURFACE = 95 if light else 20

    return {
        "source_color": primary,
        "primary": primary,
        "on_primary": role(primary, ON_ACCENT),
        "primary_container": role(primary, ACCENT_CONTAINER),
        "on_primary_container": role(primary, ON_ACCENT_CONTAINER),
        "inverse_primary": role(primary, INVERSE_PRIMARY),
        "secondary": secondary,
        "on_secondary": role(secondary, ON_ACCENT),
        "secondary_container": role(secondary, ACCENT_CONTAINER),
        "on_secondary_container": role(secondary, ON_ACCENT_CONTAINER),
        "tertiary": tertiary,
        "on_tertiary": role(tertiary, ON_ACCENT),
        "tertiary_container": role(tertiary, ACCENT_CONTAINER),
        "on_tertiary_container": role(tertiary, ON_ACCENT_CONTAINER),
        "error": error,
        "on_error": role(error, ON_ACCENT),
        "error_container": role(error, ACCENT_CONTAINER),
        "on_error_container": role(error, ON_ACCENT_CONTAINER),
        "surface_container_lowest": layer("lowest", max(0, bt - 4)),
        "surface": bg,
        "surface_dim": bg,
        "surface_container_low": layer("low", bt + 5),
        "surface_container": layer("container", bt + 9),
        "surface_container_high": layer("high", bt + 14),
        "surface_container_highest": layer("highest", bt + 19),
        "surface_bright": layer("bright", bt + 22),
        "surface_tint": primary,
        "on_surface": fg,
        "on_surface_variant": role(fg, ON_SURFACE_VARIANT),
        "surface_variant": layer("high", bt + 14),
        "outline": role(fg, OUTLINE),
        "outline_variant": layer("highest", bt + 19),
        "inverse_surface": fg,
        "inverse_on_surface": role(bg, INVERSE_ON_SURFACE),
        "shadow": "#000000",
        "scrim": "#000000",
    }


# a dark scheme's ground and ink, and the tone M3 puts an accent at on top of
# it: gen-light-palette.py's window for a light scheme, mirrored. The ink gets
# a window too, where the text of Lucid's dark themes sits; a light ground
# taken whole would glare
DARK_SURFACE_MIN, DARK_SURFACE_MAX = 6.0, 12.0
DARK_INK_MIN, DARK_INK_MAX = 85.0, 90.0
DARK_ACCENT_TONE = 80.0


def dark_side(pal: Palette) -> Palette:
    """A light palette (the 36 roles) -> the same palette as a dark scheme.

    gen-light-palette.py the other way round, for a scheme authored light:
    its ink becomes the ground and its ground the ink, each clamped into the
    window Lucid's dark themes sit in, which keeps the neutral hues that make
    the scheme recognisable. The accents keep their hue and chroma and move to
    the tone M3 gives them on a dark ground.

    Args:
        pal: Complete palette dictionary with light surfaces.

    Returns:
        A newly built palette dictionary for dark mode.
    """
    light_bg, light_fg = pal["surface"], pal["on_surface"]
    bg = hx(at_tone(light_fg, min(DARK_SURFACE_MAX, max(DARK_SURFACE_MIN, tone(light_fg)))))
    fg = hx(at_tone(light_bg, min(DARK_INK_MAX, max(DARK_INK_MIN, tone(light_bg)))))
    hints: PaletteHints = {}
    primary = pal.get("primary")
    if primary:
        hints["primary"] = hx(at_tone(primary, DARK_ACCENT_TONE))
    secondary = pal.get("secondary")
    if secondary:
        hints["secondary"] = hx(at_tone(secondary, DARK_ACCENT_TONE))
    tertiary = pal.get("tertiary")
    if tertiary:
        hints["tertiary"] = hx(at_tone(tertiary, DARK_ACCENT_TONE))
    error = pal.get("error")
    if error:
        hints["error"] = hx(at_tone(error, DARK_ACCENT_TONE))
    accents = [hints[role] for role in ("primary", "secondary", "tertiary", "error")
               if role in hints]
    return build_palette(bg, fg, accents, hints, mode="dark")


# hue bands, named the way a theme author would
_HUE_NAMES = [(15, "red"), (40, "orange"), (62, "amber"), (85, "olive"),
              (160, "green"), (188, "teal"), (205, "cyan"), (225, "blue"),
              (250, "indigo"), (280, "violet"), (315, "purple"),
              (340, "magenta"), (352, "pink"), (361, "red")]


def hue_name(h: float) -> str:
    """Return the human colour name for a hue angle in degrees."""
    for edge, name in _HUE_NAMES:
        if h < edge:
            return name
    return "red"


def _surface_word(c: str) -> str:
    """Describe a background colour in the vocabulary of shipped themes."""
    t, (h, s) = tone(c), hue_sat(c)
    if t >= 50:
        # a light scheme's ground
        if s < 0.10:
            return "white" if t >= 95 else "light grey"
        return f"{'pale' if t >= 90 else 'light'} {hue_name(h)}"
    if s < 0.10:
        return "near-black" if t < 8 else ("charcoal" if t < 16 else "slate")
    shade = "deep" if t < 12 else ("dark" if t < 22 else "dim")
    return f"{shade} {hue_name(h)}"


def _accent_word(c: str) -> str:
    """Describe an accent colour by its hue and saturation."""
    h, s = hue_sat(c)
    n = hue_name(h)
    if s < 0.35:
        return f"muted {n}"
    return f"vivid {n}" if s > 0.85 else n


def describe(pal: Palette) -> str:
    """A one-line description in the same voice as the shipped themes.

    An imported scheme has no blurb of its own, and the palette is the only
    thing that reliably says what it looks like. Naming a second accent was
    tried and dropped: tertiary is forced green-ish for `success` so it says
    nothing, and neither it nor secondary told any two schemes apart that the
    surface and primary had not already separated.
    """
    surf = _surface_word(pal["surface"])
    acc = _accent_word(pal["primary"])
    # "dark blue with blue accents" says nothing; name the lift instead
    if hue_name(hue_sat(pal["surface"])[0]) in acc and hue_sat(pal["surface"])[1] >= 0.10:
        lift = tone(pal["primary"]) - tone(pal["surface"])
        # on a light ground the accent sits below it
        if lift < 0:
            acc = "deeper " + acc.split()[-1]
        else:
            acc = ("brighter " if lift > 45 else "lifted ") + acc.split()[-1]
    return f"{surf.capitalize()} with {acc} accents"


# ---- a finished palette as a theme ----
# the roles a palette cannot be without; the shell reads these on every surface
CORE_ROLES = ("surface", "on_surface", "primary", "secondary", "tertiary", "error")


def save_theme(theme_dir: str, name: str, pal: Palette, mode: str = "dark",
               source: str = "", detected: str = "") -> ThemeMeta:
    """Write a palette that is already complete (edited, or a Lucid palette
    file) as <theme_dir>/<id>/ and return its meta.json.

    A theme is authored dark and apply-theme.sh derives its light side. A
    palette made in light is kept as quickshell-light.json, the way an
    imported light scheme is, and its dark side is dark_side() of it. The
    light file is written after the dark one, so apply-theme.sh finds it
    fresh and uses it as it is.

    Args:
        theme_dir: Directory under which the theme folder is created.
        name: Human-readable theme name used to derive the folder id.
        pal: Complete palette to save.
        mode: ``"light"`` or ``"dark"`` palette mode.
        source: Source description stored in metadata.
        detected: Detector label stored in metadata.

    Returns:
        The metadata dictionary written to meta.json.
    """
    base = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-") or "theme"
    tid, n = base, 2
    while os.path.exists(f"{theme_dir}/{tid}"):
        tid, n = f"{base}-{n}", n + 1
    os.makedirs(f"{theme_dir}/{tid}")
    face = dark_side(pal) if mode == "light" else pal
    with open(f"{theme_dir}/{tid}/quickshell.json", "w") as f:
        json.dump(face, f, indent=2)
    if mode == "light":
        with open(f"{theme_dir}/{tid}/quickshell-light.json", "w") as f:
            json.dump(pal, f, indent=2)
    # the swatch and the description are the palette as it was made, light
    # or dark, like an imported scheme's
    meta: ThemeMeta = {
        "id": tid, "name": name, "desc": describe(pal), "swatchBg": pal["surface"],
        "swatchAccent": pal["primary"], "source": source, "detected": detected, "user": True
    }
    with open(f"{theme_dir}/{tid}/meta.json", "w") as f:
        json.dump(meta, f, indent=2)
    return meta


def read_lucid_palette(path: str) -> LucidPaletteFile | None:
    """A palette file Lucid wrote (Settings -> Palettes -> Export), or None.
    It holds every role already, so it goes back in as it is, unbuilt.

    Args:
        path: Path to the exported palette JSON file.

    Returns:
        Parsed name, mode and palette, or ``None`` when the file is missing,
        malformed, or not a complete Lucid palette.
    """
    try:
        with open(path, encoding="utf-8") as f:
            data: object = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict):
        return None
    raw_pal = data.get("palette")
    if data.get("lucid") != "palette" or not isinstance(raw_pal, dict):
        return None
    pal: Palette = {
        k: v.lower() for k, v in raw_pal.items()
        if isinstance(k, str) and isinstance(v, str)
        and re.fullmatch(r"#[0-9a-fA-F]{6}", v)
    }
    if any(r not in pal for r in CORE_ROLES):
        return None
    mode = "light" if data.get("mode") == "light" else "dark"
    return {"name": str(data.get("name") or "").strip(), "mode": mode, "palette": pal}


# ---- the shell's light surfaces, for apps ----
# Theme.qml never draws a light palette as it comes: surface() walks the ladder
# off white and tints it toward the accent. apps read the palette raw, so they
# get the same surfaces from here or they sit beside the bars as flat paper.
# the constants are Theme.qml's _tintLift and _tintTarget
TINT_LIFT = 10
TINT_TARGET = 0.13
TINT_AUTO = 0.7
SURFACE_ROLES = ("background", "surface", "surface_dim", "surface_bright", "surface_variant",
                 "surface_container_lowest", "surface_container_low", "surface_container",
                 "surface_container_high", "surface_container_highest")


def light_tint() -> float:
    """Settings -> General -> Accent tint, as Theme.qml reads it for a light palette."""
    k: object = -1
    try:
        with open(os.path.expanduser("~/.config/quickshell/lucidprefs/prefs.json"), encoding="utf-8") as f:
            prefs: object = json.load(f)
            if not isinstance(prefs, dict):
                raise AttributeError("prefs is not an object")
            k = prefs.get("surfaceTint", -1)
    except (OSError, ValueError, AttributeError):
        k = -1
    return float(k) if isinstance(k, (int, float)) and k >= 0 else TINT_AUTO


def _tint(c: RGB, k: float, primary: RGB) -> RGB:
    """Theme.qml's tint(): pull a neutral toward the accent's hue, then pin it
    back on its own tone so the ladder keeps its spacing.

    Args:
        c: Colour to tint as a 0..1 RGB triple.
        k: Tint amount; non-positive leaves the colour unchanged.
        primary: Accent whose hue and saturation drive the tint.

    Returns:
        The tinted colour as a 0..1 RGB triple.
    """
    if k <= 0 or max(primary) == min(primary):
        return c
    h, _, s = colorsys.rgb_to_hls(*primary)
    t = tone(c)
    pure = at_tone(colorsys.hls_to_rgb(h, 0.55, max(0.55, min(1, s))), t)
    head = max(pure) - min(pure)
    if head <= 0.001:
        return c
    f = min(1.0, k * TINT_TARGET / head)
    mixed = (
        c[0] * (1 - f) + pure[0] * f,
        c[1] * (1 - f) + pure[1] * f,
        c[2] * (1 - f) + pure[2] * f,
    )
    return at_tone(mixed, t)


def app_surfaces(pal: Palette, k: float | None = None) -> Palette:
    """{role: hex} -> the same palette with every surface role where the shell
    draws it. a dark palette, or a tint of 0, comes back unchanged.

    Args:
        pal: Palette role-to-hex mapping.
        k: Optional tint override; defaults to the saved preference.

    Returns:
        A copy of the palette with light surface roles tinted.
    """
    k = light_tint() if k is None else k
    surface, primary = pal.get("surface"), pal.get("primary")
    if not surface or not primary or tone(surface) <= 50 or k <= 0:
        return dict(pal)
    lowest = pal.get("surface_container_lowest") or surface
    shift = max(0, tone(lowest) - (100 - k * TINT_LIFT))
    out = dict(pal)
    for role in SURFACE_ROLES:
        v = pal.get(role)
        if isinstance(v, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", v):
            c = P(v)
            if shift:
                c = at_tone(c, tone(c) - shift)
            out[role] = hx(_tint(c, k, P(primary)))
    return out
