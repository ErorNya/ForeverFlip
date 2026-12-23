"""tools/live_interface.py opens an issue when a client has moved past the TOC, and only then."""

import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "tools"))
import live_interface  # noqa: E402


class LiveInterface(unittest.TestCase):
    def test_a_version_text_gives_the_number_the_client_reports(self):
        self.assertEqual(live_interface.interface("12.1.7.71586\n"), 120107)
        self.assertEqual(live_interface.interface("1.60.1.71542"), 16001)

    def test_a_page_that_is_not_a_version_is_an_error_not_a_quiet_pass(self):
        with self.assertRaises(ValueError):
            live_interface.interface("404: Not Found")

    def test_only_the_client_that_moved_is_named(self):
        text = live_interface.behind([16001, 120105], {"forever": "1.60.1.71542", "live": "12.1.7.71586"})
        self.assertIn("Retail is 12.1.7.71586, interface 120107", text)
        self.assertNotIn("WoW Forever is", text)

    def test_nothing_is_printed_when_the_toc_is_current(self):
        self.assertEqual(live_interface.behind([16001, 120107], {"forever": "1.60.1.1", "live": "12.1.7.2"}), "")


if __name__ == "__main__":
    unittest.main()
