"""A copied journal or dump is released when its window closes; a paste to import is kept."""

import unittest

from test_addon import run


class ExportReleaseTests(unittest.TestCase):
    def test_copied_text_is_released_and_import_text_kept(self):
        run(r"""
        local UI = ForeverFlip.UI
        UI.showText('Export', string.rep('row,', 1000))
        local w = UI.exportFrame
        assert(#w.box:GetText() == 4000)
        w:Hide()
        w:GetScript('OnHide')(w)
        assert(w.box:GetText() == '')
        UI.showText('Import', '', function() return false end)
        w.box:SetText('pasted list')
        w:Hide()
        w:GetScript('OnHide')(w)
        assert(w.box:GetText() == 'pasted list')
        """)


if __name__ == "__main__":
    unittest.main()
