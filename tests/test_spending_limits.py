"""One deal holds back every bid and purchase at the click, also after the gold or the price changed."""

import unittest

from test_addon import SETUP, run
from test_sale_chance import FULL
from test_bids import BIDS
from test_my_bids import BIDS as MINE

CHECKED = '''
local function limit(share, unit) F.Rules.apply(F.db.settings, { spendShare = share }, { spendShare = unit }) end
B.check('i:30');run(0.1);answer()
local o=assert(B.offer('i:30'));assert(o.bid==500)
'''

# Fifteen Linen Cloth at 60c on the player's list, checked and ready to buy.
LISTED = SETUP + '''
local F=ForeverFlip
local D,T,Sh,UI=F.Deals,F.Trade,F.Shopping,F.UI
assert(Sh.add('c:10',90,15,'Linen Cloth'))
F.Rules.apply(F.db.settings,{spendShare=0.8},{spendShare='percent'})
money=1200
D.verify('c:10');run(0.1);answer()
local d=assert(D.forPurchase('c:10','shop'));assert(d.qty==15 and d.cost==900)
'''


class BidLimitTests(unittest.TestCase):
    def test_place_bid_stops_at_one_deal(self):
        for unit, below, at in (("exact", 499, 500), ("percent", 0.1, 0.5)):
            with self.subTest(unit=unit):
                run(BIDS + CHECKED + f'''money=1000
                limit({below},'{unit}')
                local ok,why=B.place('i:30')
                assert(not ok and why=='spend_limit' and not lastCall('PlaceBid'), tostring(why))
                assert(B.offer('i:30'), 'the checked price stays for a changed limit')
                limit({at},'{unit}')
                assert(F.Deals.budget()==500 and B.place('i:30'), 'a price at the limit is allowed')
                assert(lastCall('PlaceBid')[3]==500)''')

    def test_a_limit_off_lets_the_bid_through(self):
        run(BIDS + CHECKED + '''money=500
        limit(F.Market.NO_LIMIT,'percent')
        assert(F.Deals.budget()==500 and B.place('i:30'))''')

    def test_the_gold_at_the_click_counts_not_the_gold_at_the_check(self):
        run(BIDS + CHECKED + '''money=1000
        limit(0.6,'percent')
        money=700
        local ok,why=B.place('i:30')
        assert(not ok and why=='spend_limit', tostring(why))''')

    def test_answers_to_an_outbid_stop_at_one_deal(self):
        for how, button, price in (("rebid", "myBidAgain", 700), ("buyout", "myBidBuyout", 900)):
            for unit in ("exact", "percent"):
                with self.subTest(how=how, unit=unit):
                    run(MINE + f'''money=10000
                    local unit,price='{unit}',{price}
                    local function limit(copper)
                        F.Rules.apply(F.db.settings,{{spendShare=unit=='exact' and copper or copper/10000}},{{spendShare=unit}})
                    end
                    limit(price-1)
                    live(700,650,'Player-2',900,3)
                    UI.show('mybids');UI.refresh()
                    UI.myBidTable.rows[1]:Click();UI.refresh()
                    assert(not UI.{button}:IsEnabled(), 'over the limit')
                    assert(UI.myBidText:GetText():find('over your spending limits',1,true), UI.myBidText:GetText())
                    local ok,why=B.answer(77,'{how}')
                    assert(not ok and why=='spend_limit' and not lastCall('PlaceBid'), tostring(why))
                    limit(price);UI.refresh()
                    assert(UI.{button}:IsEnabled(), 'at the limit')
                    UI.{button}:Click()
                    assert(lastCall('PlaceBid')[3]==price)''')

    def test_the_advice_names_the_limit(self):
        run(MINE + '''
        F.Rules.apply(F.db.settings,{spendShare=600},{spendShare='exact'})
        live(700,650,'Player-2')
        assert(row().advice=='spend_limit' and row().overLimit==700, tostring(row().advice))
        F.Rules.apply(F.db.settings,{spendShare=700},{spendShare='exact'})
        assert(row().advice=='rebid' and not row().overLimit)''')


class PurchaseLimitTests(unittest.TestCase):
    def test_confirm_takes_the_share_of_the_gold_left(self):
        run(LISTED + '''assert(T.buy('c:10','shop'))
        T.onQuote(60,900);assert(T.op.state=='quoted')
        money=1000 -- One deal is 8s now
        local ok,why=T.confirm()
        assert(not ok and why=='spend_limit' and not T.op, tostring(why))
        assert(not lastCall('ConfirmCommoditiesPurchase'))''')

    def test_a_click_on_an_older_check_reads_the_lot_again(self):
        run(LISTED + '''money=1000
        local ok,why=T.buy('c:10','shop')
        assert(not ok and why=='spend_limit' and not lastCall('StartCommoditiesPurchase'), tostring(why))
        assert(D.pending('c:10'))
        for _=1,30 do run(0.1);if D.search then break end end
        answer()
        local fresh=D.forPurchase('c:10','shop')
        assert(fresh.qty==13 and fresh.cost==780, fresh.qty)
        assert(T.buy('c:10','shop'))''')

    def test_enough_gold_still_confirms(self):
        run(LISTED + '''assert(T.buy('c:10','shop'))
        T.onQuote(60,900);money=1125 -- exactly 9s
        assert(D.budget()==900 and T.confirm() and lastCall('ConfirmCommoditiesPurchase'))''')


class LateQuoteTests(unittest.TestCase):
    def test_a_later_lower_price_is_shown_and_asked_again(self):
        run(LISTED + '''assert(T.buy('c:10','shop'))
        T.onQuote(60,900);now=now+5
        T.onQuote(50,750)
        assert(T.op.state=='quoted' and T.op.cost==750 and T.confirmTooSoon())
        T.onQuote(60,900)
        assert(T.op.state=='quoted' and T.op.cost==900, 'up to the price of the check')''')

    def test_a_later_higher_price_or_none_ends_the_quote(self):
        for event in ("T.onQuote(65,975)", "T.onQuoteFailed()"):
            with self.subTest(event=event):
                run(LISTED + f'''assert(T.buy('c:10','shop'))
                T.onQuote(60,900);{event}
                assert(not T.op and F.Engine.message=='price_changed')
                assert(not T.confirm() and not lastCall('ConfirmCommoditiesPurchase'))''')

    def test_a_sent_purchase_is_left_alone(self):
        run(LISTED + '''assert(T.buy('c:10','shop'))
        T.onQuote(60,900);assert(T.confirm())
        T.onQuote(65,975);T.onQuoteFailed()
        assert(T.op and T.op.state=='awaiting' and T.op.cost==900)''')


class PurchaseRecheckTests(unittest.TestCase):
    """What the limits allow is asked again at the click: the gold and the stock may have changed since the check."""

    def test_the_share_of_an_item_follows_the_gold(self):
        for step in ('buy', 'confirm'):
            for wallet, allowed in ((400000, True), (300000, False)):
                with self.subTest(step=step, wallet=wallet):
                    run(FULL + f'''local T = F.Trade
                    F.Rules.apply(s, {{ itemShare = .3, spendShare = .8 }}, {{ itemShare = 'percent', spendShare = 'percent' }})
                    money = 1000000
                    D.verify(key); run(0.1); answer()
                    assert(D.forPurchase(key, 'flip').cost == 120000)
                    if '{step}' == 'buy' then money = {wallet} end
                    local ok, why = T.buy(key, 'flip')
                    if ok then
                        fire('COMMODITY_PRICE_UPDATED', 1000, 120000)
                        money = {wallet}; now = now + 1
                        ok, why = T.confirm()
                    end
                    assert((ok and true or false) == {str(allowed).lower()}, tostring(why))
                    assert((lastCall('ConfirmCommoditiesPurchase') ~= nil) == {str(allowed).lower()})''')

    def test_stock_that_came_between_the_quote_and_the_click_counts(self):
        for extra, allowed in ((30000, True), (30001, False)):
            with self.subTest(extra=extra):
                run(FULL + f'''local T = F.Trade
                F.Rules.apply(s, {{ itemShare = 150000, spendShare = .8 }}, {{ itemShare = 'exact', spendShare = 'percent' }})
                money = 1000000
                D.verify(key); run(0.1); answer()
                assert(T.buy(key, 'flip')); fire('COMMODITY_PRICE_UPDATED', 1000, 120000)
                F.Data.addPosition(F.Engine.char(), key, 'Linen Cloth', 10, {extra}, 'flip', nil, now)
                now = now + 1; T.confirm()
                assert((lastCall('ConfirmCommoditiesPurchase') ~= nil) == {str(allowed).lower()})''')


class VisitTests(unittest.TestCase):
    UNANSWERED = LISTED + '''
    local E, c = F.Engine, F.Engine.char()
    F.Rules.apply(F.db.settings, { spendLimit = 0.1 }, { spendLimit = 'exact' }) -- in gold: 1000 copper
    money = 100000
    assert(T.buy('c:10', 'shop')); fire('COMMODITY_PRICE_UPDATED', 60, 900); now = now + 1
    assert(T.confirm())
    run(32)
    assert(#c.unknown == 1)
    '''

    def test_a_purchase_without_an_answer_counts_for_the_visit(self):
        run(self.UNANSWERED + '''assert(E.spent == 900, tostring(E.spent))
        assert(T.overLimit(101) and not T.overLimit(100))
        T.settle(1, true)
        assert(E.spent == 900, 'counted once')''')

    def test_not_bought_gives_the_money_back_to_the_same_visit(self):
        run(self.UNANSWERED + '''T.settle(1, false)
        assert(E.spent == 0 and not T.overLimit(1000))''')

    def test_a_later_visit_is_not_charged_or_credited(self):
        for bought in ('true', 'false'):
            with self.subTest(bought=bought):
                run(self.UNANSWERED + f'''fire('AUCTION_HOUSE_CLOSED'); now = now + 60; fire('AUCTION_HOUSE_SHOW')
                assert(E.spent == 0)
                E.spent = 50
                T.settle(1, {bought})
                assert(E.spent == 50, tostring(E.spent))''')

    def test_an_outbid_bid_of_an_earlier_visit_gives_nothing_back(self):
        run(BIDS + CHECKED + '''money = 10000
        assert(B.place('i:30') and F.Engine.spent == 500)
        fire('AUCTION_HOUSE_CLOSED'); now = now + 60; fire('AUCTION_HOUSE_SHOW')
        F.Engine.spent = 9000
        assert(B.outbid('Linen Bag'))
        assert(F.Engine.spent == 9000, tostring(F.Engine.spent))''')


class QuoteTests(unittest.TestCase):
    def test_a_raised_quote_waits_until_it_was_shown(self):
        run(LISTED + '''money = 100000
        assert(T.buy('c:10', 'shop'))
        fire('COMMODITY_PRICE_UPDATED', 50, 750); now = now + 1
        fire('COMMODITY_PRICE_UPDATED', 60, 900)
        local ok, why = T.confirm()
        assert(not ok and why == 'quote_ready' and not lastCall('ConfirmCommoditiesPurchase'), tostring(why))
        now = now + 1
        assert(T.confirm() and lastCall('ConfirmCommoditiesPurchase'))''')


if __name__ == '__main__':
    unittest.main()
