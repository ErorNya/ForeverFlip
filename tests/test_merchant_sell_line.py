"""An item the item data prices but whose game tooltip has no sell price is bought by no merchant
(seen in game: Blinding Powder 125 and no line, Linen Cloth 13 in both)."""

import unittest

from test_addon import run

BASE = '''local F=ForeverFlip;local T,AH=F.Trade,F.AH
F.db.settings.vendorMargin=0
addItem(2930,'Instant Poison',28,'commodity')
addItem(2589,'Linen Cloth',13,'commodity')
asked=0
local lines={[2589]={{leftText='Linen Cloth'},{type=11,price=13}},[2930]={{leftText='Instant Poison'}}}
C_TooltipInfo={GetItemByID=function(id) asked=asked+1;return {lines=lines[id] or {}} end}
'''


class SellLineTests(unittest.TestCase):
    def test_scale_change_keeps_the_open_page_without_reloading_merchant_data(self):
        run(BASE + '''
        local UI=F.UI
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local win=UI.merchantWin
        win.page('codex')
        local function unexpected() error('merchant data reloaded on scale change') end
        F.Compat.merchantCount, F.Compat.buybackCount=unexpected, unexpected
        F.Trade.vendorSellList, F.Merchant.offers=unexpected, unexpected
        for _=1,3 do
            if win.frame.ffScaleChanged then win.frame.ffScaleChanged() end
            UI.applyUIScale()
            assert(win.view=='codex' and win.frame:IsShown())
        end
        ''')

    def test_merchant_pages_use_the_available_rows_and_keep_real_indices(self):
        run(BASE + r'''
        local UI=F.UI
        local n, back=14, 11
        local item={name='Fine Thread', price=10, available=-1, stack=1, usable=true}
        F.Compat.merchantCount=function() return n end
        F.Compat.merchantGoods=function() return item end
        F.Compat.buybackCount=function() return back end
        F.Compat.buybackGoods=function() return item end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local win=UI.merchantWin
        local rows=win.goods
        assert(rows[10].goods==10 and win.buyback[11].buyback==11 and win.pageText:GetText()=='1 / 2')
        assert(not win.prev:IsEnabled() and win.next:IsEnabled())
        win.next:Click()
        assert(rows[1].goods==11 and rows[4].goods==14 and not rows[5]:IsShown() and not win.next:IsEnabled())
        win.prev:Click()
        assert(rows[10].goods==10)
        for i=1,12 do
            n,back=math.min(i,10),i
            UI.merchant(true)
            for _,lst in ipairs({rows, win.buyback}) do
                local goods=lst==rows
                local count=goods and n or back
                for j,r in ipairs(lst) do
                    assert(r:IsShown()==(j<=count))
                    if j<=count then assert((goods and r.goods or r.buyback)==j) end
                end
            end
        end
        ''')

    def test_the_line_under_a_name_holds_stock_and_currency_and_follows_a_restock(self):
        run(BASE + '''
        local UI = F.UI
        local name = "Shredder Operating Manual - Page 16"
        local item = { name=name, price=2467890, extended=true, available=12, stack=1, usable=true }
        F.Compat.merchantCount = function() return 10 end
        F.Compat.merchantGoods = function() return item end
        F.Compat.buybackCount = function() return 12 end
        F.Compat.buybackGoods = function() return item end
        MerchantFrame:Show()
        fire("MERCHANT_SHOW")
        local win = UI.merchantWin
        local row, back = win.goods[1], win.buyback[12]
        assert(row.name:GetText() == name and back.name:GetText() == name, 'the whole name')
        assert(row.info:GetText():find("12 left", 1, true) and row.info:GetText():find("special currency", 1, true))
        item.name, item.extended, item.available = "Thread", false, 0
        UI.merchant(true)
        assert(row.name:GetText() == "Thread" and row.info:GetText():find("0 left", 1, true), row.info:GetText())
        assert(not row.info:GetText():find("special currency", 1, true))
        assert(not row.buy:IsEnabled())
        ''')

    def test_no_price_in_the_tooltip_means_no_vendor_sale(self):
        run(BASE + '''assert(AH.vendorPrice(2589)==13)
        local price,how=AH.vendorPrice(2930,true)
        assert(price==nil and how=='seen',tostring(price))
        assert(AH.refusedByMerchant({itemID=2930}) and not AH.refusedByMerchant({itemID=2589}))
        putBag(0,1,2930,5);MerchantFrame:Show()
        T.vendorSellList()
        assert(T.vendorRefusedCount==1,'the merchant tab says why')''')

    def test_not_believed_before_the_client_has_shown_a_price_line(self):
        run(BASE + '''assert(AH.vendorPrice(2930)==28,'maybe this client never shows one')
        AH.vendorPrice(2589)
        assert(AH.vendorPrice(2930)==nil)''')

    def test_a_price_a_merchant_paid_wins(self):
        run(BASE + '''AH.vendorPrice(2589)
        F.db.vendorSeen=F.db.vendorSeen or {}
        F.db.vendorSeen[2930]={p=28,t=now,c=28}
        assert(AH.vendorPrice(2930)==28)''')

    def test_the_tooltip_is_not_asked_over_and_over(self):
        run(BASE + '''for _=1,20 do AH.vendorPrice(2589);AH.vendorPrice(2930) end
        assert(asked<=2,asked)''')

    def test_a_client_without_tooltip_data_changes_nothing(self):
        run(BASE + '''C_TooltipInfo=nil
        assert(AH.vendorPrice(2930)==28)''')

    def test_a_closed_lockbox_is_not_sold_unless_it_was_bought_for_that(self):
        run(BASE + r'''
        LOCKED = 'Locked'
        addItem(4632, 'Ornate Bronze Lockbox', 50, 'item'); addItem(5523, 'Small Barnacled Clam', 14, 'item')
        lines[4632] = { { leftText = 'Ornate Bronze Lockbox' }, { leftText = 'Locked' }, { type = 11, price = 50 } }
        lines[5523] = { { leftText = 'Small Barnacled Clam' }, { type = 11, price = 14 } }
        local rows = {}
        for slot, id in ipairs({ 2589, 4632, 5523 }) do
            rows[slot] = { bag = 0, slot = slot, id = id, key = AH.keyFor(id) or 'i:' .. id, kind = 'item', count = 1,
                link = link(id), loc = {}, quality = 1, hasLoot = id == 5523 }
        end
        AH.merchantItems = function() return rows end
        T.sellWay = function() return 'vendor' end
        local function ids()
            local out = {}
            for _, s in ipairs(T.vendorSellList()) do out[#out + 1] = s.id end
            table.sort(out)
            return table.concat(out, ' ')
        end
        assert(ids() == '2589', 'a box and a clam may hold more: ' .. ids())
        F.db.routeChoice = { [rows[3].key] = 'vendor' }
        assert(ids() == '2589 5523', 'the player sends the clam to a merchant: ' .. ids())
        F.Engine.char().positions[rows[2].key] = { qty = 1, cost = 20, mode = 'vendor' }
        assert(ids() == '2589 4632 5523', 'a box bought to sell to a merchant: ' .. ids())''')


if __name__ == '__main__':
    unittest.main()
