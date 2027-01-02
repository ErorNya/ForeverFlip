"""The card of a run: what it shows, the questions it asks and its buttons (UI/UIFarmRun.lua)."""

import unittest

from farm_world import world
from test_farm_run import RUN

CARD = RUN.replace('UI=nil', '') + '''
R=F.UI.common.farmRun
function card() return ForeverFlipRun end
function press(caption)
    for _,box in ipairs({card().ask,card().bar}) do
        for _,b in ipairs(box.buttons) do
            if b:IsShown() and box:IsShown() and b:GetText()==caption then b:Click() return end
        end
    end
    error('no button '..caption)
end
function asked() return card().ask:IsShown() and card().ask.head:GetText() or nil end
function hover(on)
    card().IsMouseOver=function() return on end
    card().scripts.OnUpdate(card(),1)
end
'''

VISIT = '''
function good(id,name,copper,perDay) addItem(id,name,5,'commodity') price(id,copper,perDay) end
function said() return card().ask.text:GetText() end
function rate() return card().rate:GetText() end
function visit(npc,goods)
    UnitGUID=function(u) return u=='npc' and 'Creature-0-1-0-1-'..npc..'-0000000001' or 'Player-1' end
    merchantItems=goods fire('MERCHANT_SHOW') run(1)
end
-- Vinasia, as a player met her: the run came for three of her goods and the window lists five.
function vinasia()
    good(3592,'Padded Bracers',9699,0.72) good(2117,'Thin Cloth Shoes',1570,3) good(3600,'Thin Cloth Bracers',2236,1.2)
    good(2120,'Thin Cloth Pants',700,0.6) good(2121,'Thin Cloth Armor',90,4)
    P.toMerchant({npc=4175,name='Vinasia',map=1457,x=0.6,y=0.72,items={3600,2117,2120},qty={1,2,1},price={22,33,50},gain=5619})
    run(1)
    visit(4175,{{id=2121,price=50},{id=3600,price=22},{id=2120,price=50},{id=2117,price=33},{id=3592,price=1894}})
end
'''


def card(code='', **more):
    lua = world(CARD + code, **more)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


class CardTests(unittest.TestCase):
    def test_it_comes_with_a_run_and_goes_with_it(self):
        card('''
        assert(not card(),'no card without a run')
        begin(20)
        local w=card() assert(w:IsVisible())
        assert(w.dist:GetText():find('yd'),w.dist:GetText())
        assert(w.name:GetText()=='Copper Ore' and w.time:GetText():find('left'),w.time:GetText())
        assert(not w.ask:IsShown(),'nothing to ask yet')
        stop(true)
        assert(w.worth:GetText():find('^%+'),w.worth:GetText())
        P.finish() assert(not w:IsShown())
        ''')

    def test_the_buttons_show_under_the_pointer_only(self):
        card('''
        F.Farm.saved().sessions[1]={at=now,secs=60,place=1429,what=2770,scope='x',loot={}}
        begin() hover(false) assert(not card().bar:IsShown())
        hover(true) assert(card().bar:IsShown())
        local at=T.trail.at press('Skip stop') assert(T.trail.at~=at,'the next stop')
        press('Pause') assert(P.run().paused and asked()=='Paused')
        press('Resume') assert(not P.run().paused and not asked())
        press('Smaller') assert(F.db.settings.farmSmall and not card().row:IsShown())
        press('Bigger') assert(card().row:IsShown())
        press('Finish') assert(not P.run() and not card():IsShown())
        ''')

    def test_time_asks_and_does_not_end_the_run(self):
        card('''
        local r=begin(20) r.secs=r.limit F.Engine.emit('farmRun')
        assert(asked()=='20 minutes are up',asked())
        press('10 min more') assert(not asked() and r.limit==r.secs+600)
        r.secs=r.limit F.Engine.emit('farmRun') press('No limit')
        assert(not r.limit and card().time:GetText():find('no limit'))
        ''')

    def test_full_bags_lead_to_a_mailbox(self):
        card('''
        local r=begin()
        C_Container.GetContainerNumFreeSlots=function() return 0,0 end
        F.Engine.emit('farmRun') assert(asked()=='Your bags are full',asked())
        if T.nearestBox('mail') then press('Lead me there') assert(T.goal().kind=='mail' and not asked()) end
        ''')

    def test_an_empty_zone_asks_once(self):
        card('''
        local r=begin()
        T.crowded=function() return true end r.empty=6
        F.Engine.emit('farmRun') assert(asked():find('empty stops in a row'),asked())
        press('Stay here') assert(not asked() and r.stay)
        r.stay=nil F.db.settings.farmCrowded=false F.Engine.emit('farmRun') assert(not asked(),'switched off')
        ''')

    def test_the_way_to_another_layer(self):
        card('''
        local r=begin() T.crowded=function() return true end r.empty=#T.trail.stops N.elsewhere=function() return nil end
        F.Engine.emit('farmRun') assert(asked()=='The whole loop was empty: '..#T.trail.stops..' stops',asked())
        -- The player left General: there is nobody to ask, the way there is told all the same.
        press('Other layer') assert(asked()=='Another layer has other veins',asked())
        for _,b in ipairs(card().ask.buttons) do assert(not b:IsShown() or b:GetText()=='Stay here',b:GetText()) end
        GetChannelList=function() return 1,'Trade',false,2,'LocalDefense',false,3,'General',false,5,'ForeverFlip',false end
        local said={} C_ChatInfo=C_ChatInfo or {}
        C_ChatInfo.GetChannelInfoFromIdentifier=function(id) return {zoneChannelID=id=='3' and 1 or 0} end
        C_ChatInfo.SendChatMessage=function(text,kind,_,to) said[#said+1]={text,kind,to} end
        F.Engine.emit('farmRun') assert(card().ask.text:GetText():find('another layer of Elwynn Forest',1,true),'the words are shown before')
        assert(#said==0) press('Ask in General')
        assert(#said==1 and said[1][1]==T.layerCall() and said[1][2]=='CHANNEL' and said[1][3]=='3')
        assert(asked()=='Asked in General',asked()) T.callLayer() assert(#said==1,'not twice in two minutes')
        fire('SHARD_TRANSFER_IMMINENT') assert(asked()=='The game moves you to another layer',asked())
        r.empty=0 T.crowded=function() return false end
        fire('SHARD_TRANSFER') assert(not asked(),asked())
        r.layer='wanted' F.Engine.emit('farmRun') press('Stay here') assert(not asked() and r.stay and not r.layer)
        ''')

    def test_a_run_of_another_character_says_so(self):
        card('''
        local a=begin() stop(true) P.pause('left') assert(asked()=='Paused since you left the game',asked())
        a.owner='Realm-Other' F.Engine.emit('farmRun') assert(asked()=='A run of another character',asked())
        press('Resume') assert(not asked() and P.run()~=a and P.runs()[2]==a)
        ''')

    def test_retail_has_no_layers_to_ask_for(self):
        card('''
        begin() F.AH.isRetail=function() return true end T.crowded=function() return true end N.elsewhere=function() return nil end
        F.Engine.emit('farmRun') assert(asked() and card().ask.text:GetText():find('No better zone is known now',1,true))
        for _,b in ipairs(card().ask.buttons) do assert(not b:IsShown() or b:GetText()=='Stay here',b:GetText()) end
        ''')

    def test_an_empty_stop_counts_down(self):
        card('''
        F.Compat.tracking=function() return {{index=2,name='Find Minerals',spell=2580,active=true}} end
        begin() local goal=T.goal() ride(1429,goal.x,goal.y,20)
        run(1) assert(card().crowd:GetText():find('^Empty%? Next in %d s$'),card().crowd:GetText())
        run(4) assert(card().crowd:GetText()=='Empty, on to the next',card().crowd:GetText())
        run(6) assert(card().crowd:GetText()~='Empty, on to the next')
        assert(card().row.note:find('Usually 1 stop in %d+ has something'),card().row.note)
        ''')

    def test_a_better_zone_gets_the_time_that_is_left(self):
        card('''
        local r=begin(20) stop(true) r.secs=300
        T.crowded=function() return true end
        local other for _,e in ipairs(N.gatherRows()) do if e.map~=r.map and e.what==2770 then other=e end end
        if not other then other={map=1436,what=2770,name='Copper Ore',profit=900,status={cls='quiet'}} end
        N.elsewhere=function() return other end
        F.Engine.emit('farmRun') press('Switch to '..P.placeName(other.map))
        local n=P.run() assert(n~=r and n.map==other.map and n.limit==900,n.limit)
        assert(#P.saved().sessions==1,'the first run is kept')
        ''')

    def test_tracking_that_is_off(self):
        card('''
        local on
        F.Compat.tracking=function() return {{index=2,name='Find Minerals',spell=2580,active=on}} end
        F.Compat.track=function(i,set) assert(i==2) on=set end
        begin() assert(asked()=='Find Minerals is off',asked())
        press('Turn it on') assert(on and not asked())
        on=false F.Engine.emit('farmRun') press('Not now') assert(not asked() and P.run().blind)
        ''')

    def test_a_merchant_on_the_way(self):
        card(VISIT + '''
        good(5772,'Pattern: Red Woolen Bag',9000,3)
        local r=begin()
        local function stopAt() r.buy={{npc=7,map=1429,x=0.4,y=0.6,name='Smith',items={5772},qty={2},gain=700}} end
        stopAt() visit(7,{{id=5772,price=400,available=2}})
        assert(asked()=='Worth buying here: 1' and said():find('In stock: 2',1,true),said())
        press('Buy 2 for '..F.Util.tableMoney(800))
        assert(#merchantBought==1 and merchantBought[1][2]==2 and not asked(),'bought, so nothing is left to ask')
        fire('MERCHANT_CLOSED') merchantReceived={} F.Engine.char().positions={} stopAt()
        visit(7,{{id=5772,price=400,available=2,late=true}}) assert(not asked(),'his window is still loading')
        merchantItems={{id=5772,price=9900,available=2}} fire('MERCHANT_UPDATE') run(1)
        assert(asked()=='It does not pay now',asked())
        merchantItems={{id=5772,price=400,available=0}} fire('MERCHANT_UPDATE') run(1)
        assert(asked()=='Sold out. On to the loop.',asked())
        press('OK') assert(not asked())
        ''')

    def test_the_way_to_a_merchant_alone(self):
        card('''
        addItem(5772,'Pattern: Red Woolen Bag',5,'commodity') price(5772,9000,3) ready()
        P.toMerchant({npc=1313,name='Maria Lumere',map=1453,x=0.55,y=0.5,items={5772},qty={1},price={500},gain=8000}) run(1)
        local w=card() assert(w:IsShown() and w.name:GetText()=='Maria Lumere' and w.dist:GetText():find('yd'),w.name:GetText())
        assert(w.crowd:GetText()=='Stormwind City' and not w.row:IsShown(),w.crowd:GetText())
        merchantItems={{id=2770,price=5}} T.merchant=1313 F.Engine.emit('farmRun') assert(asked()=='Not sold here',asked()) press('OK') assert(not asked())
        P.run().buy={} T.homeward(P.run()) run(1)
        assert(w.name:GetText():find('Auction house, ',1,true),w.name:GetText())
        ''')

    def test_the_place_and_the_key_bindings(self):
        card('''
        begin()
        F.Engine.keyFarmCard() assert(not card():IsShown() and F.db.settings.farmPanel==false)
        F.Engine.keyFarmCard() assert(card():IsShown())
        local at=T.trail.at F.Engine.keyFarmSkip() assert(T.trail.at~=at)
        ''')

    def test_it_stands_in_the_lower_right_corner_until_it_is_moved(self):
        card('''
        UIParent.GetWidth=function() return 1600 end UIParent.GetEffectiveScale=function() return 1 end
        UIParent.GetCenter=function() return 800,450 end
        begin()
        local w,to=card()
        local real=w.SetPoint w.SetPoint=function(self,...) to={...} return real(self,...) end
        local function again() to=nil w:Hide() F.Engine.emit('farmRun') return to end
        again() assert(to[1]=='BOTTOMRIGHT' and to[3]=='BOTTOMRIGHT' and to[4]==-12 and to[5]==90,tostring(to[1]))
        -- The bags lie along the bottom and an action bar stands at the side, drawn at half the size of the rest.
        local function bar(name,scale,...)
            local at={...} local f=CreateFrame('Frame',nil,UIParent) _G[name]=f
            f.GetRect=function() return at[1],at[2],at[3],at[4] end f.GetEffectiveScale=function() return scale end f.IsVisible=function() return f.on~=false end
            return f
        end
        bar('BagsBar',1,1300,45,280,60) local side=bar('MultiBarRight',0.5,3100,100,90,1000)
        again() assert(to[4]==-58 and to[5]==113,to[4]..' '..to[5])
        side.on=false again() assert(to[4]==-12 and to[5]==113,'a hidden bar takes no room')
        -- Moved once, it comes back to the same spot: the next run and after a reload.
        w.GetCenter=function() return 300,200 end
        w.scripts.OnDragStart(w) w.scripts.OnDragStop(w)
        again() assert(to[1]=='CENTER' and to[4]==-500 and to[5]==-250,to[4]..' '..to[5])
        UI.common.farmRun.home() assert(to[1]=='BOTTOMRIGHT' and F.db.settings.farmPlace==false)
        BagsBar,MultiBarRight=nil,nil
        ''')

    def test_any_part_of_it_moves_it_until_it_is_locked(self):
        card('''
        begin()
        local w,moves=card(),0
        w.StartMoving=function() moves=moves+1 end
        w.GetCenter=function() return 300,200 end
        UIParent.GetCenter=function() return 500,400 end
        for i,part in ipairs({w,w.grip,w.ask}) do
            part.scripts.OnDragStart(part) assert(moves==i,'part '..i)
            part.scripts.OnDragStop(part)
        end
        local at=F.db.settings.farmPlace assert(at[1]==-200 and at[2]==-200,at[1]..' '..at[2])
        local mouse w.EnableMouse=function(_,on) mouse=on end
        F.db.settings.farmLock=true F.Engine.emit('farmRun')
        w.scripts.OnDragStart(w) assert(moves==3 and mouse==false,'clicks go through a locked card')
        F.db.settings.farmLock=false F.Engine.emit('farmRun') assert(mouse==true)
        ''')

    def test_a_fight_hides_it_while_the_run_goes_on(self):
        card('''
        begin()
        local w,fighting=card(),false
        InCombatLockdown=function() return fighting end
        fire('PLAYER_REGEN_DISABLED') fighting=true F.Engine.emit('farmRun')
        assert(w:IsShown(),'it stays unless the player asks')
        fighting=false fire('PLAYER_REGEN_ENABLED')
        F.db.settings.farmCombat=true
        -- The game tells of the fight a moment before it locks the frames.
        fire('PLAYER_REGEN_DISABLED') assert(not w:IsShown(),'out of the way at once')
        fighting=true F.Engine.emit('farmTick') assert(not w:IsShown() and F.Farm.run(),'the run goes on')
        fighting=false fire('PLAYER_REGEN_ENABLED') assert(w:IsShown(),'and it is back')
        ''')

    def test_the_right_button_passes_through_outside_combat(self):
        card('''
        begin()
        local w,through=card(),{}
        w.through=false w.SetPassThroughButtons=function(_,b) through[#through+1]=b end
        InCombatLockdown=function() return true end F.Engine.emit('farmRun') assert(#through==0,'refused in combat')
        InCombatLockdown=function() return false end F.Engine.emit('farmRun') F.Engine.emit('farmRun')
        assert(#through==1 and through[1]=='RightButton',#through)
        ''')

    def test_a_zone_without_known_places_says_so(self):
        card('''
        F.Static.places.zones[1429].loops=nil F.Static.places.zones[1429].ore=nil
        P.start({map=1429,what=2770}) run(1)
        local w=card()
        assert(w.dist:GetText()=='Explore' and w.rate:GetText()=='0 of 3 stops',w.dist:GetText()..' '..w.rate:GetText())
        assert(w.row.note:find('The loop appears once you have 3 stops',1,true),w.row.note)
        P.here.map=1436 F.Engine.emit('farmRun')
        assert(T.goal().kind=='zone' and w.name:GetText()==P.placeName(1429),'the way to the zone')
        ''')

    def test_without_the_card_a_question_is_said_once(self):
        card('''
        F.db.settings.farmPanel=false
        local said=0 local add=F.Log.add
        F.Log.add=function(kind,text,o) if tostring(text):find('minutes are up') then said=said+1 end return add(kind,text,o) end
        local r=begin(20) r.secs=r.limit
        F.Engine.emit('farmRun') F.Engine.emit('farmRun') assert(said==1,said)
        ''')

    def test_a_run_left_with_the_game_waits(self):
        card('''
        local r=begin() r.paused='left' F.Engine.emit('farmRun')
        assert(asked()=='Paused since you left the game') press('Finish') assert(not P.run())
        ''')



class VisitTests(unittest.TestCase):
    """At the merchant the card and the merchant window speak of the same goods, in the same order, for the same sums."""

    def test_the_card_goes_through_the_list_of_the_window(self):
        card(VISIT + '''
        vinasia()
        local list=F.Merchant.offers() assert(#list==5 and list[1].name=='Padded Bracers')
        local sum=0 for _,o in ipairs(list) do sum=sum+o.profit end
        for i,o in ipairs(list) do
            assert(asked()=='Worth buying here: '..(#list-i+1),asked())
            assert(said():find(o.name,1,true)==1 and said():find('+'..F.Util.tableMoney(math.floor(o.each)),1,true),said())
            assert(rate()==F.Util.tableMoney(sum)..' here',rate()) sum=sum-o.profit
            local row=UI.merchantView.rows[i] -- the window shows three at a time
            assert(not row or row.text:GetText():find(o.name,1,true) and row.buy:GetText()=='Buy '..o.qty)
            press('Skip')
        end
        assert(not asked() and not rate():find('maybe'),'every one was skipped')
        assert(#F.Merchant.offers()==5,'skipping takes nothing off the window')
        ''')

    def test_what_is_bought_in_the_window_leaves_the_card(self):
        card(VISIT + '''
        vinasia()
        UI.merchantView.rows[1].buy:Click()
        assert(#merchantBought==1 and said():find('Thin Cloth Shoes',1,true)==1,said())
        press('Buy 2 for '..F.Util.tableMoney(66)) assert(merchantBought[2][1]==4 and merchantBought[2][2]==2)
        run(1) assert(said():find('Thin Cloth Bracers',1,true)==1 and asked()=='Worth buying here: 3',said())
        for _=1,3 do for _,b in ipairs(card().ask.buttons) do if b:GetText():find('^Buy') then b:Click() break end end run(1) end
        assert(#merchantBought==5 and not asked() and rate()=='','all of it is in the bags')
        ''')

    def test_the_window_lists_what_the_run_came_for(self):
        card(VISIT + '''
        good(5772,'Pattern: Red Woolen Bag',800,0.2) good(6270,'Pattern: Blue Linen Vest',800,0.2)
        local goods={{id=6270,price=400,available=1},{id=5772,price=400,available=1}}
        visit(66,goods) assert(#F.Merchant.offers()==0,'three silver once in five days')
        fire('MERCHANT_CLOSED') P.toMerchant({npc=66,name='Tharynn Bouden',map=1429,x=0.4,y=0.6,items={5772},qty={1},gain=8000})
        visit(66,goods) local list=F.Merchant.offers() assert(#list==1 and list[1].name=='Pattern: Red Woolen Bag' and list[1].qty==1)
        assert(said():find('Pattern: Red Woolen Bag',1,true)==1 and UI.merchantView.rows[1].buy:GetText()=='Buy 1')
        ''')

    def test_a_good_the_client_loads_late_reaches_both(self):
        card(VISIT + '''
        good(3592,'Padded Bracers',9699,0.72) good(2117,'Thin Cloth Shoes',1570,3)
        MerchantFrame=MerchantFrame or CreateFrame('Frame','MerchantFrame') MerchantFrame:Show()
        P.toMerchant({npc=4175,name='Vinasia',map=1457,x=0.6,y=0.72,items={2117},qty={2},gain=2900})
        visit(4175,{{id=2117,price=33},{id=3592,price=1894,late=true}})
        assert(said():find('Thin Cloth Shoes',1,true)==1)
        merchantItems[2].late=nil run(4)
        assert(said():find('Padded Bracers',1,true)==1,said())
        assert(UI.merchantView.rows[1].text:GetText():find('Padded Bracers',1,true),UI.merchantView.rows[1].text:GetText())
        ''')

    def test_gear_to_disenchant_is_in_both(self):
        for look in ('', "F.db.settings.look='classic' "):
            card(VISIT + look + '''
            good(3592,'Padded Bracers',400,2)
            F.Disenchant.canDisenchant=function() return true end F.Disenchant.value=function(id) return id==3592 and 5000 or nil end
            F.AH.kindOf=function() return 'gear' end P.forgetQuotes()
            local quote=P.quote P.quote=function(...) local q=quote(...) q.kind='gear' return q end
            P.toMerchant({npc=66,name='Tharynn Bouden',map=1429,x=0.4,y=0.6,items={3592},qty={5},gain=15000})
            visit(66,{{id=3592,price=1894}})
            local o=F.Merchant.offers()[1] assert(o and o.dust==5000 and o.each==3106 and o.qty==5)
            assert(said()=='Padded Bracers: +'..F.Util.tableMoney(3106)..' each when disenchanted.',said())
            local row=UI.merchantView.rows[1]
            assert(row.prices:GetText():find('Disenchant',1,true) and not row.prices:GetText():find('AH',1,true),row.prices:GetText())
            ''')

    def test_why_there_is_nothing_to_buy(self):
        card(VISIT + '''
        good(5772,'Pattern: Red Woolen Bag',90000,3) good(774,'Malachite',300)
        local function go(item,cost) P.toMerchant({npc=66,name='Tharynn Bouden',map=1429,x=0.4,y=0.6,items={item},qty={1},gain=8000})
            visit(66,{{id=item,price=cost}}) local a,b=asked(),said() T.shopDone() fire('MERCHANT_CLOSED') run(1) P.finish() return a,b end
        money=500 local head,text=go(5772,40000) assert(head=='Not enough gold' and text:find('Pattern: Red Woolen Bag',1,true)==1,head)
        money=5000000 head,text=go(774,100) assert(head=='Too few sales',head)
        ''')


if __name__ == '__main__':
    unittest.main()
