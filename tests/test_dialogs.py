"""The windows over the main one: the question before something final, the auction mail, the launcher,
the deal banner, and the export and import texts."""
import unittest

from test_addon import SETUP, run, runtime
from test_classic_ui import classic, clean

BASE = SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
local function checkErrors()
    assert(not (F.db.errors and F.db.errors[1]), F.db.errors and F.db.errors[1] and F.db.errors[1].message)
end
"""


class ConfirmTests(unittest.TestCase):
    def test_yes_and_no_answer_once_and_close(self):
        run(BASE + """
        local said = {}
        local function ask(extra)
            local q = { title='Cancel this auction?', note='The deposit is lost.', accept='Cancel auction',
                onAccept=function() said[#said+1]='yes' end, onCancel=function() said[#said+1]='no' end }
            for k,v in pairs(extra or {}) do q[k]=v end
            assert(UI.common.ask('FOREVERFLIP_TEST', q))
            return UI.confirmFrame
        end
        local w = ask()
        assert(w:IsShown() and w.which=='FOREVERFLIP_TEST')
        assert(w.heading:GetText()=='Cancel this auction?' and w.note:GetText()=='The deposit is lost.')
        assert(w.accept:GetText()=='Cancel auction' and w.cancel:GetText()=='Cancel')
        w.accept:Click()
        assert(not w:IsShown() and table.concat(said,' ')=='yes')
        ask({ danger=true }).cancel:Click()
        assert(table.concat(said,' ')=='yes no')
        ask().close:Click()
        assert(not w:IsShown() and table.concat(said,' ')=='yes no no')
        checkErrors()
        """)

    def test_a_question_that_must_be_answered_keeps_its_place(self):
        run(BASE + """
        local said = {}
        UI.common.ask('FIRST', { title='First', keep=true, accept='Reload', onAccept=function() said[#said+1]='first' end })
        UI.common.ask('SECOND', { title='Second', accept='Go', onAccept=function() said[#said+1]='second' end })
        local w = UI.confirmFrame
        assert(w.which=='FIRST' and w.heading:GetText()=='First', 'the second waits')
        w.answer(true)
        assert(w:IsShown() and w.which=='SECOND' and w.heading:GetText()=='Second')
        w.answer(true)
        assert(not w:IsShown() and table.concat(said,' ')=='first second')
        checkErrors()
        """)

    def test_the_reload_is_asked_for_while_the_window_still_stands(self):
        # The game forgets the player's click once the window it was made in is hidden, and then
        # refuses the reload ("blocked Reload()").
        run(BASE + """
        local asked = {}
        function ReloadUI()
            local w = UI.confirmFrame
            assert(w:IsShown(), w.which .. ': hidden before the reload')
            asked[#asked+1] = w.which
        end
        UI.common.askReload()
        UI.confirmFrame.accept:Click()
        UI.confirmReset()
        UI.confirmFrame.accept:Click()
        assert(F.resetPending)
        UI.noSavedData()
        UI.confirmFrame.accept:Click()
        assert(not UI.confirmFrame:IsShown())
        local got = table.concat(asked, ' ')
        assert(got == 'FOREVERFLIP_INTERFACE FOREVERFLIP_RESET FOREVERFLIP_NO_DATA', got)
        checkErrors()
        """)

    def test_a_refused_reload_says_what_to_type(self):
        run(BASE + """
        local later = {}
        C_Timer = { After = function(_, fn) later[#later+1] = fn end }
        function ReloadUI() end -- refused: the game raises nothing and the code goes on
        UI.common.askReload()
        later = {}
        UI.confirmFrame.accept:Click()
        assert(not UI.confirmFrame:IsShown())
        for _, fn in ipairs(later) do fn() end
        local last = F.Log.history[#F.Log.history]
        assert(last and last.text == 'The game did not reload. Type /reload in the chat.', last and last.text)
        checkErrors()
        """)

    def test_a_question_asked_by_an_answer_stays_open(self):
        run(BASE + """
        UI.common.ask('FIRST', { title='First', accept='Go', onAccept=function()
            UI.common.ask('SECOND', { title='Second', accept='Go' })
        end })
        local w = UI.confirmFrame
        w.accept:Click()
        assert(w:IsShown() and w.which=='SECOND' and w.heading:GetText()=='Second')
        w.accept:Click()
        assert(not w:IsShown())
        checkErrors()
        """)

    def test_a_link_is_ready_to_copy_and_a_question_can_show_its_item(self):
        run(BASE + """
        UI.common.ask('LINK', { title='Discord', url='https://example.org/x', cancel='Close' })
        local w = UI.confirmFrame
        assert(w.link:IsShown() and w.link:GetText()=='https://example.org/x' and not w.accept:IsShown())
        assert(w.cancel:GetText()=='Close' and not w.item:IsShown())
        UI.common.ask('ITEM', { title='Buy?', accept='Buy', item={ icon=134400, name='Bismuth', detail='5 units', value='12s' } })
        assert(w.item:IsShown() and not w.link:IsShown() and w.item.name:GetText()=='Bismuth')
        assert(w.item.detail:GetText()=='5 units' and w.item.value:GetText()=='12s')
        checkErrors()
        """)

    def test_classic_asks_with_the_games_popup(self):
        lua = classic()
        lua.execute("""
            StaticPopupDialogs = {}
            local shown
            function StaticPopup_Show(which, text) shown = { which, text } end
            local went
            assert(UI.common.ask('FOREVERFLIP_TEST', { title='Sale chance?', note='It is final.', accept='Go',
                item={ name='Bismuth', detail='5 units' }, onAccept=function() went=true end }))
            local d = StaticPopupDialogs.FOREVERFLIP_TEST
            assert(shown[1]=='FOREVERFLIP_TEST' and shown[2]:find('Sale chance?',1,true) and shown[2]:find('Bismuth: 5 units',1,true))
            assert(d.button1=='Go' and d.button2=='Cancel' and not UI.confirmFrame)
            d.OnAccept()
            assert(went)
        """)
        clean(lua)


MAIL = BASE + """
    AUCTION_SOLD_MAIL_SUBJECT = 'Auction successful: %s'
    AUCTION_OUTBID_MAIL_SUBJECT = 'Outbid on %s'
    local function letter(subject, extra)
        local m = { sender='Auction House', subject=subject, money=0 }
        for k,v in pairs(extra or {}) do m[k]=v end
        inbox[#inbox+1] = m
    end
"""


class MailWindowTests(unittest.TestCase):
    def test_an_auction_without_a_buyout_is_won_by_a_bid_of_yours(self):
        run(MAIL + """
        local c = F.Engine.char()
        local function letters(...)
            inbox = {}
            for _, inv in ipairs({ ... }) do
                inv.kind, inv.item, inv.count = 'buyer', 'Green Hat', 1
                letter('Auction won: Green Hat', { items=1, invoice=inv })
            end
            fire('MAIL_INBOX_UPDATE')
            local got = {}
            for i, r in ipairs(F.Mail.list()) do got[i] = r.status end
            return table.concat(got, ' ')
        end
        assert(letters({ bid=500, buyout=900 }, { bid=900, buyout=900 }) == 'won bought')
        c.bids = { [77] = { key='i:30', name='Green Hat', qty=1, amount=500, at=now } }
        assert(letters({ bid=500, buyout=0 }, { bid=700, buyout=0 }) == 'won bought', 'the bid was 500')
        assert(F.Bids.won('Green Hat', true, 500) and not c.bids[77])
        assert(letters({ bid=500, buyout=0 }) == 'won', 'and once its mail is booked')
        c.bidLog[1].outcome = 'lost'
        assert(letters({ bid=500, buyout=0 }) == 'bought')
        """)

    def test_every_letter_says_what_became_of_the_auction(self):
        run(MAIL + """
        letter('Auction successful: Bismuth', { money=500, invoice={ kind='seller', item='Bismuth', bid=600, count=5 } })
        letter('Auction won: Linen Cloth', { items=1, attach={ { 2589, 20 } }, invoice={ kind='buyer', item='Linen Cloth', bid=900, count=20 } })
        letter('Auction expired: Wolf Meat', { items=1, attach={ { 2672, 3 } } })
        letter('Auction cancelled: Copper Bar', { items=1, attach={ { 2840, 10 } } })
        letter('Outbid on Green Hat', { money=1200 })
        local rows = F.Mail.list()
        local got = {}
        for i, r in ipairs(rows) do got[i] = r.status .. ':' .. r.name .. ':' .. tostring(r.qty) .. ':' .. r.gold end
        got = table.concat(got, ' | ')
        assert(got == 'sold:Bismuth:5:500 | bought:Linen Cloth:20:0 | expired:Wolf Meat:3:0'
            .. ' | cancelled:Copper Bar:10:0 | outbid:Green Hat:1:1200', got)
        for _, r in ipairs(rows) do assert(r.icon) end
        """)

    def test_the_window_lists_the_letters_and_comes_back_next_visit(self):
        run(MAIL + """
        for i = 1, 3 do letter('Auction expired: Wolf Meat', { items=1, attach={ { 2672, i } } }) end
        MailFrame:Show()
        fire('MAIL_SHOW')
        fire('MAIL_INBOX_UPDATE')
        local w = UI.mailWindow
        assert(w and w:IsShown() and #w.letters==3)
        assert(w.rows[1]:IsShown() and w.rows[3].qty:GetText()=='3' and not (w.rows[4] and w.rows[4]:IsShown()))
        assert(w.take:GetText()=='Take auction mail (3)' and w.take:IsEnabled())
        w.close:Click()
        assert(not w:IsShown() and UI.mailButton:IsShown(), 'its button stays on the mailbox')
        fire('MAIL_INBOX_UPDATE')
        assert(not w:IsShown(), 'closed for this visit')
        MailFrame:Hide()
        fire('MAIL_CLOSED')
        MailFrame:Show()
        fire('MAIL_SHOW')
        fire('MAIL_INBOX_UPDATE')
        assert(w:IsShown() and not UI.mailButton:IsShown())
        w.take:Click()
        assert(F.Mail.job and w.take:GetText():find('Taking auction mail',1,true) and not w.take:IsEnabled())
        checkErrors()
        """)

    def test_the_window_closes_with_the_mailbox_when_the_game_sends_no_event(self):
        # WoW Forever sends MAIL_SHOW and never MAIL_CLOSED. The client runs OnHide of everything in a
        # window that closes, which the mock's Hide() does not.
        run(MAIL + """
        local function closeMailbox()
            MailFrame:Hide()
            for _, w in ipairs(widgets) do
                if rawget(w, 'parent')==MailFrame and rawget(w, 'shown') and w.scripts.OnHide then
                    w.scripts.OnHide(w)
                end
            end
        end
        for i = 1, 3 do letter('Auction expired: Wolf Meat', { items=1, attach={ { 2672, i } } }) end
        MailFrame:Show()
        fire('MAIL_SHOW')
        fire('MAIL_INBOX_UPDATE')
        local w = UI.mailWindow
        assert(w:IsShown() and F.Mail.open)
        w.take:Click()
        assert(F.Mail.job)
        closeMailbox()
        assert(not w:IsShown(), 'the window stays when the mailbox is gone')
        assert(not F.Mail.open and not F.Mail.job, 'nothing is taken from a closed mailbox')
        fire('MAIL_INBOX_UPDATE')
        assert(not w:IsShown(), 'a late inbox update opens it again')
        fire('MAIL_CLOSED') -- Retail sends it as well
        MailFrame:Show()
        fire('MAIL_SHOW')
        fire('MAIL_INBOX_UPDATE')
        assert(w:IsShown() and F.Mail.open, 'the next visit has it again')
        checkErrors()
        """)

    def test_a_player_can_keep_the_window_from_opening(self):
        # A player asked how to get rid of the windows Forever Flip opens. This one had no switch.
        run(MAIL + """
        assert(F.db.settings.mailWindow == true, 'it opens by default')
        UI.show('settings:display')
        local box
        for _, b in ipairs(UI.settingFrames.display.optionBoxes) do
            if b.setting == 'mailWindow' then box = b end
        end
        assert(box and box:GetChecked(), 'Settings > Interface has the switch')
        local function switch(on)
            box:SetChecked(on)
            box:Click()
            assert(F.db.settings.mailWindow == on)
        end
        switch(false)
        for i = 1, 3 do letter('Auction expired: Wolf Meat', { items=1, attach={ { 2672, i } } }) end
        MailFrame:Show()
        fire('MAIL_SHOW')
        fire('MAIL_INBOX_UPDATE')
        assert(not UI.mailWindow or not UI.mailWindow:IsShown(), 'the window stays away')
        assert(UI.mailButton:IsShown() and UI.mailButton:GetText()=='Take auction mail (3)', 'the button is there at once')
        UI.mailButton:Click()
        assert(F.Mail.job and not UI.mailButton:IsEnabled(), 'and takes the mail')
        fire('MAIL_INBOX_UPDATE')
        assert(not UI.mailWindow or not UI.mailWindow:IsShown(), 'also while it takes them')
        F.Mail.stop()
        switch(true)
        fire('MAIL_INBOX_UPDATE')
        assert(UI.mailWindow:IsShown() and not UI.mailButton:IsShown(), 'switched on again')
        switch(false)
        fire('MAIL_INBOX_UPDATE')
        assert(not UI.mailWindow:IsShown() and UI.mailButton:IsShown(), 'and off with the window open')
        checkErrors()
        """)

    def test_a_mailbox_without_auction_mail_has_no_window(self):
        run(MAIL + """
        inbox[1] = { sender='Friend', subject='Hello', money=5 }
        MailFrame:Show()
        fire('MAIL_SHOW')
        fire('MAIL_INBOX_UPDATE')
        assert(not UI.mailWindow or not UI.mailWindow:IsShown())
        assert(#F.Mail.list()==0)
        """)


class LauncherTests(unittest.TestCase):
    def test_its_switches_are_the_settings_and_the_buttons_lead_on(self):
        run(BASE + """
        UI.showLauncher()
        local w = ForeverFlipLauncher
        assert(w and w:IsShown() and #w.boxes==3)
        local s = F.db.settings
        for i, key in ipairs({ 'tooltipPrices', 'alerts', 'minimapButton' }) do
            local before = w.boxes[i]:GetChecked() and true or false
            assert(before==((s[key] ~= false) and true or false) or key=='minimapButton', key)
            w.boxes[i]:SetChecked(not before)
            w.boxes[i]:Click()
            assert((w.boxes[i]:GetChecked() and true or false) ~= before, key)
        end
        w.discordButton:Click()
        assert(UI.confirmFrame:IsShown() and UI.confirmFrame.link:GetText():find('discord',1,true))
        UI.confirmFrame.answer(false)
        w.githubButton:Click()
        assert(UI.confirmFrame.link:GetText():find('github',1,true))
        UI.confirmFrame.answer(false)
        w.welcome:Click()
        assert(UI.welcomeFrame:IsShown())
        checkErrors()
        """)


class DealNoticeTests(unittest.TestCase):
    def test_a_long_name_widens_the_banner_up_to_a_limit(self):
        lua = runtime(False)
        lua.globals().measureText = True
        lua.execute(BASE + """
        F.db.settings.alerts = true
        UI.showDealNotice('Bismuth', 1500, 'c:10')
        local w = UI.dealNotice
        local plain = w.width
        assert(w:IsShown() and w.caption:GetText()=='Bismuth' and w.open:IsEnabled())
        assert(w.open:GetText()=='Open Buy' and w.gain:GetText():find('+',1,true))
        UI.showDealNotice(string.rep('Long Name ', 6), 1500, 'c:10')
        local wide = w.width
        assert(wide > plain, wide)
        UI.showDealNotice(string.rep('Long Name ', 60), 1500, 'c:10')
        assert(w.width >= wide and w.width < 1000, w.width)
        -- The sample of Settings has nothing to open.
        UI.showDealNotice('Sample', 1500)
        assert(w.caption:GetText()=='Sample' and not w.open:IsEnabled())
        F.db.settings.alerts = false
        w:Hide()
        UI.showDealNotice('Bismuth', 1500, 'c:10')
        assert(not w:IsShown())
        checkErrors()
        """)


    def test_hide_counts_down_and_leaves_the_deal_alone(self):
        run(BASE + """
        local s = F.db.settings
        s.alerts, s.alertDuration = true, 5
        UI.showDealNotice('Bismuth', 1500, 'c:10')
        local w = UI.dealNotice
        local tick = w:GetScript('OnUpdate')
        function w:IsMouseOver() return false end
        assert(w.hide:GetText()=='Hide 5s', w.hide:GetText())
        tick(w, 1.2)
        assert(w.hide:GetText()=='Hide 4s', w.hide:GetText())
        -- The count waits with the notice while the pointer is on it.
        function w:IsMouseOver() return true end
        tick(w, 60)
        assert(w:IsShown() and w.hide:GetText()=='Hide 4s')
        function w:IsMouseOver() return false end
        tick(w, 3)
        assert(w:IsShown() and w.hide:GetText()=='Hide 1s')
        local opened
        UI.openNoticeDeal = function() opened = true return true end
        local ignored = 0
        for _ in pairs(F.db.ignored or {}) do ignored = ignored + 1 end
        w.hide:Click()
        assert(not w:IsShown() and not opened)
        for _ in pairs(F.db.ignored or {}) do ignored = ignored - 1 end
        assert(ignored == 0)
        UI.showDealNotice('Bismuth', 1500, 'c:10')
        assert(w:IsShown() and w.hide:GetText()=='Hide 5s')
        w.open:Click()
        assert(opened and not w:IsShown())
        checkErrors()
        """)


class TextWindowTests(unittest.TestCase):
    def test_export_can_be_copied_and_import_pasted(self):
        run(BASE + """
        UI.showText('My title', 'a,b')
        local w = UI.exportFrame
        assert(w:IsShown() and w.box:GetText()=='a,b' and w.copy:IsShown() and not w.import:IsShown())
        w.copy:Click()
        assert(w.status:GetText()=='Selected. Press Ctrl+C to copy.')
        w.cancel:Click()
        assert(not w:IsShown())
        local got
        UI.showText('My title', '', function(text) got = text; return true end)
        assert(w.import:IsShown() and not w.copy:IsShown() and w.cancel:GetText()=='Cancel')
        w.box:SetText('pasted')
        w.import:Click()
        assert(got=='pasted')
        checkErrors()
        """)


if __name__ == "__main__":
    unittest.main()
