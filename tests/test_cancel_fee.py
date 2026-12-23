"""A cancel that costs gold names the fee first; the second click pays it."""

import unittest

import test_selling_flow
from test_addon import SETUP, run
from test_classic_ui import classic, clean

OWNED = SETUP + '''
local F=ForeverFlip
local T,UI=F.Trade,F.UI
local fee=80
C_AuctionHouse.GetCancelCost=function() if fee=='wait' then error('not ready') end return fee end
owned={{auctionID=710,itemKey={itemID=30},quantity=1,buyoutAmount=220,status=0,timeLeftSeconds=3600},
    {auctionID=711,itemKey={itemID=30},quantity=1,buyoutAmount=230,status=0,timeLeftSeconds=3600}}
fire('OWNED_AUCTIONS_UPDATED')
local function sent() local call=lastCall('CancelAuction');return call and call[2] end
local function select_(id)
    for _,r in ipairs(UI.auctionTable.rows) do
        local a=rawget(r,'auction');if a and a.auctionID==id then r:Click() end
    end
    UI.refreshAuctions()
end
UI.show('auctions');UI.refreshAuctions();select_(710)
'''

UNDERCUT = test_selling_flow.AntiUndercutTests.PLAN


class CancelFeeTests(unittest.TestCase):
    def test_the_first_click_names_the_fee_and_the_second_pays_it(self):
        run(OWNED + '''assert(UI.cancelAuction:GetText()=='Cancel auction')
        UI.cancelAuction:Click()
        assert(not sent() and F.Engine.message:find(F.Util.money(80),1,true), F.Engine.message)
        assert(UI.cancelAuction:GetText()=='Confirm')
        UI.cancelAuction:Click();assert(not sent(), 'half of a double click pays nothing')
        now=now+1;UI.cancelAuction:Click();assert(sent()==710)
        assert(not T.feeAsked)''')

    def test_a_free_cancel_or_a_client_without_the_call_takes_one_click(self):
        run(OWNED + '''fee=0;UI.cancelAuction:Click();assert(sent()==710)''')
        run(OWNED + '''C_AuctionHouse.GetCancelCost=nil;UI.cancelAuction:Click();assert(sent()==710)''')

    def test_an_unknown_fee_cancels_nothing(self):
        for fee in ("nil", "'wait'", "0/0", "-1"):
            with self.subTest(fee=fee):
                run(OWNED + f'''fee={fee};UI.cancelAuction:Click();now=now+1;UI.cancelAuction:Click()
                assert(not sent() and F.Engine.message=='Auction data unavailable. Try Refresh.', F.Engine.message)''')

    def test_another_auction_fee_or_a_long_wait_asks_again(self):
        run(OWNED + '''UI.cancelAuction:Click();now=now+1
        select_(711);assert(UI.cancelAuction:GetText()=='Cancel auction')
        UI.cancelAuction:Click();assert(not sent(), 'the other auction has its own question')
        now=now+1;fee=90;UI.cancelAuction:Click()
        assert(not sent() and F.Engine.message:find(F.Util.money(90),1,true), 'the fee rose')
        now=now+T.CANCEL_ASK+1;UI.refreshAuctions()
        assert(UI.cancelAuction:GetText()=='Cancel auction')
        UI.cancelAuction:Click();assert(not sent(), 'the question ran out')
        now=now+1;UI.cancelAuction:Click();assert(sent()==711)''')

    def test_answers_to_an_undercut_ask_first(self):
        run(UNDERCUT + '''C_AuctionHouse.GetCancelCost=function() return 80 end
        UI.show('undercuts');UI.undercutTable.rows[1]:Click()
        UI.fightButtons.undercut:Click()
        assert(not lastCall('CancelAuction') and F.Engine.message:find(F.Util.money(80),1,true), F.Engine.message)
        assert(T.rounds('i:30')==0 and #T.fightPlans()==1, 'nothing is counted yet')
        now=now+1;UI.refreshUndercuts();UI.fightButtons.undercut:Click()
        assert(lastCall('CancelAuction')[2]==6 and T.rounds('i:30')==1)''')

    def test_the_cancel_key_and_simple_mode_ask_first(self):
        run(UNDERCUT + '''C_AuctionHouse.GetCancelCost=function() return 80 end
        F.Engine.keyCancel()
        assert(not lastCall('CancelAuction') and F.Engine.message:find(F.Util.money(80),1,true))
        now=now+1;F.Engine.keyCancel();assert(lastCall('CancelAuction')[2]==6)''')

    def test_classic_asks_first(self):
        lua = classic()
        lua.execute(OWNED + '''UI.cancelAuction:Click();assert(not sent())
        UI.refreshAuctions();assert(UI.cancelAuction:GetText()=='Confirm')
        now=now+1;UI.cancelAuction:Click();assert(sent()==710)''')
        clean(lua)


if __name__ == '__main__':
    unittest.main()
