"""The Classic 3.5 window as the game lays it out (tools/render): its controls stay apart and inside
the window, and the shared Buy materials window works with Classic's own scroll bar."""

import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools" / "render"))

import overlaps  # noqa: E402
import render  # noqa: E402

# The header buttons and the realm line belong to the outer frame, above and under the page.
OUTER = ("Full scan", "Sniper:", "Check all", "Alliance AH", "Full scan processed")


def problems(page, slack=0.2):
    lua = render.load(classic=True)
    render.build(lua, "classic:" + page)
    found = overlaps.check(lua, slack)
    return [p for p in found if not any(word in p for word in OUTER)]


class ClassicLayoutTests(unittest.TestCase):
    def test_shopping_footers_keep_their_controls_apart(self):
        # Add ran under Import, Ignore item past the window and the plan into Remove all; on My bids
        # the plan sat over Refresh and Bid again. Text is allowed 20% more than the renderer's
        # font, as the game's Friz Quadrata is wider.
        for page in ("shop", "mybids"):
            with self.subTest(page=page):
                self.assertEqual(problems(page), [])

    def test_every_settings_page_ends_inside_the_window(self):
        for page in ("presets", "general", "safety", "scan", "messages", "display", "tooltips", "farm", "keys", "data"):
            with self.subTest(page=page):
                lua = render.load(classic=True)
                render.build(lua, "classic:settings:" + page)
                frame = lua.eval("ForeverFlip.UI.settingFrames." + page)
                lowest = overlaps.lowest(lua, frame)
                bottom = max(render.Layout(lua).rect(frame)[1::2])
                self.assertLessEqual(lowest, bottom + 0.5, page)

    def test_buy_materials_sizes_its_list_with_the_classic_scroll_bar(self):
        # The window called bar.resize, which only the Modern bar had: in the game it stopped there
        # and showed no rows and no footer (the simulated widgets answer any name).
        lua = render.load(classic=True)
        render.build(lua, "classic")
        lua.execute("""
            local UI = ForeverFlip.UI
            UI.showMaterialPopup('test', {
                { key = 'c:2770', id = 2770, qty = 6, total = 360, max = 60, name = 'Copper Ore' },
                { key = 'c:2771', id = 2771, qty = 2, total = 20, max = 10, name = 'Tin Ore' },
            }, { title = 'Buy materials for Smelt Bronze', quantity = 2 }, function() end)
        """)
        w = lua.eval("ForeverFlip.UI.materialPopup")
        self.assertIsNotNone(lua.eval("rawget")(w.bar, "resize"))
        self.assertEqual(lua.eval("#ForeverFlip.UI.materialPopup.rows"), 2)
        point = lua.eval("ForeverFlip.UI.materialPopup.totalHead.points[1]")
        self.assertEqual((point.point, point.relPoint), ("RIGHT", "RIGHT"))


if __name__ == "__main__":
    unittest.main()
