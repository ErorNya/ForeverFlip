"""Three things a player asked for: item names in their quality colour on the Buy tab, the game's red
close button in the Warcraft look, and a level line in the bar under My auctions."""

import unittest

from test_addon import SETUP, run
from test_buy_navigation import ORE

QUALITY = r'''
ITEM_QUALITY_COLORS={[2]={r=0.12,g=1,b=0},[3]={r=0,g=0.44,b=0.87}}
local real=C_Item.GetItemInfo
C_Item.GetItemInfo=function(id)
    local name,l,_,a,b,c,d,e,f,g,h=real(id)
    if not name then return nil end
    local n=type(id)=='number' and id or tonumber(tostring(id):match('item:(%d+)'))
    return name,l,n==72 and 3 or 2,a,b,c,d,e,f,g,h
end
'''


class QualityColourTests(unittest.TestCase):
    def test_names_on_the_buy_tab_have_the_colour_of_their_quality(self):
        run(QUALITY + ORE + r'''
        -- The mock keeps no text colours: each text records the last one it is given.
        for _,w in ipairs(widgets) do
            if w.kind=='FontString' then
                w.SetTextColor=function(self,r,g,b) self.ink={r,g,b} end
            end
        end
        search:Click(); browseAnswer()
        local function ink(text)
            local c=assert(rawget(label(text),'ink'),'no colour set')
            return c[1],c[2],c[3]
        end
        local r,g,b=ink('Copper Ore')
        assert(r==0.12 and g==1 and b==0,'a green is green: '..tostring(r)..','..tostring(g)..','..tostring(b))
        r,g,b=ink('Iron Ore')
        assert(r==0 and g==0.44 and b==0.87,'a blue is blue')''')

    def test_an_item_not_loaded_yet_is_white(self):
        run(r'''
        local UI=ForeverFlip.UI
        ITEM_QUALITY_COLORS={[2]={r=0.12,g=1,b=0}}
        ForeverFlip.Compat.itemInfo=function() return nil end
        local white=UI.theme.rgb.white
        local r,g,b=UI.common.house.quality(5,'item:5')
        assert(r==white[1] and g==white[2] and b==white[3])''')


class CloseButtonTests(unittest.TestCase):
    def test_the_warcraft_look_keeps_the_games_close_button(self):
        run(SETUP + r'''
        local F,UI=ForeverFlip,ForeverFlip.UI
        F.db.settings.look='warcraft'
        UI.theme.applyPreferences()
        local w=UI.dialog('FFCloseProbe',300,200,'Probe')
        assert(w.close.template=='UIPanelCloseButton' and rawget(w.close,'ffCross')==nil)
        w:Show(); w.close:Click()
        assert(not w:IsShown())''')

    def test_the_modern_look_keeps_its_thin_cross(self):
        run(SETUP + r'''
        local w=ForeverFlip.UI.dialog('FFCloseProbe',300,200,'Probe')
        assert(rawget(w.close,'ffCross'))''')


class AuctionBarTests(unittest.TestCase):
    def test_the_total_is_level_with_the_buttons_when_it_stands_alone(self):
        run(SETUP + r'''
        local UI=ForeverFlip.UI
        UI.show('auctions')
        local lift=UI.theme.TEXT_LIFT
        for _,fs in ipairs({UI.auctionTotal,UI.auctionText}) do
            fs.SetPoint=function(self,_,_,_,_,y) self.at=y end
        end
        local function height(fs) return fs.at-lift end
        UI.auctionTotal:SetText('Total on sale: 1g'); UI.auctionText:SetText('')
        UI.layoutAuctions()
        assert(math.abs(height(UI.auctionTotal))<0.01,height(UI.auctionTotal))
        UI.auctionText:SetText('Undercut: 2')
        UI.layoutAuctions()
        assert(height(UI.auctionTotal)>5 and height(UI.auctionText)<-5)''')

    def test_nothing_but_cancel_takes_room_from_the_sums(self):
        # Refresh, Check prices and Search cut the deposits off the end of the line.
        run(SETUP + r'''
        local UI=ForeverFlip.UI
        UI.show('auctions')
        local bar=UI.cancelAuction:GetParent()
        for _,w in ipairs(widgets) do
            if w.kind=='Button' and w:GetParent()==bar and w:IsShown() then
                assert(w==UI.cancelAuction, w:GetText())
            end
        end''')


class CheckedCountTests(unittest.TestCase):
    def test_bids_and_trips_are_not_counted_as_waiting_for_a_check(self):
        run(SETUP + r'''
        local F,UI=ForeverFlip,ForeverFlip.UI
        local real=UI.dealCount
        UI.dealCount=function() return 9,2,4,1,3 end
        F.Deals.search={key='x'}
        F.Sniper.active=function() return false end
        UI.selected=nil
        UI.refreshStatus()
        assert(UI.status:GetText()=='Checking deals on the auction house: 4 / 6',UI.status:GetText())''')

    def test_a_checked_lead_counts_as_checked(self):
        run(SETUP + r'''
        local F,UI=ForeverFlip,ForeverFlip.UI
        local lead={key='i:30',mode='flip'}
        F.Deals.appendReviews=function(_,out) if out then out[#out+1]=lead end return 1 end
        F.DealAll.route=function(_,d) return d end
        F.DealAll.info=function() return {{},{}} end
        F.Deals.list={}
        local all,reviews,checked,_,info=UI.dealCount('all')
        assert(all==3 and reviews==1 and checked==0 and info==2)
        lead.checkedAt=now
        F.Engine.changed()
        checked=select(3,UI.dealCount('all'))
        assert(checked==1)''')


if __name__ == '__main__':
    unittest.main()
