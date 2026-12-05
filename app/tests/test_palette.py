import re

from server import STABLE_PALETTES, palette_for

HEX_COLOR = re.compile(r"^#[0-9a-f]{6}$")


def test_stable_table_matches_contract():
    expected_families = {
        "v1.0.0": "blue",
        "v1.1.0": "green",
        "v1.2.0": "purple",
        "v1.3.0": "amber",
    }
    assert set(STABLE_PALETTES) == set(expected_families)
    for version, family in expected_families.items():
        palette = palette_for(version)
        assert palette["name"] == family
        assert HEX_COLOR.match(palette["from"])
        assert HEX_COLOR.match(palette["to"])


def test_stable_palettes_are_deterministic():
    for version in STABLE_PALETTES:
        assert palette_for(version) == palette_for(version)
        assert palette_for(version) is not palette_for(version)  # fresh copies


def test_fallback_is_deterministic():
    first = palette_for("v9.9.9-rc.1")
    second = palette_for("v9.9.9-rc.1")
    assert first == second
    assert first["name"] == "custom"
    assert HEX_COLOR.match(first["from"])
    assert HEX_COLOR.match(first["to"])


def test_fallback_differs_across_versions():
    a = palette_for("dev")
    b = palette_for("v2.0.0")
    assert a != b


def test_fallback_not_in_stable_table():
    assert palette_for("dev")["name"] not in {
        palette["name"] for palette in STABLE_PALETTES.values()
    }
