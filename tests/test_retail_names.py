"""Item names as Retail hands them out: empty brackets while an item is not loaded, and the icon of the crafting quality
(its tier) inside the name. Both were seen in the game and in a saved file of 30 December 2026: the Buy page listed gear
without names, showed no tier, and crafted gear was saved under a key with the icon in it."""

import unittest

from test_addon import run
from test_buy_navigation import BUY

TIER5 = "|A:Professions-ChatIcon-Quality-Tier5:17:15::1|a"
RETAIL = r"""
GetBuildInfo=function() return '12.1.7','71586','Dec 1 2026',120107 end
local asked=0
CreateAtlasMarkup=function(atlas,h,w,x,y) return '|A:'..atlas..':'..h..':'..w..':'..x..':'..y..'|a' end
local tiers={[71]=2,[72]=3}
C_TradeSkillUI=C_TradeSkillUI or {}
C_TradeSkillUI.GetItemReagentQualityInfo=function(item)
    asked=asked+1
    local n=tiers[item]
    return n and {quality=n,iconChat='Professions-ChatIcon-Quality-Tier'..n}
end
C_TradeSkillUI.GetItemCraftedQualityInfo=function(item)
    asked=asked+1
    if type(item)=='string' and item:find('item:80',1,true) then
        return {quality=5,iconChat='Professions-ChatIcon-Quality-Tier5'}
    end
end
"""
GEAR = BUY + RETAIL + r"""
addItem(71,'Algari Mana Oil',2,'commodity'); addItem(72,'Algari Mana Oil',2,'commodity')
addItem(73,'Oil Can',2,'commodity')
addItem(80,'Oiled Spaulders',2,'gear'); addItem(81,'Oilskin Vest',2,'gear')
local samples={[80]=link(80,'Oiled Spaulders |A:Professions-ChatIcon-Quality-Tier5:17:15::1|a'),[81]=link(81,'')}
C_AuctionHouse.GetItemKeySampleLink=function(k) return samples[k.itemID] end
C_AuctionHouse.HasFullBrowseResults=function() return true end
local function result(id,level,price)
    return {itemKey={itemID=id,itemLevel=level or 0,itemSuffix=0,battlePetSpeciesID=0},minPrice=price,totalQuantity=3}
end
local function shown()
    input:SetText('oil'); search:Click()
    browseShown={result(71,0,100),result(72,0,200),result(73,0,300),result(80,639,400),result(81,610,500)}
    fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED'); UI.refreshHousePage()
    local rows={}
    for _,w in ipairs(widgets) do
        local e=w:IsVisible() and w.entry
        if type(e)=='table' and e.itemKey then rows[e.id]=e end
    end
    return rows
end
"""


class BuyTests(unittest.TestCase):
    def test_gear_the_game_has_not_loaded_is_named(self):
        run(GEAR + """local rows=shown()
        assert(rows[81].title=='Oilskin Vest (610)',rows[81].title)
        assert(visible('Oilskin Vest (610)','FontString'))""")

    def test_the_tier_stands_after_the_name(self):
        run(GEAR + """local rows=shown()
        local two,three=rows[71].title,rows[72].title
        assert(two=='Algari Mana Oil |A:Professions-ChatIcon-Quality-Tier2:17:15:1:0|a',two)
        assert(three=='Algari Mana Oil |A:Professions-ChatIcon-Quality-Tier3:17:15:1:0|a',three)
        assert(rows[73].title=='Oil Can',rows[73].title)
        assert(rows[80].title=='Oiled Spaulders (639) |A:Professions-ChatIcon-Quality-Tier5:17:15:1:0|a',rows[80].title)
        label(three).parent:Click()
        assert(visible(three,'FontString'),'the open item too')""")

    def test_the_level_is_not_written_twice(self):
        # Weapons and armor have a Level column of their own.
        run(GEAR + """A.DETAILS={}
        setmetatable(A.DETAILS,{__index=function() return 'Level' end})
        assert(shown()[81].title=='Oilskin Vest',shown()[81].title)""")

    def test_a_caged_pet_has_the_name_of_its_species(self):
        run(GEAR + """addItem(82800,'Pet Cage',2,'item')
        local info=C_AuctionHouse.GetItemKeyInfo
        C_AuctionHouse.GetItemKeyInfo=function(k)
            local d=info(k)
            if d and k.battlePetSpeciesID==39 then d.itemName='Mechanical Squirrel' end
            return d
        end
        local pet=result(82800,0,700); pet.itemKey.battlePetSpeciesID=39
        local key,_,title=A.browseIdentity({id=82800,itemKey=pet.itemKey})
        assert(key=='i:82800:p39' and title=='Mechanical Squirrel',tostring(title))""")

    def test_forever_has_no_tiers_to_ask_for(self):
        run(BUY + RETAIL + """GetBuildInfo=function() return '1.60.1','70938','Nov 1 2026',16001 end
        addItem(71,'Algari Mana Oil',2,'commodity'); addAuction(71,100,3)
        input:SetText('oil'); search:Click(); browseAnswer()
        assert(visible('Algari Mana Oil','FontString') and asked==0)""")


class KeyTests(unittest.TestCase):
    def test_the_icon_is_no_part_of_the_name_or_the_key(self):
        run(RETAIL + f"""local F=ForeverFlip;local U=F.Util
        addItem(80,'Oiled Spaulders',2,'gear')
        local crafted=link(80,'Oiled Spaulders {TIER5}')
        assert(U.linkName(crafted)=='Oiled Spaulders',U.linkName(crafted))
        assert(U.linkTitle(crafted)=='Oiled Spaulders {TIER5}')
        assert(U.linkName(link(80,''))==nil and U.linkTitle(link(80,''))==nil)
        F.AH.kindOf=function() return 'gear' end
        assert(F.AH.keyFor(80,crafted)==F.AH.keyFor(80,link(80)),F.AH.keyFor(80,crafted))""")

    def test_what_was_saved_with_the_icon_moves_to_the_plain_key(self):
        run(f"""local F=ForeverFlip;local D=F.Data
        local old='g:245751:medallion {TIER5.lower()}'
        local char=F.Engine.char()
        char.positions[old]={{qty=2,cost=900,name='Medallion'}}
        char.positions['g:20:sword']={{qty=1,cost=5}}
        F.db.hiddenSell={{[old]='Medallion'}}
        F.db.shopping={{[old]={{max=5}}}}
        char.journal[1]={{at=now,kind='buy',key=old,qty=2,amount=900}}
        local market=D.market(F.db,F.Engine.scope())
        market.history[old]={{scan={{at=now,market=500}}}}
        F.db.plainKeys=nil
        D.adoptEndings(F.db)
        local new='g:245751:medallion'
        assert(char.positions[new].cost==900 and not char.positions[old])
        assert(char.positions['g:20:sword'].cost==5)
        assert(F.db.hiddenSell[new]=='Medallion' and F.db.shopping[new].max==5)
        assert(char.journal[1].key==new and market.history[new].scan.market==500)
        assert(not F.db.hiddenSell[old] and not market.history[old])""")


class SellTests(unittest.TestCase):
    def test_the_tier_is_shown_once_after_a_name_that_has_it(self):
        run(RETAIL + f"""local F=ForeverFlip;local UI=F.UI
        addItem(71,'Algari Mana Oil',2,'commodity')
        local bag=link(71,'Algari Mana Oil {TIER5}')
        assert(UI.common.house.name({{id=71,link=bag}})=='Algari Mana Oil |A:Professions-ChatIcon-Quality-Tier2:17:15:1:0|a')
        C_TradeSkillUI.GetItemReagentQualityInfo=function() error('restricted') end
        C_TradeSkillUI.GetItemCraftedQualityInfo=nil
        assert(UI.common.house.name({{id=71,link=bag}})=='Algari Mana Oil {TIER5}','the link still says it')""")


if __name__ == '__main__':
    unittest.main()
