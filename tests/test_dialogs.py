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
            assert(UI.common.ask('FOREVERFLIP_TEST', { title='Sure?', note='It is final.', accept='Go',
                item={ name='Bismuth', detail='5 units' }, onAccept=function() went=true end }))
            local d = StaticPopupDialogs.FOREVERFLIP_TEST
            assert(shown[1]=='FOREVERFLIP_TEST' and shown[2]:find('Sure?',1,true) and shown[2]:find('Bismuth: 5 units',1,true))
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
        assert(w:IsShown() and w.caption:GetText()=='New deal · Bismuth' and w.open:IsEnabled())
        assert(w.gain:GetText():find('Profit',1,true))
        UI.showDealNotice(string.rep('Long Name ', 6), 1500, 'c:10')
        local wide = w.width
        assert(wide > plain, wide)
        UI.showDealNotice(string.rep('Long Name ', 60), 1500, 'c:10')
        assert(w.width >= wide and w.width < 1000, w.width)
        -- The sample of Settings has nothing to open.
        UI.showDealNotice('Sample', 1500)
        assert(w.caption:GetText()=='New deal' and not w.open:IsEnabled())
        F.db.settings.alerts = false
        w:Hide()
        UI.showDealNotice('Bismuth', 1500, 'c:10')
        assert(not w:IsShown())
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
