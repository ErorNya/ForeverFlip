"""The welcome window: the setup of the first opening, the notes after an update, the clickable deal banner."""
import re
import unittest

from test_addon import ADDON, SETUP, run


class WelcomeTests(unittest.TestCase):
    def test_the_newest_notes_belong_to_this_version(self):
        changes = (ADDON / "Data" / "Changes.lua").read_text(encoding="utf-8")
        util = (ADDON / "Core" / "Util.lua").read_text(encoding="utf-8")
        newest = re.search(r'version = "([^"]+)"', changes).group(1)
        self.assertEqual(newest, re.search(r'F\.version = "([^"]+)"', util).group(1))

    def test_an_update_opens_once_on_whats_new(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        fire('AUCTION_HOUSE_CLOSED')
        F.db.seenVersion = '3.4.0'
        fire('AUCTION_HOUSE_SHOW')
        local w = UI.welcomeFrame
        assert(w and w:IsShown() and w.step == 1, 'the notes open after an update')
        local name = F.Util.brand(F.version)
        assert(w.noteLines[1]:GetText():find(name, 1, true), w.noteLines[1]:GetText())
        assert(w.news:IsShown() and w.news.line:GetText():find(name, 1, true), w.news.line:GetText())
        w.newsButton:Click()
        assert(w.notes:IsShown() and not w.pages[1]:IsShown(), 'all of them, over the first step')
        w.notesBack:Click()
        assert(not w.notes:IsShown() and w.pages[1]:IsShown())
        w.skip:Click()
        assert(not w:IsShown() and F.db.seenVersion == F.version)
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_SHOW')
        assert(not w:IsShown(), 'once')""")

    def test_after_an_update_only_the_setup_shows_until_it_is_done(self):
        for simple, start in ((True, "codex"), (False, "buy"), (False, "codex")):
            with self.subTest(simple=simple, start=start):
                run(SETUP + f"""local F, UI = ForeverFlip, ForeverFlip.UI
                fire('AUCTION_HOUSE_CLOSED')
                local s = F.db.settings
                F.db.seenVersion, s.openSimple, s.startTab = '3.4.0', {str(simple).lower()}, '{start}'
                fire('AUCTION_HOUSE_SHOW')
                local w = UI.welcomeFrame
                assert(w:IsShown() and w.mode == 'update')
                assert(not UI.win.frame:IsShown() and not (UI.simple and UI.simple:IsShown()), 'the setup alone')
                fire('AUCTION_HOUSE_CLOSED')
                assert(not w:IsShown() and F.db.seenVersion == '3.4.0', 'cut short: it comes again')
                fire('AUCTION_HOUSE_SHOW')
                assert(w:IsShown() and not UI.win.frame:IsShown())
                w.go(5)
                w.nextButton:Click()
                assert(not w:IsShown() and F.db.seenVersion == F.version)
                assert(UI.win.frame:IsShown(), 'then the window')
                assert((UI.simple and UI.simple:IsShown() or false) == {str(simple).lower()}, 'as the player starts it')
                assert(UI.win.view == '{"buy" if simple or start == "buy" else "codex"}', UI.win.view)""")

    def test_keeping_the_settings_after_an_update_is_a_button_like_the_others(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        F.db.seenVersion = '3.4.0'
        UI.showWelcome('update')
        local w = UI.welcomeFrame
        assert(w.skip:GetText() == 'Keep previous settings', w.skip:GetText())
        assert(w.skip.ffVariant == 'plain' and w.back.ffVariant == 'plain' and w.nextButton.ffVariant == 'primary')
        assert(w.skip:GetHeight() == w.nextButton:GetHeight())
        w.skip:Click()
        assert(not w:IsShown())
        UI.showWelcome()
        assert(w.skip:GetText() == 'Cancel', w.skip:GetText())""")

    def test_the_welcome_step_offers_discord_and_github(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        local shown
        UI.common.showLink = function(which) shown = which end
        F.db.seenVersion = '3.4.0'
        UI.showWelcome('update')
        local w = UI.welcomeFrame
        assert(w.discordButton:IsVisible() and w.githubButton:IsVisible(), 'beside the notes')
        w.discordButton:Click()
        assert(shown == 'discord')
        w.githubButton:Click()
        assert(shown == 'github')""")

    def test_hide_after_updates_survives_reload_and_manual_opening_can_restore_notices(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        F.db.seenVersion = '3.4.0'
        UI.auctionHouseShown()
        local w = UI.welcomeFrame
        local box = w.hideAfterUpdate
        assert(box:IsVisible() and not box:GetChecked())
        box:Click()
        assert(box:GetChecked() and F.db.hideWelcomeAfterUpdate and w:IsShown())
        w.close:Click()
        fire('AUCTION_HOUSE_CLOSED')
        F.db = F.Data.open(F.Util.copy(F.db))
        for i, workspace in ipairs({'codex', 'buy', 'simple'}) do
            F.version = '3.6.'..i
            F.db.settings.openSimple = workspace == 'simple'
            F.db.settings.startTab = workspace == 'buy' and 'buy' or 'codex'
            fire('AUCTION_HOUSE_SHOW')
            assert(not w:IsShown() and F.db.seenVersion ~= F.version, workspace)
            fire('AUCTION_HOUSE_CLOSED')
        end
        Settings = { RegisterCanvasLayoutCategory = function() return {} end,
            RegisterAddOnCategory = function() end }
        UI.registerOptions()
        UI.optionsFrame:GetScript('OnShow')(UI.optionsFrame)
        for _, widget in ipairs(widgets) do
            if widget.parent == UI.optionsFrame and widget:GetText() == 'Welcome window' then
                widget:Click()
                break
            end
        end
        assert(w:IsShown() and box:GetChecked())
        box:Click()
        w.skip:Click()
        assert(not F.db.hideWelcomeAfterUpdate and not box:GetChecked())
        F.version = '3.6.4'
        fire('AUCTION_HOUSE_SHOW')
        assert(w:IsShown() and w.step == 1 and not box:GetChecked())
        """)

    def test_ukrainian_caption_toggles_the_preference_without_skipping_first_setup(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        F.Locale.apply('uk')
        F.db.introSeen = nil
        UI.auctionHouseShown()
        local w = UI.welcomeFrame
        local caption
        for _, widget in ipairs(widgets) do
            if widget:GetText() == 'Не показувати після оновлень' then caption = widget.parent end
        end
        assert(caption and caption:IsVisible())
        caption:Click()
        assert(w.hideAfterUpdate:GetChecked() and not F.db.introSeen)
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_SHOW')
        assert(w:IsShown() and w.hideAfterUpdate:GetChecked() and not F.db.introSeen)
        w.go(5)
        w.nextButton:Click()
        assert(F.db.introSeen and F.db.hideWelcomeAfterUpdate and not w:IsShown())
        """)

    def test_stable_notes_cover_the_betas_and_stop_at_the_last_seen_version(self):
        run(SETUP + """local F = ForeverFlip
        F.version = '3.6.0'
        F.CHANGES = {{version=F.version}, {version='3.6.0-beta.4'}, {version='3.4.0'}}
        assert(#F.changesSince('3.4.0') == 1)
        assert(#F.changesSince('3.6.0-beta.4') == 1)
        assert(#F.changesSince(F.version) == 0)
        assert(F.changesSince('3.3.0')[2].version == '3.4.0')
        assert(#F.changesSince(nil) == 1)
        F.version = '3.6.0-beta.5'
        F.CHANGES[1].version = F.version
        assert(F.changesSince('3.4.0')[2].version == '3.6.0-beta.4')""")

    def test_a_beta_tells_who_comes_from_a_stable_release_what_the_other_betas_changed(self):
        run(SETUP + """local F = ForeverFlip
        F.version = '3.6.0-beta.3'
        F.CHANGES = {
            {version=F.version, changed={1}, lines={'c1', 'c2'}},
            {version='3.6.0-beta.2', changed={2}, lines={'b1', 'b2'}},
            {version='3.6.0-beta.1', changed={1, 3}, lines={'a1', 'a2', 'a3'}},
            {version='3.5.0', changed={1}, lines={'s1'}},
        }
        local found = F.changesSince('3.5.0', 2)
        assert(#found == 2 and found[1] == F.CHANGES[1], 'the newest release in full')
        assert(found[2].since == '3.5.0' and table.concat(found[2].lines, ' ') == 'b2 a1 a3', table.concat(found[2].lines, ' '))
        assert(F.changesSince('3.6.0-beta.1', 2)[2].version == '3.6.0-beta.2', 'from beta to beta: the notes themselves')
        F.CHANGES[2].changed, F.CHANGES[3].changed = nil, nil
        assert(F.changesSince('3.5.0', 2)[2].version == '3.6.0-beta.2', 'nothing collected')""")

    def test_the_lines_named_as_changed_exist(self):
        run(SETUP + """for _, entry in ipairs(ForeverFlip.CHANGES) do
            for _, n in ipairs(entry.changed or {}) do assert(entry.lines[n], entry.version .. ' ' .. n) end
        end""")

    def test_every_line_of_the_notes_can_be_read(self):
        # Two releases in full, and the newest of a beta with what the betas before it changed.
        for language, beta in ((a, b) for a in ('enUS', 'uk') for b in ('false', 'true')):
            with self.subTest(language=language, beta=beta):
                run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
                F.Locale.apply('%s')
                fire('AUCTION_HOUSE_CLOSED')
                local beta = %s
                local seen = beta and '3.8.0' or '3.7.0'
                if beta then
                    F.version = '3.9.0-beta.9'
                    F.CHANGES[1].version = F.version
                end
                F.db.seenVersion = seen
                fire('AUCTION_HOUSE_SHOW')
                local w = UI.welcomeFrame
                w.newsButton:Click()
                local entries = F.changesSince(seen, 2)
                assert(#entries == 2 and (entries[2].since == '3.8.0') == beta)
                local shown, last = {}, nil
                repeat
                    last = w.noteBox.offset
                    for _, row in ipairs(w.noteLines) do shown[row:GetText() or ''] = true end
                    w.notes:GetScript('OnMouseWheel')(w.notes, -1)
                until w.noteBox.offset == last
                for _, row in ipairs(w.noteBox.wrapped) do assert(shown[row], row) end
                -- Plain spaces only: on Windows %%s also takes a byte of the letter Р.
                local all = table.concat(w.noteBox.wrapped, ' '):gsub(' +', ' ')
                for _, entry in ipairs(entries) do
                    for _, line in ipairs(entry.lines) do
                        assert(all:find(F.Locale.text(line), 1, true), line)
                    end
                end""" % (language, beta))

    def test_the_setup_is_a_draft_until_the_last_step(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        UI.showWelcome()
        local w, s = UI.welcomeFrame, F.db.settings
        local plan, sniper = UI.currentPreset(), s.sniper
        for _, card in ipairs(w.presetCards) do
            if card.preset == 'vendorHunter' then card:Click() end
        end
        assert(w.choice.plan == 'vendorHunter' and UI.currentPreset() == plan, 'chosen, not applied')
        w.nextButton:Click()
        w.nextButton:Click()
        assert(w.step == 3)
        w.boxOf.spendLimit:SetText('40')
        assert(w.limitState:GetText():find('Custom limits', 1, true), w.limitState:GetText())
        w.nextButton:Click()
        w.switches.sniper:SetChecked(not sniper)
        w.switches.sniper:Click()
        w.nextButton:Click()
        assert(w.step == 5 and s.sniper == sniper and s.spendLimit ~= .4 and UI.currentPreset() == plan)
        w.nextButton:Click()
        assert(not w:IsShown() and s.spendLimit == .4 and s.sniper == not sniper)
        assert(s.vendorMinProfit == UI.PRESETS.vendorHunter.vendorMinProfit)""")

    def test_the_setup_window_changes_its_language_at_once_and_the_rest_after_a_reload(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        local asked = {}
        ReloadUI = function() end
        local ask = UI.common.ask
        UI.common.ask = function(which, q) asked[#asked+1] = q return ask(which, q) end
        F.db.settings.reserveShare = 0
        UI.showWelcome()
        local w, s = UI.welcomeFrame, F.db.settings
        local before = s.language
        w.nextButton:Click()
        w.nextButton:Click()
        w.boxOf.spendLimit:SetText('40')
        local typed = w.draft.spendLimit
        assert(typed ~= s.spendLimit)
        local ends, en, uk = w.nameText:GetText(), w.languageChoice.buttons[1], w.languageChoice.buttons[2]
        assert(ends == 'Trading limits' and uk:GetText() == 'Українська' and w.languageChoice.value == 'en')
        uk:Click()
        local other = UI.welcomeFrame
        assert(other ~= w and other:IsShown() and not w:IsShown(), 'its place is taken')
        assert(other.step == 3 and other.languageChoice.value == 'uk', other.step)
        assert(other.draft.spendLimit == typed, other.draft.spendLimit)
        assert(other.nameText:GetText() == F.Locale.uk['Trading limits'], other.nameText:GetText())
        assert(other.boxOf.spendLimit:GetText():find('40', 1, true), 'the draft came along')
        assert(#asked == 0 and s.language == before and s.spendLimit ~= typed, 'nothing is saved yet')
        other.languageChoice.buttons[1]:Click()
        assert(UI.welcomeFrame == w and w:IsShown() and not other:IsShown(), 'and back')
        uk:Click()
        assert(UI.welcomeFrame == other, 'each language is built once')
        other.nextButton:Click()
        other.nextButton:Click()
        other.nextButton:Click()
        assert(not other:IsShown() and s.language == 'uk' and s.spendLimit == typed)
        assert(#asked == 1 and asked[1].title == F.Locale.uk['Reload the interface?'], 'asked at once, in Ukrainian')
        assert(asked[1].note == F.Locale.uk['The language is saved. It applies to every Forever Flip window after a reload.'])
        assert(F.Locale.current == 'en', 'the windows already built keep theirs until the reload')
        UI.confirmFrame.cancel:Click()
        -- Later was the answer: the setup opens in Ukrainian, and closing it asks nothing again.
        UI.showWelcome()
        assert(UI.welcomeFrame == other and other:IsShown())
        other.close:Click()
        assert(#asked == 1 and s.language == 'uk' and F.Locale.current == 'en')""")

    def test_a_language_picked_before_the_setup_is_skipped_is_kept(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        local asked = {}
        UI.common.ask = function(_, q) asked[#asked+1] = q return true end
        ReloadUI = function() end
        UI.showWelcome()
        local limit = F.db.settings.spendLimit
        UI.welcomeFrame.boxOf.spendLimit:SetText('40')
        UI.welcomeFrame.languageChoice.buttons[2]:Click()
        UI.welcomeFrame.skip:Click()
        assert(not UI.welcomeFrame:IsShown() and F.db.settings.language == 'uk' and #asked == 1)
        assert(F.db.settings.spendLimit == limit and F.Locale.current == 'en')
        -- A new look and a new language are one question.
        F.db.settings.language = 'en'
        UI.showWelcome()
        UI.welcomeFrame.languageChoice.buttons[2]:Click()
        UI.welcomeFrame.choice.style = 'warcraft'
        UI.welcomeFrame.finish()
        assert(#asked == 2 and F.db.settings.look == 'warcraft' and F.db.settings.language == 'uk')
        assert(asked[2].note == F.Locale.uk['The new look and the language are saved. They apply to every Forever Flip window after a reload.'])""")

    def test_closing_the_setup_changes_nothing(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        UI.showWelcome()
        local w, s = UI.welcomeFrame, F.db.settings
        local plan, share = UI.currentPreset(), s.spendShare
        w.presetCards[#w.presetCards]:Click()
        w.close:Click()
        assert(not w:IsShown() and UI.currentPreset() == plan and s.spendShare == share)
        UI.showWelcome()
        assert(w.choice.plan == plan or w.choice.plan == nil, 'opened again, it starts from the settings')""")

    def test_every_preset_explains_its_numbers_and_roi(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        UI.showWelcome()
        local shown = {}
        GameTooltip = {SetOwner=function() end, Show=function() end, Hide=function() end,
            SetText=function(_, t) shown[#shown+1]=t end, AddLine=function(_, t) shown[#shown+1]=t end,
            NumLines=function() return 0 end}
        UI.tipShow = function() end
        for _, card in ipairs(UI.welcomeFrame.presetCards) do
            shown = {}
            card:GetScript('OnEnter')(card)
            local body = table.concat(shown, ' ')
            if card.preset == 'allDeals' then
                assert(body:find('not a guarantee of profit', 1, true) and not body:find('0%', 1, true), body)
            else
                assert(body:find('of the cost back', 1, true) and body:find('Resale', 1, true)
                    and body:find('To vendor', 1, true), body)
            end
        end""")

    def test_the_deal_banner_opens_its_deal(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        UI.showDealNotice('Test', 500, 'i:30')
        assert(UI.dealNotice.key == 'i:30')
        local opened
        UI.openNoticeDeal = function(key) opened = key return true end
        UI.dealNotice:GetScript('OnMouseUp')(UI.dealNotice, 'LeftButton')
        assert(opened == 'i:30' and not UI.dealNotice:IsShown())""")


if __name__ == "__main__":
    unittest.main()
