"""Background searches stop on a setting, and give way while another addon's auction page is open."""

import unittest

from test_addon import SETUP, runtime

BASE = SETUP + '''
enableBrowse(2)
fullScan()
local F=ForeverFlip
local Sn,D,A=F.Sniper,F.Deals,F.AH
F.db.settings.autoVerify=true;F.db.settings.sniper=true
local QUERIES={SendBrowseQuery=true,SearchForItemKeys=true,SendSearchQuery=true,SendSellSearchQuery=true,
  RequestMoreBrowseResults=true,RequestMoreItemSearchResults=true,RequestMoreCommoditySearchResults=true}
function queriesSince(n)
  local out={}
  for i=n+1,#calls do if QUERIES[calls[i][1]] then out[#out+1]=calls[i][1] end end
  return out
end
'''


class BackgroundSearchTests(unittest.TestCase):
    def test_the_setting_stops_every_search_nobody_clicked(self):
        lua = runtime()
        lua.execute(BASE + '''
        F.db.settings.backgroundSearch=false
        F.UI.frame:Hide();run(0.1)
        assert(D.holding(),'background work holds')
        local n=#calls;run(300)
        assert(#queriesSince(n)==0,table.concat(queriesSince(n),','))
        assert(Sn.paused()=='Sniper paused: background searches are off in Settings',tostring(Sn.paused()))
        -- The player's own click still searches.
        local key=D.list[1] and D.list[1].key
        if key then
          n=#calls;D.verify(key);run(2)
          assert(#queriesSince(n)>0,'a clicked check searches')
        end
        -- Back on: the background work goes on.
        F.db.settings.backgroundSearch=true
        n=#calls;run(300)
        assert(#queriesSince(n)>0,'searches resume')''')

    def test_another_addons_page_holds_background_searches(self):
        lua = runtime()
        lua.execute(BASE + '''
        -- An addon page in our window (More): none of the game's pages is shown.
        F.UI.frame:Hide()
        F.UI.win.view='other'
        local frame=rawget(F.UI.win,'frame')
        if not frame then frame=CreateFrame('Frame');F.UI.win.frame=frame end
        frame:Show()
        assert(A.playerUse()=='other',tostring(A.playerUse()))
        assert(D.holding())
        local n=#calls;run(300)
        assert(#queriesSince(n)==0,table.concat(queriesSince(n),','))
        assert(Sn.paused()=="Sniper paused: another addon's auction page is open",tostring(Sn.paused()))
        -- One of the game's own pages in view: the usual rules apply again.
        local browse=CreateFrame('Frame');AuctionHouseFrame.AuctionsFrame=browse;browse:Show()
        assert(A.playerUse()~='other')
        AuctionHouseFrame.AuctionsFrame=nil
        F.UI.win.view='codex'
        assert(A.playerUse()==nil)''')

    def test_on_by_default(self):
        lua = runtime()
        lua.execute(BASE + '''assert(F.db.settings.backgroundSearch==true)''')


if __name__ == "__main__":
    unittest.main()
