"""The merchant window's Keep: a player asked that Sell to vendor leave the skinning knife and the
bandages alone. Keep on a row of Sell to this merchant hides the item (the list Hide on My items
uses), and Kept (N) shows the kept items in the bags, each with Return to sale."""

import unittest

from test_merchant_sell_line import BASE
from test_addon import run


class MerchantKeepTests(unittest.TestCase):
    def test_keep_takes_an_item_off_the_sale_and_return_puts_it_back(self):
        run(BASE + r'''
        local UI = F.UI
        local bags = {
            { bag = 0, slot = 1, key = '7005', id = 7005, count = 1, link = 'item:7005', loc = {} },
            { bag = 0, slot = 2, key = '1251', id = 1251, count = 5, link = 'item:1251', loc = {} },
        }
        AH.merchantItems = function() return bags end
        AH.vendorPrice = function() return 10 end
        T.vendorSellList = function()
            local out = {}
            for _, b in ipairs(bags) do
                if not T.hidden(b.key) then
                    out[#out + 1] = { bag = b.bag, slot = b.slot, key = b.key, id = b.id, count = b.count,
                        link = b.link, price = 10 * b.count }
                end
            end
            return out
        end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        UI.merchantWin.page('codex')
        local view = UI.merchantView
        assert(view.sellRows[1]:IsShown() and view.sellRows[2]:IsShown())
        assert(view.keptToggle:GetText() == 'Kept (0)', 'nothing kept yet')
        view.sellRows[1].keep:Click()
        assert(T.hidden('7005') and not T.hidden('1251'), 'the knife is kept')
        assert(view.sellRows[1].key == '1251' and not view.sellRows[2]:IsShown())
        assert(UI.merchantButton.fullSale:find('(1)', 1, true), UI.merchantButton.fullSale)
        assert(view.keptToggle:IsShown() and view.keptToggle:GetText():find('1', 1, true))
        view.keptToggle:Click()
        assert(view.keptMode and view.sellRows[1].key == '7005' and not view.sellRows[2]:IsShown())
        assert(view.sellAll:IsEnabled() and UI.merchantButton.fullSale:find('(1)', 1, true), 'Sell all still sells the sale list')
        view.sellRows[1].keep:Click()
        assert(not T.hidden('7005'), 'Return to sale')
        view.keptToggle:Click()
        assert(not view.keptMode and view.sellRows[2]:IsShown())''')


if __name__ == "__main__":
    unittest.main()
