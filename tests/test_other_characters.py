"""Stock and the player's other characters: who holds an item, and letters filled for the one who sells."""

import unittest

from test_addon import SETUP, run

HOLD = SETUP + '''local F,UI,A=ForeverFlip,ForeverFlip.UI,ForeverFlip.Advisor
local realm=F.Engine.realmName()
local function alt(name,stock) F.Data.char(F.db,realm..'-'..name).stock=stock end
alt('Mira',{bags={[10]=20},bank={[10]=4}})
alt('Lasqa',{mail={[10]=16}})
alt('Nobody',nil)
F.Data.char(F.db,'Elsewhere-Zed').stock={bags={[10]=99}}
F.Engine.char().stock={bags={[10]=500}}
'''

LETTER = SETUP + '''local F,UI,T=ForeverFlip,ForeverFlip.UI,ForeverFlip.Trade
F.Scan.last=F.Scan.last
ATTACHMENTS_MAX_SEND=3
SendMailFrame=CreateFrame('Frame',nil,MailFrame)
letter,cursor={},nil
function HasSendMailItem(i) return letter[i]~=nil end
function CursorHasItem() return cursor~=nil end
function ClearCursor() if cursor then bags[cursor[1]][cursor[2]].isLocked=false end cursor=nil end
C_Container.PickupContainerItem=function(bag,slot) cursor={bag,slot} end
function ClickSendMailItemButton(i)
    if refuse then return end
    letter[i],cursor=cursor,nil
    taken[letter[i][1]..':'..letter[i][2]]=true
end
taken={}
local info=C_Container.GetContainerItemInfo
C_Container.GetContainerItemInfo=function(bag,slot)
    local i=info(bag,slot)
    if i and taken[bag..':'..slot] then i.isLocked=true end
    return i
end
way={}
T.sellWay=function(key) return way[key] or 'auction' end
F.AH.keyFor(10);F.AH.keyFor(30)
local function count() local n=0 for _ in pairs(letter) do n=n+1 end return n end
'''


class HoldersTests(unittest.TestCase):
    def test_the_others_of_this_realm_are_listed_largest_first(self):
        run(HOLD + '''local o=A.others(10)
        assert(#o==2 and o[1][1]=='Mira' and o[1][2]==24 and o[2][1]=='Lasqa' and o[2][2]==16)
        assert(#A.others(11)==0)''')

    def test_the_tooltip_names_them(self):
        run(HOLD + '''local said
        UI.common.tipStock({AddDoubleLine=function(_,a,b) said=a..'|'..b end,AddLine=function() end},
            function() end,nil,nil,0,nil,10)
        assert(said and said:find('Your other characters',1,true) and said:find('Mira 24, Lasqa 16',1,true),tostring(said))''')


    def test_the_shopping_list_names_them_before_the_other_ways(self):
        run(HOLD + '''fullScan()
        local said
        UI.show('shop'); UI.shopBar.say=function(what) said=what end
        F.Shopping.add('c:10',100,20,'Linen Cloth')
        UI.refreshShoppingActions('c:10')
        assert(said and said:find('Your other characters: Mira 24, Lasqa 16',1,true),tostring(said))
        for _,c in pairs(F.db.chars) do c.stock=nil end
        UI.refreshShoppingActions('c:10')
        assert(not said:find('other characters',1,true),said)''')


class HouseTests(unittest.TestCase):
    """Goods count only where they can be sold: mail does not reach the other faction, connected realms do share."""

    def test_the_other_faction_of_a_forever_house_is_left_out(self):
        run(HOLD + """local function alt(name) return F.Data.char(F.db,realm..'-'..name) end
        assert(F.Compat.caps.factionHouses and UnitFactionGroup('player')=='Alliance')
        alt('Mira').profile={faction='Alliance'}
        alt('Lasqa').profile={faction='Horde'}
        local o=A.others(10)
        assert(#o==1 and o[1][1]=='Mira','the Horde character is not named')
        alt('Lasqa').profile=nil
        assert(#A.others(10)==2,'a character whose faction is not known yet still counts')
        alt('Lasqa').homeScope=realm..'-Horde'
        assert(#A.others(10)==1,'its home auction house tells the faction too')
        local rows=A.countWarehouse()
        assert(#rows==1 and rows[1].total==524 and rows[1].owners.Mira==24 and not rows[1].owners.Lasqa,rows[1].total)
        assert(F.Farm.holding(10,'c:10')==524,F.Farm.holding(10,'c:10'))
        local rows={['1']={key='c:10',qty=3,expires=now+900}}
        alt('Mira').ownedSnapshots={[realm..'-Alliance']={rows=rows}}
        alt('Lasqa').ownedSnapshots={[realm..'-Horde']={rows=rows}}
        assert(F.Trade.listedUnits()[10]==3,'what the Horde character has on sale is no stock here')""")

    def test_retail_counts_both_factions_and_connected_realms(self):
        run(HOLD + """F.Compat.caps.factionHouses=false
        F.Data.char(F.db,realm..'-Lasqa').profile={faction='Horde'}
        F.Data.char(F.db,"Twin Peak's-Mira").stock={bags={[10]=7}}
        assert(#A.others(10)==2)
        GetAutoCompleteRealms=function() return {realm:gsub('%s',''),"TwinPeak's"} end
        local o=A.others(10)
        assert(#o==3 and o[3][1]=="Mira-Twin Peak's" and o[3][2]==7,o[3] and o[3][1])
        local rows=A.countWarehouse()
        assert(rows[1].total==547 and rows[1].owners["Mira-Twin Peak's"]==7 and rows[1].owners.Mira==24,rows[1].total)""")

    def test_analytics_adds_the_characters_of_connected_realms(self):
        run(HOLD + """F.Compat.caps.factionHouses=false
        local An,day=F.Analytics,F.Util.localDay(now)
        local far="Twin Peak's-Mira"
        F.Data.char(F.db,far)
        F.db.gold={[F.Engine.owner()]={[day]=100},[far]={[day]=40},['Elsewhere-Zed']={[day]=9}}
        assert(#An.characters(true)==4 and An.realm(7,now).gold==100)
        GetAutoCompleteRealms=function() return {realm,"Twin Peak's"} end
        assert(#An.characters(true)==5 and An.realm(7,now).gold==140)
        assert(#An.characters(far)==1 and An.characters(far)[1].name=="Mira-Twin Peak's")
        assert(An.goldDays(1,now)[1].gold==140)""")


class ToolTests(unittest.TestCase):
    """A Mining Pick sells for about what a merchant pays, so Sell all and the letter took the only one."""
    PICK = SETUP + '''local F,T=ForeverFlip,ForeverFlip.Trade
    addItem(2901,'Mining Pick',2,'gear')
    for i=1,5 do addAuction(2901,1,1,'S'..i) end
    fullScan(); MerchantFrame:Show()
    local key=F.AH.keyFor(2901,link(2901))
    local function listed() F.AH.invalidateBags(); return #T.vendorSellList() end
    putBag(0,1,2901,1)
    assert(T.sellWay(key,2901)=='vendor','a merchant pays more')
    '''

    def test_one_of_each_tool_stays_and_the_spare_ones_go(self):
        run(self.PICK + '''assert(listed()==0,'the only one')
        putBag(0,2,2901,1); putBag(0,3,2901,1)
        assert(listed()==2,'two to spare')''')

    def test_a_tool_bought_to_resell_or_sent_by_the_player_goes(self):
        run(self.PICK + '''T.setRouteChoice(key,'vendor')
        assert(listed()==1,'the player chose')
        T.setRouteChoice(key)
        assert(listed()==0)
        F.Data.addPosition(F.Engine.char(),key,'Mining Pick',1,1,'flip',nil,now)
        assert(T.keepsTool(key,2901,{})==false,'stock is judged like any other')''')

    def test_retail_works_without_tools(self):
        run(self.PICK + '''F.AH.isRetail=function() return true end
        assert(F.AH.isTool(2901)==false and listed()==1)''')

    def test_a_letter_leaves_one_too(self):
        run(LETTER + '''addItem(2901,'Mining Pick',2,'gear')
        F.AH.keyFor(2901,link(2901))
        putBag(0,1,2901,1); putBag(0,2,2901,1); putBag(0,3,10,20)
        F.AH.invalidateBags()
        local ids={}
        for _,b in ipairs(F.Mail.toSell()) do ids[#ids+1]=b.id end
        assert(#ids==2 and (ids[1]==2901)~=(ids[2]==2901),table.concat(ids,' '))''')


class LetterTests(unittest.TestCase):
    def test_a_letter_takes_what_fits_and_the_next_one_the_rest(self):
        run(LETTER + '''for slot=1,5 do putBag(0,slot,10,20) end
        F.AH.invalidateBags()
        assert(#F.Mail.toSell()==5,#F.Mail.toSell())
        assert(F.Mail.attach()==3 and count()==3)
        assert(#F.Mail.toSell()==2,'those in the letter are not offered again')
        assert(F.Mail.attach()==0,'the letter is full')
        letter={}
        assert(F.Mail.attach()==2)''')

    def test_vendor_stock_hidden_items_and_the_reserve_stay(self):
        run(LETTER + '''putBag(0,1,10,20);putBag(0,2,10,20);putBag(0,3,30,1)
        F.AH.invalidateBags()
        local other
        for _,b in ipairs(F.AH.bagRows()) do if b.id==30 then other=b.key end end
        way[other]='vendor'
        assert(#F.Mail.toSell()==2)
        F.db.settings.reserveShare=.5
        F.db.settings.units=F.db.settings.units or {}
        assert(#F.Mail.toSell()==1,'half stays: '..#F.Mail.toSell())
        F.db.settings.reserveShare=0
        T.hidden=function(key) return key=='c:10' end
        assert(#F.Mail.toSell()==0)''')

    def test_a_held_item_or_a_refusal_attaches_nothing(self):
        run(LETTER + '''putBag(0,1,10,20);F.AH.invalidateBags()
        cursor={9,9}
        assert(F.Mail.attach()==0 and cursor[1]==9,'what the player holds stays in hand')
        cursor=nil;refuse=true
        assert(F.Mail.attach()==0 and cursor==nil and count()==0)''')

    def test_the_button_counts_and_fills_but_never_sends(self):
        run(LETTER + '''function SendMail() error('the player sends') end
        for slot=1,4 do putBag(0,slot,10,20) end
        F.AH.invalidateBags()
        MailFrame:Show();fire('MAIL_SHOW');fire('MAIL_INBOX_UPDATE')
        local b=UI.attachItems
        assert(b and b:GetText():find('(4)',1,true),b and b:GetText())
        b:Click()
        assert(count()==3 and b:GetText():find('(1)',1,true),b:GetText())
        b:Click()
        assert(F.Engine.message=='mail_full')''')

    def test_a_client_without_the_calls_has_no_button(self):
        run(SETUP + '''MailFrame:Show();fire('MAIL_SHOW')
        assert(ForeverFlip.UI.attachItems==nil and #ForeverFlip.Compat.letterPlaces()==0)''')


if __name__ == '__main__':
    unittest.main()
