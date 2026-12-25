"""The Level column of the Buy tab: where the game's own list has it, with the game's own numbers."""

import unittest

from test_addon import run
from test_buy_navigation import BUY

SWORDS = BUY + """
local AH=C_AuctionHouse
local info={[71]=12,[72]=30,[73]=8,[74]=25}
local needs={[71]=7,[72]=25,[73]=3,[74]=0}
local asked={}
for i,name in ipairs({'Axe','Blade','Club','Dirk'}) do addItem(70+i,name,2,'gear') end
C_Item.GetItemInfoInstant=function(id) return id,'Weapon','Axe','INVTYPE_WEAPON',1,2,0 end
AH.GetExtraBrowseInfo=function(key) asked[key.itemID]=(asked[key.itemID] or 0)+1 return info[key.itemID] end
AH.GetItemKeyRequiredLevel=function(key) return needs[key.itemID] end
AH.GetItemKeySampleLink=function(k) return link(k.itemID) end
AH.HasFullBrowseResults=function() return true end
local function row(id,price)
    return {itemKey={itemID=id,itemLevel=30,itemSuffix=0,battlePetSpeciesID=0},minPrice=price,totalQuantity=id-70}
end
local function reply()
    browseShown={row(71,10),row(72,20),row(73,30),row(74,40)}
    fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
    UI.refreshHousePage()
end
-- The rows from the top: name, level and count.
local function shown()
    local rows={}
    for _,w in ipairs(widgets) do
        if rawget(w,'entry') and rawget(w,'cells') and w:IsVisible() then rows[#rows+1]=w end
    end
    local out={}
    for _,r in ipairs(rows) do
        local level=r.cells[4]
        out[#out+1]=r.entry.title..' '..(level:IsShown() and level:GetText() or '-')..' '..r.cells[3]:GetText()
    end
    return table.concat(out,', ')
end
local function heading(text)
    for _,w in ipairs(widgets) do
        if w.kind=='FontString' and w:IsVisible() and (w:GetText() or ''):find('^'..text) and w.parent.scripts.OnClick
            and rawget(w,'parentButton') then return w end
    end
end
"""


class LevelColumnTests(unittest.TestCase):
    def test_it_stands_between_the_name_and_the_count_in_the_games_categories(self):
        run(SWORDS + """
        assert(not heading('LEVEL'),'no column without a category')
        label('Weapons').parent:Click(); settle(); reply()
        assert(heading('LEVEL'))
        assert(shown()=='Axe 7 1, Blade 25 2, Club 3 3, Dirk 1 4',shown())
        assert(rawget(heading('NAME').parentButton,'width')==480 and rawget(heading('LEVEL').parentButton,'width')==110,
            'the name gives the column its room')
        for title,caption in pairs({Armor='LEVEL',Containers='SLOTS',Consumables='LEVEL',Recipes='SKILL'}) do
            label(title).parent:Click(); settle(); UI.refreshHousePage()
            assert(heading(caption),title)
        end
        label('Trade Goods').parent:Click(); settle(); UI.refreshHousePage()
        assert(not heading('LEVEL') and not heading('SKILL') and rawget(heading('NAME').parentButton,'width')==590)
        """)

    def test_it_sorts_and_goes_back_to_the_price_with_the_column(self):
        run(SWORDS + """
        label('Weapons').parent:Click(); settle(); reply()
        heading('LEVEL').parentButton:Click()
        assert(shown()=='Dirk 1 4, Club 3 3, Axe 7 1, Blade 25 2',shown())
        heading('LEVEL').parentButton:Click()
        assert(shown()=='Blade 25 2, Axe 7 1, Club 3 3, Dirk 1 4',shown())
        label('Trade Goods').parent:Click(); settle(); UI.refreshHousePage()
        label('Weapons').parent:Click(); settle(); reply()
        assert(shown()=='Axe 7 1, Blade 25 2, Club 3 3, Dirk 1 4','by price again: '..shown())
        """)

    def test_a_level_the_game_has_not_loaded_arrives_later(self):
        run(SWORDS + """
        local late=info[72]; info[72]=nil
        label('Weapons').parent:Click(); settle(); reply()
        heading('LEVEL').parentButton:Click()
        assert(shown()=='Dirk 1 4, Club 3 3, Axe 7 1, Blade  2','unknown stands last: '..shown())
        info[72]=late
        fire('EXTRA_BROWSE_INFO_RECEIVED',72)
        UI.refreshHousePage()
        assert(shown()=='Dirk 1 4, Club 3 3, Axe 7 1, Blade 25 2',shown())
        local n=asked[71]
        fire('EXTRA_BROWSE_INFO_RECEIVED',999)
        UI.refreshHousePage()
        assert(asked[71]==n,'an answer to the game\\'s own list changes nothing')
        """)

    def test_no_level_is_made_up_while_the_item_is_unknown(self):
        run(SWORDS + """
        local key=row(71,10).itemKey
        local kindOf,itemInfo=A.kindOf,F.Util.itemInfo
        A.kindOf=function() end
        assert(A.browseDetail(71,key)==nil,'gear or not is unknown: the item level is not the answer')
        A.kindOf=kindOf
        assert(A.browseDetail(71,key)==7 and A.browseDetail(74,row(74,10).itemKey)==1)
        F.Util.itemInfo=function() end
        assert(A.browseDetail(71)==nil,'a row of the last scan has no key and waits for the item')
        F.Util.itemInfo=itemInfo
        """)

    def test_retail_shows_the_item_level_and_an_old_client_no_number(self):
        run(SWORDS + """
        A.isRetail=function() return true end
        label('Weapons').parent:Click(); settle(); reply()
        assert(shown()=='Axe 12 1, Blade 30 2, Club 8 3, Dirk 25 4',shown())
        AH.GetExtraBrowseInfo=nil
        assert(A.browseDetail(71)==nil)
        """)


if __name__ == '__main__':
    unittest.main()
