import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAIN = (ROOT / "qml" / "Main.qml").read_text(encoding="utf-8")


def balanced_delimiters(source):
    """Check (), [] and {} while ignoring quoted strings and comments."""
    pairs = {")": "(", "]": "[", "}": "{"}
    stack = []
    i = 0
    quote = None
    line_comment = False
    block_comment = False
    while i < len(source):
        ch = source[i]
        nxt = source[i + 1] if i + 1 < len(source) else ""
        if line_comment:
            if ch == "\n":
                line_comment = False
            i += 1
            continue
        if block_comment:
            if ch == "*" and nxt == "/":
                block_comment = False
                i += 2
            else:
                i += 1
            continue
        if quote:
            if ch == "\\":
                i += 2
                continue
            if ch == quote:
                quote = None
            i += 1
            continue
        if ch == "/" and nxt == "/":
            line_comment = True
            i += 2
            continue
        if ch == "/" and nxt == "*":
            block_comment = True
            i += 2
            continue
        if ch in ("'", '"'):
            quote = ch
        elif ch in "([{":
            stack.append(ch)
        elif ch in ")]}":
            if not stack or stack.pop() != pairs[ch]:
                return False
        i += 1
    return not stack and quote is None and not block_comment


class ProjectStaticTests(unittest.TestCase):
    def test_all_qml_files_have_balanced_delimiters(self):
        for path in (ROOT / "qml").glob("*.qml"):
            with self.subTest(path=path.name):
                self.assertTrue(balanced_delimiters(path.read_text(encoding="utf-8")))

    def test_city_selection_closes_search_and_hides_keyboard(self):
        self.assertIn("function closeSearch()", MAIN)
        self.assertIn("showSearch = false", MAIN)
        self.assertIn("root.closeSearch()", MAIN)
        self.assertIn("root.searchRequestId++", MAIN)
        self.assertIn("Qt.inputMethod.hide()", MAIN)
        self.assertIn("root.openCity(selected)", MAIN)

    def test_search_field_does_not_auto_focus_on_startup(self):
        self.assertNotIn("Component.onCompleted: forceActiveFocus()", MAIN)
        # Focus needs an explicit request (searchKeyboard) on phone and wide alike.
        self.assertIn("focus: (root.showSearch || root.wide) && root.searchKeyboard", MAIN)
        self.assertIn("function openSearch(", MAIN)

    def test_search_overlay_visibility_is_directly_bound_to_search_state(self):
        # On a phone the overlay hides at once (no slide-out animation that
        # could leave it covering the page); wide screens dock it as a sidebar.
        self.assertRegex(MAIN, r"(?m)^\s*visible: root\.showSearch \|\| root\.wide\s*$")
        self.assertNotIn("visible: root.showSearch || x < parent.width", MAIN)

    def test_search_responses_are_guarded_against_stale_queries(self):
        self.assertIn("property int searchRequestId: 0", MAIN)
        self.assertIn("if (requestId !== root.searchRequestId) return", MAIN)
        self.assertIn("xhr.onerror", MAIN)

    def test_weather_responses_are_guarded_and_parse_errors_handled(self):
        self.assertIn("root.weatherRequestIds[key] !== requestId", MAIN)
        self.assertIn("JSON.parse(xhr.responseText)", MAIN)
        self.assertIn("Weather response could not be parsed", MAIN)
        self.assertIn("xhr.onerror", MAIN)

    def test_hourly_forecast_uses_local_iso_time_not_utc_suffix(self):
        self.assertIn('String(c.time || "").substring(0, 13)', MAIN)
        self.assertNotIn('new Date(d.hourly.time[j] + "Z")', MAIN)

    def test_remove_city_adjusts_active_index_when_removing_before_it(self):
        self.assertIn("if (i < oldActiveIndex)", MAIN)
        self.assertIn("activeIndex = oldActiveIndex - 1", MAIN)
        self.assertIn("activeIndex = Math.min(i, list.length - 1)", MAIN)
        self.assertIn("if (!cityData[activeIndex])", MAIN)
        self.assertIn("swipe.currentIndex = activeIndex", MAIN)

    def test_manifest_template_has_valid_json_after_clickable_substitution(self):
        template = (ROOT / "manifest.json.in").read_text(encoding="utf-8")
        template = template.replace("$ENV{ARCH}", "all")
        template = template.replace("$ENV{CLICK_FRAMEWORK}", "ubuntu-sdk-20.04.1")
        manifest = json.loads(template)
        self.assertEqual(manifest["name"], "delsol-weather.tristan")
        self.assertEqual(manifest["hooks"]["delsol-weather"]["desktop"], "delsol-weather.desktop")

    def test_apparmor_profile_is_valid_json_and_requests_network(self):
        profile = json.loads((ROOT / "delsol-weather.apparmor").read_text(encoding="utf-8"))
        self.assertIn("networking", profile["policy_groups"])
        self.assertEqual(profile["policy_version"], 20.04)


    # ---- Apple-style redesign (1.1.0). These replace the 1.0 layout checks
    # (fixed 39 gu header, 4.5 gu hourly inset, three detail tiles), which
    # described the old layout rather than behaviour worth keeping.

    def test_header_flows_as_a_column_instead_of_a_fixed_height_box(self):
        # The header is a Column, so loading / error / data states can never
        # overlap the hourly card the way the fixed-height box could.
        self.assertIn("id: header", MAIN)
        self.assertNotIn("height: units.gu(39)", MAIN)

    def test_weather_icons_are_bundled_svgs_not_emoji(self):
        icons = ROOT / "assets" / "icons"
        self.assertNotIn("wmoGlyph", MAIN)
        for name in re.findall(r'name = (?:isDay \? )?"([a-z-]+)"(?: : "([a-z-]+)")?', MAIN):
            for n in filter(None, name):
                self.assertTrue((icons / (n + ".svg")).is_file(), n)
        for n in re.findall(r'uiIcon\("([a-z-]+)"\)', MAIN):
            self.assertTrue((icons / ("ui-" + n + ".svg")).is_file(), n)

    def test_snow_backdrop_is_checked_before_the_rain_range(self):
        body = MAIN[MAIN.index("function bgStops"):MAIN.index("function tempColor")]
        self.assertLess(body.index("isSnow(code)"), body.index("isWet(code)"))
        self.assertNotIn("code >= 51", body)

    def test_hourly_list_is_clipped_to_its_card(self):
        hourly = MAIN[MAIN.index("id: hourlyList"):MAIN.index("id: dailyCard")]
        self.assertIn("clip: true", hourly)

    def test_details_grid_has_six_tiles(self):
        self.assertEqual(MAIN.count("DetailTile {"), 6)
        detail = (ROOT / "qml" / "DetailTile.qml").read_text(encoding="utf-8")
        self.assertIn("iconSource: icon", detail)

    def test_remove_confirmation_is_a_centred_sheet(self):
        self.assertNotIn("Dialog {", MAIN)
        self.assertIn("ConfirmSheet {", MAIN)
        sheet = (ROOT / "qml" / "ConfirmSheet.qml").read_text(encoding="utf-8")
        self.assertIn("anchors.centerIn: parent", sheet)

    def test_city_list_does_not_raise_the_keyboard(self):
        self.assertIn("&& root.searchKeyboard", MAIN)
        self.assertIn("root.openSearch(false)", MAIN)
        self.assertIn("Qt.ImhNoPredictiveText", MAIN)

    def test_search_status_only_shows_when_typing(self):
        self.assertIn("visible: searchPage.typing && (searching || searchResults.length === 0)", MAIN)
        self.assertNotIn("Start typing to find your city", MAIN)

    def test_new_forecast_fields_are_optional(self):
        # A response without the 1.1 fields must still show the city.
        self.assertIn("c.apparent_temperature !== undefined ? c.apparent_temperature : null", MAIN)
        self.assertIn("root.pick(d.daily.uv_index_max, 0)", MAIN)

    def test_app_icon_is_the_weather_logo_not_the_template(self):
        import xml.etree.ElementTree as ET
        desktop = (ROOT / "delsol-weather.desktop.in").read_text(encoding="utf-8")
        icon = re.search(r"(?m)^Icon=(.+)$", desktop).group(1)
        svg = (ROOT / icon).read_text(encoding="utf-8")
        root = ET.fromstring(svg)
        self.assertEqual(root.get("viewBox"), "0 0 512 512")
        self.assertIn('id="sky"', svg)          # the weather artwork
        self.assertNotIn("#eaeaea", svg)        # the SDK template's grey background

    def test_city_pages_use_a_snapping_list_not_swipeview(self):
        # SwipeView + Repeater stacked pages at x = 0 after a restart with
        # saved cities, drawing the city names over each other (1.1.2).
        self.assertNotIn("SwipeView {", MAIN)
        pager = MAIN[MAIN.index("id: swipe"):MAIN.index("delegate: Item {")]
        self.assertIn("snapMode: ListView.SnapOneItem", pager)
        self.assertIn("highlightRangeMode: ListView.StrictlyEnforceRange", pager)
        self.assertIn("model: root.cities", pager)

    def test_toolbar_is_opaque(self):
        bar = MAIN[MAIN.index("id: toolbar"):MAIN.index("IconButton {", MAIN.index("id: toolbar"))]
        self.assertNotIn("opacity:", bar)
        self.assertNotIn("Qt.rgba", bar.split("Rectangle {")[0])

    def test_app_is_named_skies_but_keeps_its_id(self):
        # Renamed in 1.2.0. The ID must not change, or the phone installs a
        # second app and the saved cities stay behind with the old one.
        desktop = (ROOT / "delsol-weather.desktop.in").read_text(encoding="utf-8")
        self.assertRegex(desktop, r"(?m)^_Name=Skies$")
        template = (ROOT / "manifest.json.in").read_text(encoding="utf-8")
        template = template.replace("$ENV{ARCH}", "all").replace("$ENV{CLICK_FRAMEWORK}", "x")
        manifest = json.loads(template)
        self.assertEqual(manifest["title"], "Skies")
        self.assertEqual(manifest["name"], "delsol-weather.tristan")
        self.assertIn('applicationName: "delsol-weather.tristan"', MAIN)
        self.assertIn('LocalStorage.openDatabaseSync("sunny-cities"', MAIN)
        self.assertNotIn("Delsol Weather", desktop + template)

    def test_wide_screens_get_a_sidebar_and_a_capped_width(self):
        # Convergence (1.3.0): monitor, tablet landscape, large window.
        self.assertIn("readonly property bool wide: width >= units.gu(90)", MAIN)
        self.assertIn("width: root.wide ? units.gu(40) : parent.width", MAIN)
        self.assertIn("anchors.left: root.wide ? searchPage.right : parent.left", MAIN)
        self.assertIn("Math.min(width - units.gu(3.2), units.gu(130))", MAIN)
        self.assertIn("if (root.showSearch || root.wide) searchTimer.restart()", MAIN)

    def test_keyboard_shortcuts_exist(self):
        for seq in ("StandardKey.Find", "StandardKey.Refresh", '"Right"', '"Left"',
                    "StandardKey.Delete", '"Escape"'):
            self.assertIn(seq, MAIN)
        sheet = (ROOT / "qml" / "ConfirmSheet.qml").read_text(encoding="utf-8")
        self.assertIn('"Return"', sheet)

    def test_desktop_entry_has_qmlscene_launch_command(self):
        desktop = (ROOT / "delsol-weather.desktop.in").read_text(encoding="utf-8")
        self.assertRegex(desktop, r"(?m)^Exec=qmlscene %U qml/Main\.qml$")


if __name__ == "__main__":
    unittest.main(verbosity=2)
