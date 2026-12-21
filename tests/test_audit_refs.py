"""Use a small local source tree. No checkout of Gold Capped is required."""

import contextlib
import io
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_audit_refs as refs  # noqa: E402


class AuditReferences(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.gc = self.root / "GC/GoldCapped"
        self.ids = "".join(f"{item} | item\n" for item in sorted(refs.EXPECTED))
        self.write("docs/audits/" + refs.WORKLIST, self.ids)
        self.write("addon/ForeverFlip/Core/Data.lua", "a\nb\nc\nd\n")

    def write(self, name, text="x\n"):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def check(self, notes, expected=0):
        self.write("docs/audits/" + refs.RISK, notes)
        with contextlib.redirect_stdout(io.StringIO()) as out:
            result = refs.main(["--root", str(self.root), "--gc", str(self.gc)])
        self.assertEqual(result, expected, out.getvalue())
        return out.getvalue()

    def test_scopes_and_multiline_ranges_including_documented_absence(self):
        self.write("GC/GoldCapped/Modules/Data.lua")
        self.write("GC/GoldCapped/Modules/DisenchantScan.lua")
        self.write("addon/ForeverFlip/Classic/Main.lua")
        self.write("addon/tests/test_foo.py")
        self.write("site/export.py")
        result = self.check(
            "Core/Data.lua:1-, 2-,\n 3 D.read, 4 D.unpack. Data.lua lines 2-4.\n"
            "C:\\Users\\Asuka\\Desktop\\GC\\GoldCapped\\Modules\\Data.lua:1,\n"
            " DisenchantScan.lua. GC Modules/Data.lua line 1.\n"
            "Modules\\DisenchantScan.lua for Forever Flip; the file does not exist.\n"
            "tests/test_foo.py, site/export.py and Classic/*"
        )
        self.assertIn("117 distinct IDs", result)
        self.assertIn("8 paths", result)
        self.assertIn("7 line references", result)
        self.assertIn("HISTORICAL missing", result)

    def test_invalid_missing_ambiguous_and_escaping_paths_fail(self):
        self.write("addon/ForeverFlip/UI/Data.lua")
        result = self.check(
            "Core/Data.lua:2-5, Data.lua, Missing.lua, ../../../outside.lua\n"
            "Core/Data.lua:3-1, 4. Core/Data.lua:0.", 1
        )
        for reason in ("invalid range 2-5", "invalid range 3-1", "invalid range 0-0",
                       "ambiguous name", "missing file", "outside source tree"):
            self.assertIn(reason, result)

    def test_unavailable_gc_does_not_fall_back_to_addon(self):
        result = self.check("Gold Capped Data.lua, GC Core/Data.lua:2.", 2)
        self.assertIn("2 external unavailable", result)

    def test_duplicate_missing_and_unknown_ids_fail_even_with_same_total(self):
        self.write("docs/audits/" + refs.WORKLIST, self.ids.replace("A01", "A02").replace("F12", "F13"))
        result = self.check("Data.lua", 1)
        for reason in ("A01 occurs 0", "A02 occurs 2", "F12 occurs 0", "F13 occurs 1"):
            self.assertIn(reason, result)
