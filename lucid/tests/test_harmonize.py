"""Tests for harmonize-scheme.py: colour parsing and spare-voice selection."""
import importlib.util
import types
from pathlib import Path
from unittest.mock import MagicMock

import pytest

MODULE_PATH = Path(__file__).resolve().parent.parent / "harmonize-scheme.py"
_spec = importlib.util.spec_from_file_location("harmonize_scheme", MODULE_PATH)
assert _spec is not None and _spec.loader is not None
harmonize = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(harmonize)


def make_colours(primary: str, source: str) -> dict[str, dict[str, dict[str, str]]]:
    """Build the minimal matugen colours mapping used by the tests."""
    return {
        "primary": {"default": {"color": primary}},
        "source_color": {"default": {"color": source}},
    }


@pytest.fixture(autouse=True)
def isolated_env(monkeypatch):
    """Keep generator() deterministic and forbid invoking the matugen binary."""
    monkeypatch.setenv("LUCID_MATUGEN_SCHEME", "scheme-tonal-spot")
    monkeypatch.setenv("LUCID_MATUGEN_CONTRAST", "0")

    def fail(*_args, **_kwargs):
        raise AssertionError("subprocess.run should not be called")

    monkeypatch.setattr(harmonize, "subprocess", types.SimpleNamespace(run=fail))


@pytest.fixture
def image(tmp_path):
    """A dummy wallpaper file living under pytest's tmp_path."""
    path = tmp_path / "wallpaper.png"
    path.write_bytes(b"\x89PNG\r\n\x1a\n")
    return str(path)


@pytest.fixture
def own_colours():
    """Base palette whose accent and source are pure red."""
    return make_colours("#ff0000", "#ff0000")


@pytest.fixture
def scheme_run_mock():
    """Factory that wires a mocked scheme_run with a per-index mapping."""
    def install(monkeypatch, runs):
        def fake_scheme_run(image, mode, scheme, contrast, index):
            return runs[index]

        mock = MagicMock(side_effect=fake_scheme_run)
        monkeypatch.setattr(harmonize, "scheme_run", mock)
        return mock

    return install


# --- parts ---------------------------------------------------------------

@pytest.mark.parametrize(
    "value,expected",
    [
        ("#ff0000", (1.0, 0.0, 0.0)),
        ("#00ff00", (0.0, 1.0, 0.0)),
        ("#0000ff", (0.0, 0.0, 1.0)),
        ("#ffffff", (1.0, 1.0, 1.0)),
        ("#000000", (0.0, 0.0, 0.0)),
        ("#804020", (128 / 255, 64 / 255, 32 / 255)),
    ],
)
def test_parts_parses_six_digit_hex(value, expected):
    assert harmonize.parts(value) == pytest.approx(expected)


@pytest.mark.parametrize(
    "value,expected",
    [
        ("#fff", (1.0, 1.0, 1.0)),
        ("#f00", (1.0, 0.0, 0.0)),
        ("#0f8", (0.0, 1.0, 0x88 / 255)),
    ],
)
def test_parts_expands_three_digit_hex(value, expected):
    assert harmonize.parts(value) == pytest.approx(expected)


def test_parts_strips_whitespace_and_hash():
    assert harmonize.parts("  ff8000  ") == pytest.approx((1.0, 128 / 255, 0.0))
    assert harmonize.parts(" #ff8000 ") == pytest.approx((1.0, 128 / 255, 0.0))


# --- chroma --------------------------------------------------------------

@pytest.mark.parametrize(
    "value,expected",
    [
        ("#000000", 0.0),
        ("#ffffff", 0.0),
        ("#808080", 0.0),
        ("#ff0000", 1.0),
        ("#00ff00", 1.0),
        ("#cc6666", 0.5),
    ],
)
def test_chroma_returns_hsv_style_chroma(value, expected):
    assert harmonize.chroma(value) == pytest.approx(expected)


# --- hue_of --------------------------------------------------------------

@pytest.mark.parametrize("value", ["#000000", "#ffffff", "#808080", "#7f8080"])
def test_hue_of_returns_none_for_greys(value):
    assert harmonize.hue_of(value) is None


@pytest.mark.parametrize(
    "value,expected",
    [
        ("#ff0000", 0.0),
        ("#00ff00", 1 / 3),
        ("#0000ff", 2 / 3),
        ("#ffff00", 1 / 6),
        ("#ff00ff", 5 / 6),
    ],
)
def test_hue_of_returns_hue_fraction(value, expected):
    assert harmonize.hue_of(value) == pytest.approx(expected)


# --- hue_gap -------------------------------------------------------------

@pytest.mark.parametrize(
    "a,b,expected",
    [
        (0.0, 0.0, 0.0),
        (0.0, 0.25, 0.25),
        (0.25, 0.0, 0.25),
        (0.0, 0.5, 0.5),
        (0.9, 0.1, 0.2),
        (0.1, 0.9, 0.2),
        (0.0, 0.75, 0.25),
        (0.0, 1.0, 0.0),
    ],
)
def test_hue_gap_uses_shortest_circular_distance(a, b, expected):
    assert harmonize.hue_gap(a, b) == pytest.approx(expected)


def test_hue_gap_is_symmetric():
    assert harmonize.hue_gap(0.2, 0.8) == pytest.approx(
        harmonize.hue_gap(0.8, 0.2)
    )


# --- colour_of -----------------------------------------------------------

def test_colour_of_returns_string_colour():
    colours = {"primary": {"default": {"color": "#aabbcc"}}}

    assert harmonize.colour_of(colours, "primary") == "#aabbcc"


@pytest.mark.parametrize(
    "colours,role",
    [
        ({}, "primary"),
        ({"primary": {}}, "primary"),
        ({"primary": {"default": {}}}, "primary"),
        ({"primary": {"default": {"color": 123}}}, "primary"),
        ({"primary": None}, "primary"),
    ],
)
def test_colour_of_returns_none_when_missing_or_invalid(colours, role):
    assert harmonize.colour_of(colours, role) is None


# --- spare_voices --------------------------------------------------------

def test_spare_voices_skips_run_sharing_own_source(
    monkeypatch, image, own_colours, scheme_run_mock
):
    same_source = make_colours("#00ff00", "#ff0000")
    other = make_colours("#0000ff", "#0000ff")
    mock = scheme_run_mock(monkeypatch, {0: same_source, 1: other, 2: None})

    result = harmonize.spare_voices(own_colours, image, "dark")

    assert result == [other]
    assert [call.args[4] for call in mock.call_args_list] == [0, 1, 2]
    first_args = mock.call_args_list[0].args
    assert first_args[:4] == (
        image, "dark", "scheme-tonal-spot", 0.0
    )


def test_spare_voices_stops_when_scheme_run_fails(
    monkeypatch, image, own_colours, scheme_run_mock
):
    first = make_colours("#00ff00", "#00ff00")
    never = make_colours("#0000ff", "#0000ff")
    mock = scheme_run_mock(
        monkeypatch, {0: first, 1: None, 2: never, 3: never}
    )

    result = harmonize.spare_voices(own_colours, image, "dark")

    assert result == [first]
    assert [call.args[4] for call in mock.call_args_list] == [0, 1]


def test_spare_voices_filters_grey_and_low_chroma(
    monkeypatch, image, own_colours, scheme_run_mock
):
    grey = make_colours("#808080", "#111111")
    low_chroma = make_colours("#7f8080", "#222222")
    scheme_run_mock(monkeypatch, {0: grey, 1: low_chroma, 2: None})

    result = harmonize.spare_voices(own_colours, image, "dark")

    assert result == []


def test_spare_voices_skips_accent_near_own_hue(
    monkeypatch, image, own_colours, scheme_run_mock
):
    near_red = make_colours("#ff1a00", "#111111")
    far_green = make_colours("#00ff00", "#222222")
    mock = scheme_run_mock(
        monkeypatch, {0: near_red, 1: far_green, 2: None}
    )

    result = harmonize.spare_voices(own_colours, image, "dark")

    assert result == [far_green]
    assert mock.call_count == 3


def test_spare_voices_sorts_by_chroma_and_limits_to_two(
    monkeypatch, image, own_colours, scheme_run_mock
):
    green = make_colours("#00ff00", "#111111")
    muted_blue = make_colours("#8080ff", "#222222")
    yellow = make_colours("#ffff00", "#333333")
    scheme_run_mock(
        monkeypatch,
        {0: green, 1: muted_blue, 2: yellow, 3: None},
    )

    result = harmonize.spare_voices(own_colours, image, "dark")

    assert result == [green, yellow]


def test_spare_voices_dedupes_close_hues(
    monkeypatch, image, own_colours, scheme_run_mock
):
    green = make_colours("#00ff00", "#111111")
    near_green = make_colours("#1aff00", "#222222")
    blue = make_colours("#0000ff", "#333333")
    scheme_run_mock(
        monkeypatch,
        {0: green, 1: near_green, 2: blue, 3: None},
    )

    result = harmonize.spare_voices(own_colours, image, "dark")

    assert result == [green, blue]


def test_spare_voices_only_scans_four_stops(
    monkeypatch, image, own_colours, scheme_run_mock
):
    runs = {
        0: make_colours("#00ff00", "#111111"),
        1: make_colours("#ffff00", "#222222"),
        2: make_colours("#0000ff", "#333333"),
        3: make_colours("#ff00ff", "#444444"),
    }
    mock = scheme_run_mock(monkeypatch, runs)

    result = harmonize.spare_voices(own_colours, image, "dark")

    assert len(result) == 2
    assert [call.args[4] for call in mock.call_args_list] == [0, 1, 2, 3]


def test_spare_voices_with_neutral_own_accent_accepts_chromatic_runs(
    monkeypatch, image, scheme_run_mock
):
    neutral = make_colours("#808080", "#808080")
    green = make_colours("#00ff00", "#00ff00")
    blue = make_colours("#0000ff", "#0000ff")
    scheme_run_mock(monkeypatch, {0: green, 1: blue, 2: None})

    result = harmonize.spare_voices(neutral, image, "light")

    assert result == [green, blue]
