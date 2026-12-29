"""All lists what a strategy's own page lists, and its figures say what they count."""

import unittest

from test_addon import SETUP, run
from test_first_scan_leads import COLD
from test_ready_only import BASE

HIDDEN_RESALE = COLD.replace("fullScan()", "s.medianShare=0; fullScan()") + '''
s.allFlip,s.allVendor,s.allMinSaleChance=true,true,0.8
s.allReadyOnly,s.allHideWeak,s.profileLimits=false,false,false
'''
VENDOR = SETUP + '''
local F=ForeverFlip
local D,UI=F.Deals,F.UI
for i=10,18 do addItem(i,'Cloth '..i,100,'commodity');addAuction(i,60,15) end
fullScan();UI.show('deals:vendor');UI.refresh()
UI.bulkButton:Click()
for _=1,20 do run(.1);if D.search then break end end
local key,id=D.search.key,D.search.item.id
assert(UI.bulkButton:GetText()=='Stop' and not D.get(key).verified)
'''


class AllRowsTests(unittest.TestCase):
    def test_a_vendor_offer_shows_when_the_resale_of_the_item_is_hidden(self):
        run(HIDDEN_RESALE + '''local own,counts=UI.dealsForView('vendor'),{}
        local all=UI.dealsForView('all',nil,nil,counts)
        assert(#own==1 and #all==1 and all[1].key==k and all[1].mode=='vendor', #all)
        assert(not next(counts.hidden or {}), 'the item is on the page')
        assert(UI.dealCount('all')==1)''')

    def test_a_shown_resale_is_not_listed_twice(self):
        run(HIDDEN_RESALE + '''s.allMinSaleChance=0
        local all=UI.dealsForView('all');local seen=0
        for _,d in ipairs(all) do if d.key==k then seen=seen+1 end end
        assert(seen==1 and all[1].mode=='flip', all[1].mode)''')

    def test_a_vendor_switch_off_keeps_the_offer_out(self):
        run(HIDDEN_RESALE + '''s.allVendor=false
        assert(#UI.dealsForView('all')==0 and UI.dealCount('all')==0)''')

    def test_a_lot_for_a_trip_is_a_resale_again_when_between_houses_is_off(self):
        run(HIDDEN_RESALE + '''s.allMinSaleChance=0
        local flip=UI.dealsForView('all')[1]
        assert(flip.mode=='flip', flip.mode)
        local trip={key=k,mode='shop',transfer=true,cost=60,qty=1,others={flip}}
        s.allTransfer=true
        assert(UI.allRoute(trip,now)==nil, 'the trip has its own row')
        s.allTransfer=false
        assert(UI.allRoute(trip,now)==flip, 'the resale is not lost with the strategy off')
        s.allMaxGold=1000
        assert(UI.allRoute(trip,now)==flip, 'nor while another filter is on')''')

    def test_a_lot_for_a_trip_brings_no_lead_of_its_item_into_all(self):
        # Between houses has the row of such a lot. The filters answered no route and did not say why, so a
        # lead of the same item was listed beside that row as if a filter had hidden the deal.
        run(BASE + '''s.allReadyOnly,s.allTransfer=false,true
        F.Scan.last={at=now,scope=F.Engine.scope(),reviews={vendor={},disenchant={},flip={['i:30']={key='i:30',id=30,
            mode='flip',review=true,qty=1,cost=100,profit=80,exit=300,kind='item'}}}}
        local trip={key='i:30',id=30,mode='shop',transfer=true,cost=60,qty=1,exit=300}
        D.list={trip}
        assert(select(3,UI.allRoute(trip,now))==true, 'the answer says it is a trip')
        for _,d in ipairs(UI.dealsForView('all',nil,nil,{})) do assert(not d.review, 'listed twice') end
        assert(D.review('i:30','all')==nil, 'and it cannot be chosen there')
        s.allTransfer=false
        F.Engine.changed()
        local leads=0
        for _,d in ipairs(UI.dealsForView('all',nil,nil,{})) do leads=leads+(d.review and 1 or 0) end
        assert(leads==1, 'with the strategy off the lead is all there is: '..leads)''')

    def test_the_rules_need_no_window(self):
        run(BASE + '''local All=F.DealAll
        F.UI=nil
        s.allReadyOnly,s.allBids,s.allTransfer=false,false,false
        local rows=All.list({},'all')
        assert(#rows==All.count({},'all') and #rows>0, #rows)
        s.allReadyOnly=true
        local op=F.Trade.op
        stale.verified=nil
        local function has(view)
            for _,d in ipairs(All.list(view,'all',nil,true)) do if d.key==stale.key then return true end end
            return false
        end
        F.Trade.op={key=stale.key}
        assert(has({chosen=stale.key,selected=stale.key}), 'the chosen deal stays while it is being bought')
        assert(not has({}), 'and only the chosen one')
        F.Trade.op=op''')

    def test_the_foot_names_every_group_of_rows(self):
        run(SETUP + '''local rows=ForeverFlip.UI.common.allRows
        assert(rows(11,0,0)==nil)
        assert(rows(11,0,9)=='11 deals • 9 on other pages', rows(11,0,9))
        assert(rows(1,2,3)=='1 deal • 2 to review • 3 on other pages')
        assert(rows(0,2,0)=='0 deals • 2 to review')''')

    def test_the_foot_adds_up_to_the_tab_and_sums_the_deals_only(self):
        run(BASE + '''s.allReadyOnly,s.allBids=false,true
        F.DealAll.info=function(_,_,out)
            out=out or {}
            out[#out+1]={info='bids',key='bid:1',itemKey='i:30',target='i:30',name='Ring',id=30,cost=900,profit=900}
            return out,1
        end
        UI.show('deals:all');UI.refresh()
        local foot=UI.dealTable.foot.tiles
        assert(#UI.dealSorted==3, #UI.dealSorted)
        assert(foot[1].value:GetText()=='2 deals • 1 on other pages', foot[1].value:GetText())
        assert(foot[2].value:GetText()==F.Util.tableMoney(200), foot[2].value:GetText())''')


class ReadyFigureTests(unittest.TestCase):
    def test_the_scan_card_counts_the_ready_deals_of_all(self):
        cases = (
            ("deals:all", "", 1), ("deals:all", "s.allReadyOnly=false", 1),
            ("deals:all", "stale.verified=now", 2), ("deals:all", "now=now+D.FRESH+1", 0),
            ("deals:all", "ready.limitsChanged=true", 0), ("deals:vendor", "s.allReadyOnly=false", 1),
        )
        for page, change, expected in cases:
            with self.subTest(page=page, change=change):
                run(BASE + f'''UI.leftPanel.GetHeight=function() return 700 end
                {change}
                UI.show('{page}');UI.refresh()
                local shown=UI.scanCard.figures[4]:GetText()
                assert(tonumber(shown)=={expected}, tostring(shown))
                UI.common.paintScanCard()
                assert(UI.scanCard.figures[4]:GetText()==shown, 'the same after a repaint')''')


    def test_the_checked_figure_is_the_same_on_every_page(self):
        run(BASE + '''s.allReadyOnly,s.allBids,stale.verified=false,true,now
        F.DealAll.info=function(_,_,out)
            out=out or {}
            out[#out+1]={info='bids',key='bid:1',itemKey='i:30',target='i:30',name='Ring',id=30,cost=900,profit=900}
            return out,1
        end
        F.Scan.last={at=now,scope=F.Engine.scope(),reviews={vendor={},disenchant={},flip={['i:34']={key='i:34',id=34,
            mode='flip',review=true,qty=1,cost=100,profit=80,exit=300,kind='item',checkedAt=now}}}}
        UI.leftPanel.GetHeight=function() return 700 end
        local function told(page)
            UI.show(page);UI.refresh()
            return UI.scanCard.figures[3]:GetText()
        end
        local elsewhere=told('stats')
        local n,all=elsewhere:match('(%d+)%D+(%d+)')
        assert(n and n==all and tonumber(n)==3,elsewhere)
        assert(told('deals:all')==elsewhere,told('deals:all')..' / '..elsewhere)
        assert(UI.dealCount('all')==4)''')


class CheckAllTests(unittest.TestCase):
    def test_the_hover_says_what_the_button_does_now(self):
        run(SETUP + '''fullScan()
        local UI=ForeverFlip.UI
        UI.show('deals:all');UI.refresh()
        local b=UI.bulkButton
        local function title()
            b:GetScript('OnEnter')(b);local t=GameTooltip:GetText();b:GetScript('OnLeave')(b);return t
        end
        assert(b:GetText()=='Check all' and title()=='Check all', title())
        b:Click();UI.refresh()
        assert(b:GetText()=='Stop' and title()=='Stop', title())
        b:Click();UI.refresh()
        assert(b:GetText()=='Check all' and title()=='Check all')''')

    def test_an_answer_after_stop_checks_nothing(self):
        run(VENDOR + '''UI.bulkButton:Click();UI.refresh()
        assert(not D.search and not D.batch);run(.4)
        fire('COMMODITY_SEARCH_RESULTS_UPDATED',id);UI.refresh()
        assert(not D.get(key).verified and not UI.buyButton:IsEnabled())''')

    def test_a_check_asked_after_stop_takes_its_own_answer(self):
        run(VENDOR + '''UI.bulkButton:Click();UI.refresh();run(.4)
        D.verify(key)
        for _=1,30 do run(.1);if D.search then break end end
        assert(D.search and D.search.key==key);answer()
        assert(D.get(key).verified, 'the new search is answered')''')

    def test_a_search_of_the_player_is_still_learned_later(self):
        run(VENDOR + '''UI.bulkButton:Click();UI.refresh()
        now=now+120
        fire('COMMODITY_SEARCH_RESULTS_UPDATED',id)
        assert(not D.get(key).verified, 'the answer of the stopped search, however late')
        F.AH.noteItemSearch({itemID=id}) -- the player's search in the game's Buy tab (A.hookBrowse)
        fire('COMMODITY_SEARCH_RESULTS_UPDATED',id)
        assert(D.get(key).verified, 'the answer to another search')''')

    def test_the_menu_counts_a_new_scan_on_every_page_of_the_group(self):
        run(BASE + '''local UI=F.UI
        local function badge()
            for _,chip in ipairs(UI.chips) do
                if chip.row.id=='deals:all' then return tonumber(chip.row.ffBadge.text:GetText()) end
            end
        end
        s.allReadyOnly=false
        UI.show('bids');UI.refresh()
        local before=badge()
        assert(before==UI.dealCount('all') and before>0,before)
        for i=600,604 do addItem(i,'Cloth '..i,1000,'commodity');addAuction(i,60,15) end
        now=now+1000
        fullScan();UI.refresh()
        assert(UI.section=='bids' and UI.dealCount('all')>before)
        assert(badge()==UI.dealCount('all'),badge()..' of '..UI.dealCount('all'))
        local counted,count=0,UI.dealChipCounts
        UI.dealChipCounts=function(...) counted=counted+1 return count(...) end
        UI.refresh();UI.refresh()
        assert(counted==0,'nothing changed: '..counted)''')


class KeptCountTests(unittest.TestCase):
    """Outside Deals the number beside Deals may be about two seconds old, because counting every deal
    took half of each redraw there."""

    OPEN = VENDOR.split('UI.bulkButton:Click()')[0] + '''
    UI.show('settings');run(3)
    local counted,count=0,F.DealAll.count
    F.DealAll.count=function(view,filter,...)
        if filter=='all' then counted=counted+1 end
        return count(view,filter,...)
    end
    local function badge()
        for _,c in ipairs(UI.categories) do
            if c.group.label=='Deals' then return tonumber(c.ffBadge.text:IsShown() and c.ffBadge.text:GetText() or 0) end
        end
    end
    local function real() return (count(UI.common.allView(),'all')) end
    assert(badge()==real() and badge()>1,badge())
    '''

    def test_changes_in_a_row_count_the_deals_once(self):
        run(self.OPEN + '''F.Engine.changed();UI.refresh();counted=0
        for _=1,4 do F.Engine.changed();UI.refresh() end
        assert(counted==0,'four redraws at one moment: '..counted)
        for _=1,40 do F.Engine.changed();run(.25) end
        assert(counted>=4 and counted<=10,'ten seconds of changes: '..counted)''')

    def test_a_filter_shows_in_the_number_within_seconds(self):
        run(self.OPEN + '''F.Engine.changed();UI.refresh()
        local before=badge()
        F.db.settings.allVendor=false
        F.Engine.changed();UI.refresh()
        run(3)
        assert(real()<before and badge()==real(),badge()..' of '..real())''')

    def test_a_deal_that_left_and_a_new_scan_count_at_once(self):
        run(self.OPEN + '''F.Engine.changed();UI.refresh()
        local before=badge()
        F.Deals.remove(F.Deals.list[1].key);UI.refresh()
        assert(badge()==before-1 and badge()==real(),badge())
        for i=600,604 do addItem(i,'Cloth '..i,100,'commodity');addAuction(i,60,15) end
        now=now+1000
        fullScan();UI.refresh()
        assert(badge()==real() and badge()>before,badge()..' of '..real())''')

    def test_the_deals_page_counts_on_every_redraw(self):
        run(self.OPEN + '''UI.show('deals:vendor');UI.refresh()
        F.db.settings.allVendor=false
        F.Engine.changed();UI.refresh()
        assert(badge()==real(),badge()..' of '..real())''')


if __name__ == '__main__':
    unittest.main()
