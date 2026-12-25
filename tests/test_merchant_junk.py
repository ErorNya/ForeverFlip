"""Sell junk on the merchant window and Alt-click in the bags, both asked for by a player: our window
hid the game's own Sell All Junk button, and there was no quick way to mark an item to keep."""

import pathlib
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic
from test_merchant_sell_line import BASE

BAGS = BASE + r'''
local UI=F.UI
C_TooltipInfo=nil
local function item(slot,id,quality,more)
    local b={bag=0,slot=slot,key=tostring(id),id=id,count=2,link=link(id),loc={},quality=quality}
    for k,v in pairs(more or {}) do b[k]=v end
    return b
end
for i=1,8 do addItem(7000+i,'Thing '..i,10*i,'commodity') end
bags={
    item(1,7001,0), item(2,7002,0), item(3,7003,1), item(4,7004,0,{locked=true}),
    item(5,7005,0,{bound=true}), item(6,7006,0,{hasNoValue=true}), item(7,7007,2),
}
AH.merchantItems=function() return bags end
AH.accepts=function(b) return not b.refused end
local function ids(list)
    local out={}
    for _,s in ipairs(list) do out[#out+1]=s.id end
    return table.concat(out,',')
end
'''

CLICK = r'''
local alt,shift,ctrl,mouse=true,false,false,'LeftButton'
IsAltKeyDown=function() return alt end
IsShiftKeyDown=function() return shift end
IsControlKeyDown=function() return ctrl end
GetMouseButtonClicked=function() return mouse end
HandleModifiedItemClick=function() return false end
AuctionHouseFrame:Hide(); MailFrame:Hide()
enableHooks()
F.Compat.onBagClick(F.Engine.keepClick)
local said={}
print=function(text) said[#said+1]=text end
local function click(slot) HandleModifiedItemClick(link(7001),{bagID=0,slotIndex=slot}) end
'''


class JunkTests(unittest.TestCase):
    def test_the_list_is_the_grey_items_a_merchant_buys(self):
        run(BAGS + r'''
        assert(ids(T.junkList())=='7005,7002,7001',ids(T.junkList()))
        assert(T.junkList()[1].price==100,'the price of the whole stack')
        T.hide('7002','Thing 2')
        assert(ids(T.junkList())=='7005,7001','a kept grey stays')
        T.unhide('7002')
        T.routeChoice=function(key) return key=='7001' and 'auction' or nil end
        assert(ids(T.junkList())=='7005,7002','the player sends it to the auction house')''')

    def test_grey_stock_bought_for_resale_is_not_junk(self):
        run(BAGS + r'''
        local c=F.Engine.char()
        c.positions['7001']={qty=2,cost=10,mode='flip'}
        c.positions['7002']={qty=2,cost=10,mode='vendor'}
        assert(ids(T.junkList())=='7005,7002',ids(T.junkList()))''')

    def test_the_button_counts_and_sells_only_the_junk(self):
        run(BAGS + r'''
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local b=UI.merchantWin.junk
        assert(b:IsShown() and b:IsEnabled() and b:GetText()=='Sell junk (3)',b:GetText())
        local sold={}
        T.sellJunk=function() for _,s in ipairs(T.junkList()) do sold[#sold+1]=s.id end end
        b:Click()
        assert(table.concat(sold,',')=='7005,7002,7001')
        bags={bags[3]}
        UI.merchant(true)
        assert(not b:IsEnabled() and b:GetText()=='Sell junk')''')

    def test_a_sale_of_junk_goes_through_the_vendor_queue_and_says_so(self):
        run(SETUP + r'''
        local F=ForeverFlip; local T=F.Trade
        putBag(0,1,30,1,'Linen Bag'); putBag(0,2,31,1,'Torn Rag')
        bags[0][1].quality=0; bags[0][2].quality=1
        addItem(31,'Torn Rag',5,'commodity')
        MerchantFrame:Show()
        C_Container.UseContainerItem=function(bag,slot) bags[bag][slot]=nil end
        assert(#T.junkList()==1 and T.junkList()[1].id==30)
        local said={}
        print=function(text) said[#said+1]=text end
        F.Log.add=function(_,text) said[#said+1]=text end
        T.sellJunk(); now=now+1; T.stepVendor()
        assert(not T.vendorJob and not bags[0][1] and bags[0][2],'only the grey item goes')
        assert(table.concat(said,' '):find('sold 1 stacks of junk',1,true),table.concat(said,' '))''')


class KeepClickTests(unittest.TestCase):
    def test_alt_click_keeps_an_item_and_a_second_one_returns_it(self):
        run(BAGS + CLICK + r'''
        click(3)
        assert(T.hidden('7003') and said[1]:find('Kept: Thing 3',1,true),said[1])
        click(3)
        assert(not T.hidden('7003') and said[2]:find('No longer kept: Thing 3',1,true),said[2])
        click(20)
        assert(#said==2,'an empty slot')''')

    def test_other_clicks_leave_the_item_alone(self):
        run(BAGS + CLICK + r'''
        shift=true; click(3); shift=false
        ctrl=true; click(3); ctrl=false
        mouse='RightButton'; click(3); mouse='LeftButton'
        alt=false; click(3); alt=true
        HandleModifiedItemClick(link(7001))
        assert(not T.hidden('7003') and #said==0)
        click(3)
        assert(T.hidden('7003'),'a plain Alt-click in the field')''')

    def test_the_click_works_at_the_auction_house_and_a_mailbox(self):
        run(BAGS + CLICK + r'''
        for _,frame in ipairs({AuctionHouseFrame,MailFrame}) do
            frame:Show()
            click(3); assert(T.hidden('7003'),'kept')
            click(3); assert(not T.hidden('7003'),'back for sale')
            frame:Hide()
        end''')

    def test_the_click_is_left_to_a_loaded_addon_that_takes_it_there(self):
        run(BAGS + CLICK + r'''
        local loaded
        C_AddOns={IsAddOnLoaded=function(name) return name==loaded end}
        IsAddOnLoaded=nil
        for name,frame in pairs({Auctionator=AuctionHouseFrame,Goldwright=AuctionHouseFrame,Postal=MailFrame}) do
            loaded=name
            frame:Show(); click(3)
            assert(not T.hidden('7003'),name..' opens or sends the item with the same click')
            F.db.settings.keepClick='ALT-CTRL-BUTTON1'
            ctrl=true; click(3); ctrl=false
            assert(T.hidden('7003'),'another click is nobody else\'s')
            T.unhide('7003'); F.db.settings.keepClick='ALT-BUTTON1'
            frame:Hide(); click(3)
            assert(T.hidden('7003'),'with '..name..' loaded, away from its window')
            T.unhide('7003')
        end''')

    def test_the_click_set_in_settings_is_the_one_that_works(self):
        run(BAGS + CLICK + r'''
        local s=F.db.settings
        assert(s.keepClick=='ALT-BUTTON1','ready from the start')
        s.keepClick='ALT-SHIFT-BUTTON2'
        click(3); assert(not T.hidden('7003'))
        shift,mouse=true,'RightButton'
        click(3); assert(T.hidden('7003') and said[1]:find('Alt + Shift + Right-click',1,true),said[1])
        s.keepClick=false
        click(3); assert(T.hidden('7003'),'cleared: no click does it')''')

    def test_the_click_works_on_the_rows_of_our_own_lists(self):
        code = r'''
        local F=ForeverFlip
        local UI,T=F.UI,F.Trade
        C_AddOns={IsAddOnLoaded=function(name) return name=='Auctionator' end}
        IsAddOnLoaded=nil
        putBag(0,1,30,2); F.AH.invalidateBags()
        IsAltKeyDown=function() return true end
        local function row(key)
            for _,r in ipairs(UI.sellTable.rows) do if r.key==key and r:IsShown() then return r end end
        end
        UI.show('sell:sale'); UI.refresh()
        assert(AuctionHouseFrame:IsShown() and row('i:30'),'an item for sale')
        row('i:30'):GetScript('OnClick')(row('i:30'),'LeftButton')
        assert(T.hidden('i:30') and not UI.sellSelected,'kept, and nothing chosen')
        UI.show('sell:hidden'); UI.refresh()
        row('i:30'):GetScript('OnClick')(row('i:30'),'LeftButton')
        assert(not T.hidden('i:30'),'back for sale')
        F.db.settings.keepClick=false
        UI.show('sell:sale'); UI.refresh()
        row('i:30'):GetScript('OnClick')(row('i:30'),'LeftButton')
        assert(not T.hidden('i:30'))'''
        run(SETUP + code)
        classic(code)

    def test_a_kept_item_leaves_the_open_merchant_window(self):
        run(BAGS + CLICK + r'''
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local b=UI.merchantWin.junk
        assert(b:GetText()=='Sell junk (3)')
        click(1)
        assert(b:GetText()=='Sell junk (2)',b:GetText())''')

    def test_alt_click_works_on_the_list_of_what_to_sell_here(self):
        run(BAGS + CLICK + r'''
        MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantTab:Click()
        ItemLocation.CreateFromBagAndSlot=function(_,b,s) return {bagID=b,slotIndex=s} end
        local row=UI.merchantView.sellRows[1]
        row.bag,row.slot,row.link=0,3,link(7003)
        row:GetScript('OnMouseUp')(row,'LeftButton')
        assert(T.hidden('7003'))''')


KEY = CLICK + r'''
bound={}
GetBindingKey=function(command) return bound[command] end
local cell={GetBagID=function() return 0 end,GetID=function() return 3 end}
local under=cell
GameTooltip.GetOwner=function() return under end
GameTooltip.IsShown=function() return under~=nil end
local press=F.Engine.keyKeep
'''


class KeepKeyTests(unittest.TestCase):
    """The key of Settings, Shortcuts for the item under the mouse, asked for by a player."""

    def test_the_key_works_everywhere(self):
        run(BAGS + KEY + r'''
        for _,frame in ipairs({AuctionHouseFrame,MailFrame,UIParent}) do
            frame:Show()
            press(); assert(T.hidden('7003'),'kept')
            press(); assert(not T.hidden('7003'),'back for sale')
            if frame~=UIParent then frame:Hide() end
        end
        bound.FOREVERFLIP_KEEP='ALT-K'
        said={}
        press()
        assert(said[1]:find('Kept: Thing 3',1,true) and said[1]:find('ALT-K',1,true),said[1])''')

    def test_the_key_without_an_item_says_what_to_point_at(self):
        run(BAGS + KEY + r'''
        for _,owner in ipairs({UIParent,false}) do
            under=owner or nil
            F.Engine.message=nil
            press()
            assert(F.Engine.message=='keep_point',F.Engine.message)
        end
        under=cell; cell.GetID=function() return 20 end
        F.Engine.message=nil
        press()
        assert(F.Engine.message=='keep_point','an empty slot')
        assert(#said==0 and not T.hidden('7003'))''')

    def test_a_kept_item_leaves_the_open_merchant_window(self):
        run(BAGS + KEY + r'''
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        cell.GetID=function() return 1 end
        press()
        assert(UI.merchantWin.junk:GetText()=='Sell junk (2)',UI.merchantWin.junk:GetText())''')

    def test_both_settings_windows_and_the_game_list_the_key(self):
        listed = r'''
        local UI=ForeverFlip.UI
        UI.show('settings'); UI.show('settings:keys')
        local found
        for i,b in ipairs(UI.BINDINGS) do if b[1]=='FOREVERFLIP_KEEP' then found=UI.keyButtons[i] end end
        assert(found and found.command=='FOREVERFLIP_KEEP')
        assert(BINDING_NAME_FOREVERFLIP_KEEP=='Allow or forbid selling and posting')'''
        run(SETUP + listed)
        classic(listed)
        xml = pathlib.Path(__file__).resolve().parent.parent / 'ForeverFlip' / 'Bindings.xml'
        self.assertIn('ForeverFlip.Engine.keyKeep()', xml.read_text(encoding='utf-8'))


TIP = r'''
UI.tooltips()
AuctionHouseFrame:Hide(); MailFrame:Hide()
local id=7003
local cell={GetBagID=function() return 0 end,GetID=function() return 3 end}
local owner=cell
local info={itemID=7003}
F.Compat.bagItem=function() return info end
local function draw()
    local tip={lines={},GetItem=function() return 'Thing',link(id) end,GetOwner=function() return owner end}
    function tip:AddLine(text) self.lines[#self.lines+1]=text end
    function tip:AddDoubleLine(left,right) self.lines[#self.lines+1]=left..' = '..right end
    function tip:Show() end
    ItemRefTooltip=tip
    for _,render in ipairs(tooltipCalls) do render(tip) end
    return tip.lines
end
local function plain(text) return (text:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')) end
'''


class KeepTooltipTests(unittest.TestCase):
    BLOCK = BAGS + TIP + r'''
    UI.tooltipLines=function(tip) UI.tipBlock(tip,{{'AddLine',n=1,'price'}},'Alliance AH') end
    '''

    def test_the_state_and_the_click_stand_last_over_the_x_line(self):
        run(self.BLOCK + r'''
        local lines=draw()
        assert(plain(lines[#lines]):find(' X ',1,true),lines[#lines])
        assert(plain(lines[#lines-2])=='Selling and posting: ALLOWED',lines[#lines-2])
        assert(plain(lines[#lines-1])=='Press Alt + Left-click to FORBID selling and posting this item',lines[#lines-1])
        assert(lines[#lines-2]:find(UI.C.good..'ALLOWED',1,true) and lines[#lines-1]:find(UI.C.bad,1,true)==1)
        T.hide(AH.keyFor(7003,link(7003)),'Thing 3')
        lines=draw()
        assert(plain(lines[#lines]):find(' X ',1,true),lines[#lines])
        assert(plain(lines[#lines-2])=='Selling and posting: FORBIDDEN',lines[#lines-2])
        assert(plain(lines[#lines-1])=='Press Alt + Left-click to ALLOW selling and posting this item',lines[#lines-1])
        assert(lines[#lines-2]:find(UI.C.bad..'FORBIDDEN',1,true) and lines[#lines-1]:find(UI.C.good,1,true)==1)
        T.unhide(AH.keyFor(7003,link(7003)))
        assert(plain(draw()[3])=='Selling and posting: ALLOWED')''')

    def test_the_click_is_offered_only_where_it_works(self):
        run(self.BLOCK + r'''
        C_AddOns={IsAddOnLoaded=function(name) return name=='Auctionator' or name=='Postal' end}
        IsAddOnLoaded=nil
        local n=#draw()
        owner=UIParent
        assert(#draw()==n-2,'not a bag slot')
        T.hide(AH.keyFor(7003,link(7003)),'Thing 3')
        local lines=draw()
        assert(plain(lines[#lines-1])=='To ALLOW it, press Alt + Left-click on it in your bags',lines[#lines-1])
        MailFrame:Show()
        lines=draw()
        assert(plain(lines[#lines-1]):find('in your bags while the auction house',1,true),lines[#lines-1])
        owner=cell
        assert(plain(draw()[n-1]):find('in your bags while the auction house',1,true))
        MailFrame:Hide()
        assert(plain(draw()[n-1]):find('to ALLOW selling',1,true))
        T.unhide(AH.keyFor(7003,link(7003)))
        -- The lines used to leave the tooltip while the auction house or a mailbox was open.
        for _, frame in ipairs({ AuctionHouseFrame, MailFrame }) do
            frame:Show()
            local lines=draw()
            assert(#lines==n and plain(lines[n-2])=='Selling and posting: ALLOWED',lines[n-2])
            assert(plain(lines[n-1])=='To FORBID it, press Alt + Left-click on it while the auction house and mailbox are closed, or set a key in Settings, Shortcuts',lines[n-1])
            frame:Hide()
        end
        info={itemID=7003,isBound=true,hasNoValue=true}
        assert(#draw()==n-2,'nothing to forbid on an item nobody buys')
        info={itemID=7003,isBound=true}
        assert(#draw()==n,'a merchant buys it')''')

    def test_at_the_auction_house_the_click_is_named_like_everywhere(self):
        run(self.BLOCK + r'''
        for _, frame in ipairs({ AuctionHouseFrame, MailFrame }) do
            frame:Show()
            local lines=draw()
            assert(plain(lines[#lines-1])=='Press Alt + Left-click to FORBID selling and posting this item',lines[#lines-1])
            frame:Hide()
        end
        F.db.settings.keepClick=false
        local lines=draw()
        assert(plain(lines[#lines-1])=='To FORBID it, set a shortcut in Settings, Shortcuts',lines[#lines-1])
        T.hide(AH.keyFor(7003,link(7003)),'Thing 3')
        lines=draw()
        assert(plain(lines[#lines-1])=='To ALLOW it, set a shortcut in Settings, Shortcuts',lines[#lines-1])''')

    def test_a_row_of_ours_offers_the_click_on_the_row(self):
        run(self.BLOCK + r'''
        T.hide(AH.keyFor(7003,link(7003)),'Thing 3')
        AuctionHouseFrame:Show()
        owner={key=AH.keyFor(7003,link(7003))}
        owner.keepRow=owner
        local lines=draw()
        assert(plain(lines[#lines-1])=='Press Alt + Left-click to ALLOW selling and posting this item',lines[#lines-1])''')

    def test_a_bound_key_is_named_everywhere_it_works(self):
        run(self.BLOCK + r'''
        C_AddOns={IsAddOnLoaded=function(name) return name=='Auctionator' or name=='Postal' end}
        IsAddOnLoaded=nil
        local key='K'
        GetBindingKey=function(command) return command=='FOREVERFLIP_KEEP' and key or nil end
        local function last() local lines=draw() return plain(lines[#lines-1]) end
        assert(last()=='Press Alt + Left-click or K to FORBID selling and posting this item',last())
        for _,frame in ipairs({AuctionHouseFrame,MailFrame}) do
            frame:Show()
            assert(last()=='Press K to FORBID selling and posting this item',last())
            T.hide(AH.keyFor(7003,link(7003)),'Thing 3')
            assert(last()=='Press K to ALLOW selling and posting this item',last())
            T.unhide(AH.keyFor(7003,link(7003)))
            frame:Hide()
        end
        key='SHIFT-J'
        assert(last()=='Press Alt + Left-click or SHIFT-J to FORBID selling and posting this item',last())
        T.hide(AH.keyFor(7003,link(7003)),'Thing 3')
        owner=UIParent
        assert(last()=='To ALLOW it, press Alt + Left-click or SHIFT-J on it in your bags',last())
        MailFrame:Show()
        assert(last()=='To ALLOW it, press SHIFT-J on it in your bags',last())''')

    def test_a_forbidden_item_says_so_without_the_block(self):
        run(BAGS + TIP + r'''
        F.db.settings.tooltipPrices=false
        assert(#draw()==0,'an allowed item adds nothing to a tooltip switched off')
        MailFrame:Show()
        assert(#draw()==0,'nor with a mailbox open')
        MailFrame:Hide()
        T.hide(AH.keyFor(7003,link(7003)),'Thing 3')
        local lines=draw()
        assert(#lines==2 and plain(lines[1])=='Selling and posting: FORBIDDEN',lines[1])''')

    def test_the_classic_tooltip_says_so_too(self):
        classic(BASE + r'''
        local UI=ForeverFlip.UI
        assert(UI.classic)
        T.hide(AH.keyFor(2589,link(2589)),'Linen Cloth')
        local tip={lines={},GetItem=function() return 'Linen Cloth',link(2589) end}
        function tip:AddLine(text) self.lines[#self.lines+1]=text end
        function tip:Show() end
        UI.readKeep(tip); UI.writeKeep(tip)
        assert(#tip.lines==2 and tip.lines[1]:find('FORBIDDEN',1,true),tip.lines[1])
        UI.readKeep(tip); UI.tipBlock(tip,{{'AddLine',n=1,'price'}},'Alliance AH'); UI.writeKeep(tip)
        assert(#tip.lines==7 and tip.lines[5]:find('FORBIDDEN',1,true),#tip.lines)''')


class WindowTests(unittest.TestCase):
    def test_the_header_is_the_merchants_own_name(self):
        run(BAGS + r'''
        UnitName=function() return 'Marda Weller' end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local win=UI.merchantWin
        assert(win.name:GetText()=='Marda Weller')
        assert(not win.frame.emblem:IsShown() and not win.frame.brand:IsShown())
        win.page('goods')
        assert(not win.always:IsShown() and not win.alwaysLabel:IsShown())
        win.page('codex')
        assert(win.always:IsShown() and win.alwaysLabel:IsShown())''')

    def test_items_no_merchant_buys_are_named_as_the_players_own(self):
        run(BASE + r'''
        local UI=F.UI
        for _,id in ipairs({2930,2589}) do
            F.Engine.char().positions['i:'..id]=nil
        end
        T.vendorSellList=function() T.vendorRefusedCount,T.vendorRefusedNames=1,{'Instant Poison'} return {} end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local win=UI.merchantWin
        win.page('codex')
        assert(UI.merchantView.refused:GetText()=='1 not sellable')
        assert(win.refusedNote=='No merchant buys 1 of your items, so they stay in your bags.\nInstant Poison',
            win.refusedNote)''')


if __name__ == '__main__':
    unittest.main()
