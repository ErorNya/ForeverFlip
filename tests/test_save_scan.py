"""The button that writes a finished full scan to disk for Sync."""

import unittest

from test_addon import SETUP, run

READY = SETUP + '''local F,UI=ForeverFlip,ForeverFlip.UI
local reloads=0
ReloadUI=function() reloads=reloads+1 end
'''


class SaveScanTests(unittest.TestCase):
    def test_it_waits_only_after_a_kept_scan(self):
        run(READY + '''F.db.settings.rawScans=false
        fullScan()
        assert(not UI.common.scanWaits(),'nothing is kept with Keep scans off')
        F.db.settings.rawScans=true
        F.Scan.lastFull=nil
        now=now+3600
        fullScan()
        assert(#F.Raw.saved()>0 and UI.common.scanWaits())
        F.db.settings.rawScans=false
        assert(not UI.common.scanWaits())''')

    def test_a_click_reloads_and_a_running_job_keeps_it(self):
        run(READY + '''F.Mail.job={}
        UI.common.saveScan()
        assert(reloads==0 and F.Engine.message=='reload_busy')
        F.Mail.job=nil
        UI.common.saveScan()
        assert(reloads==1)''')

    def test_the_scan_card_shows_it(self):
        run(READY + '''F.db.settings.rawScans=true
        F.Raw.unsaved=true
        if not UI.scanCard then return end
        UI.common.paintScanCard()
        assert(UI.scanCard.save:IsShown())
        F.Raw.unsaved=nil
        UI.common.paintScanCard()
        assert(not UI.scanCard.save:IsShown())''')


if __name__ == '__main__':
    unittest.main()
