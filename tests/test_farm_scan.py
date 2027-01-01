"""The Farm pages after a full scan: new prices and sales change the rows, and names the game loads late replace the
item numbers (Modules/FarmPlan.lua, Farm.nameOf)."""

import unittest

from test_farm_pages import pages

VEST = '''
F.db.settings.sniper=false F.db.settings.autoVerify=false
addItem(6270,'Pattern: Blue Linen Vest',5,'commodity')
price(6270,5000,4)
function row()
    for _,r in ipairs(UI.farmState.page.rows) do if r.item==6270 then return r end end
end
function scanned(unit,lots)
    auctions={} for i=1,lots or 6 do addAuction(6270,unit+i-1,1) end
    fullScan()
end
'''


class ScanTests(unittest.TestCase):
    def test_a_full_scan_changes_the_merchants_goods(self):
        # The list was worked out again with prices kept from before the scan, and then passed for up to date.
        pages(VEST + '''openPages() open('vendors') run(3)
        local before=row()
        assert(before.ask==4999,before.ask)
        scanned(3001) run(F.FarmPlan.FRESH+2)
        local after=row()
        assert(after.ask==3000,'the price of the scan: '..after.ask)
        assert(after.profit<before.profit and after.parts[1].q.ask==3000)
        assert(shownText(F.Util.tableMoney(3000)),'and the table shows it')''')

    def test_goods_that_stop_paying_leave(self):
        pages(VEST + '''openPages() open('vendors') run(3)
        assert(row())
        scanned(60) run(F.FarmPlan.FRESH+2)
        assert(not row(),'60 copper is less than the merchant asks')''')

    def test_every_farm_page_reads_the_same_scan(self):
        pages(VEST + '''openPages() open('vendors') run(3)
        scanned(3001) run(F.FarmPlan.FRESH+2)
        for _,view in ipairs({'all','vendors'}) do
            open(view)
            for _,r in ipairs(UI.farmState.page.rows) do
                for _,part in ipairs(r.parts or {}) do
                    if part.id==6270 then assert(part.q.ask==3000,view..' '..part.q.ask) end
                end
            end
        end
        assert(F.Farm.quoteID(6270).ask==3000,'the run card too')''')

    def test_new_sales_change_units_a_day(self):
        pages(VEST + '''openPages() open('vendors') run(3)
        local before=row().day
        local h=F.Data.market(F.db,F.Engine.scope()).history['c:6270']
        F.Market.recordSales(h,{[5000]=60},86400,now) F.Engine.changed()
        run(F.FarmPlan.FRESH+2)
        assert(row().day>before,before..' '..row().day)''')

    def test_a_closed_page_works_nothing_out(self):
        pages(VEST + '''openPages() open('vendors') run(3) UI.show('deals') run(10)
        local version=F.FarmPlan.version
        scanned(3001) run(30)
        assert(F.FarmPlan.version==version)
        open('vendors') run(3)
        assert(row().ask==3000)''')


class NameTests(unittest.TestCase):
    LATE = VEST + '''items[6270].cached=false
    openPages() open('vendors') run(2)
    '''

    def test_a_name_that_loads_late_replaces_the_number(self):
        pages(self.LATE + '''assert(row().name=='item:6270' and not shownText('Blue Linen Vest'))
        items[6270].cached=true fire('ITEM_DATA_LOAD_RESULT',6270,true) run(1.5)
        assert(row().name=='Pattern: Blue Linen Vest' and shownText('Blue Linen Vest'),row().name)''')

    def test_it_is_asked_for_before_the_rest_of_a_scan(self):
        pages(VEST + '''items[6270].cached=false
        run(3) requestedItems={}
        for id=900001,901500 do F.AH.requestItem(id) end
        openPages() open('vendors') run(0.3)
        local at
        for i,id in ipairs(requestedItems) do if id==6270 then at=i break end end
        assert(at and at<400,'behind '..tostring(at or #requestedItems)..' others')''')

    def test_an_item_that_turns_out_to_bind_leaves(self):
        # Until the client has read the item nobody knows that it cannot be sold.
        pages(self.LATE + '''assert(row())
        items[6270].cached=true
        local info=F.Compat.itemInfo
        F.Compat.itemInfo=function(id)
            if id==6270 then
                return 'Pattern: Blue Linen Vest',link(id),2,20,20,'','',1,'',134400,5,nil,nil,1
            end
            return info(id)
        end
        fire('ITEM_DATA_LOAD_RESULT',6270,true) run(F.FarmPlan.FRESH+2)
        assert(not row(),'bound goods cannot be sold')''')

    def test_items_nobody_waits_for_make_no_work(self):
        pages(VEST + '''openPages() open('vendors') run(30)
        local version,named=F.FarmPlan.version,F.Farm.named
        for id=900001,900050 do fire('ITEM_DATA_LOAD_RESULT',id,true) end
        fire('ITEM_DATA_LOAD_RESULT',6270,false) run(30)
        assert(F.Farm.named==named and F.FarmPlan.version==version)''')


if __name__ == '__main__':
    unittest.main()
