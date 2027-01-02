import unittest

from test_addon import SETUP, run, runtime
from test_classic_ui import classic

BASE = SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
local function boxes() return UI.common.form.byKey end
local function options(page)
    local found = {}
    for _, b in ipairs(UI.settingFrames[page].optionBoxes) do found[b.setting] = b end
    return found
end
'''


class MergedSettingsTests(unittest.TestCase):
    def test_remember_restore_and_discard_across_pages(self):
        run(BASE + r'''
        UI.show('settings:presets')
        local b, s = boxes(), F.db.settings
        assert(not UI.useMineButton:IsEnabled() and not UI.discardButton:IsEnabled())
        b.minROI:SetText('27')
        assert(not UI.rememberButton:IsEnabled() and UI.discardButton:IsEnabled())
        UI.saveButton:Click()
        UI.rememberButton:Click()
        assert(s.myProfile.minROI == .27 and UI.currentPreset() == 'mine')
        assert(UI.useMineButton:IsEnabled() and s.myProfile.units.spendLimit == 'exact')
        UI.presetButtons.hardcore:Click()
        assert(s.minROI == .4 and s.spendShare == .25 and s.itemShare == .10)
        assert(s.reserveShare == .25 and s.belowMin == 'hold' and s.flagStale)
        UI.show('settings:messages')
        b.alertRepeatMinutes:SetText('25')
        UI.show('settings:presets')
        UI.useMineButton:Click()
        assert(s.minROI == .27 and b.minROI:GetText() == '27%' and s.reserveShare == 0 and s.belowMin == 'min')
        assert(not s.flagStale and b.alertRepeatMinutes:GetText() == '25')
        UI.discardButton:Click()
        assert(not UI.settingsChanged() and b.alertRepeatMinutes:GetText() == '10 min')
        assert(s.minROI == .27 and not UI.discardButton:IsEnabled())
        -- A malformed saved table changes nothing: neither a key outside the profile nor a bad number.
        s.myProfile.sniperMinPrice, s.myProfile.minimapAngle = 777, 777
        UI.useMyProfile()
        assert(s.sniperMinPrice == 0 and s.minimapAngle ~= 777)
        s.myProfile.minROI = -1
        UI.useMyProfile()
        assert(s.minROI == .27 and not UI.personalProfile())
        ''')

    def test_scanning_and_ready_filter_have_separate_controls(self):
        run(BASE + r'''
        UI.show('settings')
        local ready = options('general').allReadyOnly
        assert(ready:IsVisible() and not ready:GetChecked())
        ready:SetChecked(true)
        ready:Click()
        UI.show('settings:scan')
        assert(F.db.settings.allReadyOnly and not ready:IsVisible())
        local found = options('scan')
        for _, key in ipairs({'sniper','learnBrowsing','backgroundSearch','clearDeals','clearDealsOnQuit','clearDealsOnSwitch',
                'shareReceive','shareChannel'}) do
            assert(found[key]:IsVisible(), key)
        end
        assert(boxes().scanRows:IsVisible() and UI.saveButton:IsVisible() and not UI.saveButton:IsEnabled())
        ''')

    def test_notice_controls_work_independently(self):
        run(BASE + r'''
        UI.show('settings:messages')
        local s = F.db.settings
        UI.noticeSound:SetChecked(false)
        UI.noticeSound:Click()
        assert(not s.alertSound and s.alertFlash)
        local again, stay = boxes().alertRepeatMinutes, boxes().alertDuration
        for text, minutes in pairs({['5'] = 5, ['0.5 min'] = .5, ['1440'] = 1440}) do
            again:SetText(text)
            UI.saveButton:Click()
            assert(s.alertRepeatMinutes == minutes, tostring(s.alertRepeatMinutes))
        end
        -- The percent is of the default, so it is only another way to write the same time.
        again.units.percent:Click()
        assert(again:GetText() == '14400%', again:GetText())
        again:SetText('50%'); stay:SetText('6'); UI.saveButton:Click()
        assert(s.alertRepeatMinutes == 5 and s.alertDuration == 6)
        assert(UI.dealNotice:IsShown() and UI.dealNotice.remaining == 6, 'a new duration shows itself')
        UI.noticeFlash:SetChecked(false)
        UI.noticeFlash:Click()
        assert(not s.alertFlash)
        ''')

    def test_one_scale_control_for_all_windows(self):
        run(BASE + r'''UI.show('settings:display')
        UI.uiScaleLimit = function() return 130 end
        UI.syncUIScale()
        local box = UI.scaleBox
        assert(not UI.gameOptions and not UI.scaleButtons and box:GetText() == '100%' and box:IsEnabled())
        for _, set in ipairs({ { '95', 95 }, { '130%', 130 }, { '70', 70 }, { '100', 100 } }) do
            local percent = set[2]
            box:SetText(set[1])
            UI.saveButton:Click()
            assert(UI.uiScalePercent() == percent and box:GetText() == percent .. '%', box:GetText())
        end
        box:SetText('140')
        UI.saveButton:Click()
        assert(UI.uiScalePercent() == 100 and F.Engine.message == 'not_number', 'out of its range')
        UI.discardButton:Click()
        assert(box:GetText() == '100%' and not F.db.settings.windowScale)
        UI.scaleAuto:Click()
        assert(F.db.settings.pixelPerfect and not box:IsEnabled(), 'Pixel Perfect sets the size itself')
        UI.scaleManual:Click()
        assert(not F.db.settings.pixelPerfect and box:IsEnabled() and UI.uiScalePercent() == 100)''')

    def test_a_small_screen_limits_the_window_without_overwriting_the_preference(self):
        run(BASE + r'''UI.show('settings:display')
        local limit = 130
        UI.uiScaleLimit = function() return limit end
        UI.scaleBox:SetText('107')
        UI.saveButton:Click()
        assert(UI.uiScalePercent() == 107 and UI.displayScalePercent() == 107)
        limit = 100
        UI.syncUIScale()
        assert(UI.uiScalePercent() == 107 and UI.scaleBox:GetText() == '107%', 'the number the player set')
        assert(UI.displayScalePercent() == 100 and UI.scaleBox.now == '100%')
        assert(UI.scaleBox.row.note:GetText():find('Maximum size for this screen', 1, true), UI.scaleBox.row.note:GetText())
        limit = 130
        UI.syncUIScale()
        assert(UI.displayScalePercent() == 107 and UI.scaleBox.now == '107%')
        assert(not UI.scaleBox.row.note:GetText():find('Maximum size', 1, true), UI.scaleBox.row.note:GetText())''')

    def test_all_settings_are_reachable_without_a_scrollbar(self):
        run(BASE + r'''local settings = UI.categories[#UI.categories]
        local pages = {'presets', 'general', 'checks', 'safety', 'scan', 'messages', 'display', 'tooltips', 'farm', 'keys', 'data'}
        assert(settings.group.label == 'Settings')
        assert(#settings.subs == #pages and not UI.settingScrolls and not UI.advancedSettings)
        UI.show('settings:display')
        local seen = {}
        for i, id in ipairs(pages) do
            local tab = settings.subs[i]
            assert(UI.SETTING_PAGES[i] == id and tab:IsVisible() and tab:IsEnabled(), id)
            tab:Click()
            assert(UI.settingsTab == id and UI.settingFrames[id]:IsVisible(), id)
            for name, f in pairs(UI.settingFrames) do
                assert(f:IsVisible() == (name == id), name)
            end
            for _, b in ipairs(UI.settingFrames[id].optionBoxes) do
                assert(not seen[b.setting], b.setting)
                seen[b.setting] = id
            end
            assert(UI.section == 'settings' and not UI.devBox:IsVisible())
            local edit = id == 'general' or id == 'safety' or id == 'presets' or id == 'messages' or id == 'display'
                or id == 'checks' or id == 'scan'
            assert(UI.settingsBar:IsVisible() == edit and UI.saveButton:IsVisible() == edit, id)
        end
        assert(seen.soundSold == 'messages' and seen.belowMin == 'safety')
        assert(UI.diagnosticsButton:IsVisible())
        UI.diagnosticsButton:Click()
        assert(UI.settingsTab == 'developer' and UI.devBox:IsVisible() and UI.menuId == 'settings:data')
        UI.backToData:Click()
        assert(UI.settingsTab == 'data' and not UI.devBox:IsVisible())
        for _, old in ipairs({'settings:auto', 'settings:share'}) do
            UI.show('settings:data')
            UI.show(old)
            assert(UI.settingsTab == 'scan' and options('scan').sniper:IsVisible() and UI.shareGuild:IsVisible())
        end
        for _, name in ipairs({'settings:general', 'settings'}) do
            UI.show(name)
            assert(UI.settingsTab == 'general' and UI.settingFrames.general:IsVisible())
        end''')

    def test_profit_alert_and_limit_edits_are_preserved_across_tabs(self):
        run(BASE + r'''UI.show('settings')
        local box, s = boxes(), F.db.settings
        local before = s.vendorMinProfit
        for _, strategy in ipairs(F.Rules.STRATEGIES) do
            assert(UI.strategySwitches[strategy[1]]:IsVisible(), strategy[1])
        end
        assert(not box.minROI:IsVisible() and not box.minProfit:IsVisible())
        assert(box.spendLimit:IsVisible() and not box.vendorMinProfit:IsVisible() and not box.vendorMinDeal:IsVisible())
        UI.show('settings:safety')
        assert(not box.spendLimit:IsVisible() and box.undercutPercent:IsVisible())
        box.undercutPercent:SetText('2')
        UI.show('settings:messages')
        assert(not box.alertMinProfit:IsVisible() and UI.alertPresets:IsVisible())
        UI.alertPresets:Click()
        assert(UI.settingsTab == 'presets')
        box.minROI:SetText('21')
        box.vendorMinProfit:SetText('3s 1c')
        box.alertMinProfit:SetText('1s')
        UI.show('settings')
        assert(s.vendorMinProfit == before)
        assert(box.vendorMinProfit:GetText() == '3s 1c' and UI.saveButton:IsEnabled())
        UI.saveButton:Click()
        assert(s.vendorMinProfit == 301 and math.abs(s.undercutPercent - .02) < 1e-9)
        assert(s.alertMinProfit == 100 and math.abs(s.minROI - .21) < 1e-9)''')

    def test_all_profiles_apply_whole_and_keep_unrelated_drafts(self):
        for load in (runtime, classic):
            with self.subTest(interface=load.__name__):
                load().execute(BASE + """
                UI.show('settings:messages')
                local b, settings = boxes(), F.db.settings
                assert(table.concat(UI.PRESET_ORDER, ' ') == 'balanced aggressive allDeals hardcore vendorHunter')
                b.alertDuration:SetText('7,5')
                UI.show('settings:presets')
                UI.show('settings:scan')
                b.sniperMinPrice:SetText('12')
                UI.show('settings:presets')
                local independent = {}
                for k,v in pairs(settings) do independent[k]=v end
                independent.settingsUnits = nil
                for k in pairs(F.Data.PRESETS.balanced) do independent[k]=nil end
                local updates, refresh = 0, F.Scan.onSettings
                F.Scan.onSettings=function(keepVendor)
                    updates=updates+1
                    refresh(keepVendor)
                end
                for _, name in ipairs({'aggressive','balanced','hardcore','vendorHunter','aggressive'}) do
                    local profile, button = F.Data.PRESETS[name], UI.presetButtons[name]
                    local units = F.Data.PRESET_UNITS[name] or {}
                    assert(button:IsVisible() and button:IsEnabled(), name)
                    local before=updates
                    button:Click()
                    assert(updates==before+1, name)
                    for _,k in ipairs(F.Rules.PROFILE) do
                        assert(settings[k] == profile[k], name..' '..k)
                        local unit = units[k] or F.Rules.FIELDS[k].native
                        assert(F.Rules.unit(settings, k) == unit and b[k].unit == unit, name..' unit '..k)
                        assert(b[k]:GetText() == F.Rules.show(k, unit, profile[k]), name..' box '..k)
                    end
                    for _,k in ipairs(F.Rules.SWITCHES) do assert(settings[k] == profile[k], name..' '..k) end
                    for k,v in pairs(independent) do assert(settings[k]==v,name..' changed '..k) end
                    assert(UI.currentPreset() == name and UI.saveButton:IsVisible())
                    assert(b.alertDuration:GetText() == '7,5' and b.sniperMinPrice:GetText() == '12')
                    assert(UI.saveButton:IsEnabled())
                end
                b.minROI:SetText('24')
                UI.saveButton:Click()
                assert(not UI.currentPreset() and settings.minROI == .24)
                assert(settings.alertDuration == 7.5 and settings.sniperMinPrice == 1200)
                assert(not UI.saveButton:IsEnabled())
                UI.applyPreset('unknown')
                assert(settings.minROI == .24)
                UI.presetButtons.balanced:Click()
                assert(settings.minROI == .2 and settings.spendShare == .8 and settings.vendorMinDeal == 100)
                assert(UI.currentPreset() == 'balanced' and not UI.saveButton:IsEnabled())
                """)

    def test_limits_and_drafts_across_pages(self):
        run(BASE + r'''UI.show('settings')
        local limits = boxes()
        limits.spendLimit:SetText('0.25')
        UI.show('settings')
        local saleChance, cost = limits.allMinSaleChance, limits.allMaxGold
        assert(saleChance:GetText() == '0%' and cost:GetText() == 'no limit')
        saleChance:SetText('37%')
        cost:SetText('1,5g')
        UI.show('settings:data')
        UI.show('settings:safety')
        UI.refreshGeneralSettings()
        assert(limits.spendLimit:GetText() == '0.25' and cost:GetText() == '1,5g')
        UI.saveButton:Click()
        local s = F.db.settings
        assert(s.spendLimit == .25 and s.allMaxGold == 1.5 and s.allMinSaleChance == .37)
        assert(cost:GetText() == '1g 50s' and saleChance:GetText() == '37%')
        cost:SetText('bad')
        UI.saveButton:Click()
        assert(s.allMaxGold == 1.5 and cost:GetText() == 'bad')
        cost:SetText('0')
        UI.saveButton:Click()
        assert(s.allMaxGold == 0 and cost:GetText() == 'no limit')''')

    def test_invalid_save_restores_optional_filters_that_were_missing(self):
        run(BASE + r'''UI.show('settings')
        F.db.settings.allMinSaleChance, F.db.settings.allMaxGold = nil, nil
        UI.loadSettings()
        local saleChance, cost = boxes().allMinSaleChance, boxes().allMaxGold
        saleChance:SetText('37%'); cost:SetText('1,5g'); boxes().minROI:SetText('bad')
        UI.saveButton:Click()
        assert(F.db.settings.allMinSaleChance == nil and F.db.settings.allMaxGold == nil, 'optional filters rolled back')
        assert(F.Engine.message == 'not_number', tostring(F.Engine.message))''')

    def test_one_save_saves_every_box(self):
        run(BASE + r'''UI.show('settings')
        local box = boxes()
        local n = 0
        for _ in pairs(box) do n = n + 1 end
        assert(n == 44, n .. ' boxes on eight pages')
        box.vendorMargin:SetText('90'); box.spendLimit:SetText('2,5'); box.leaveLots:SetText('3')
        box.minROI:SetText('40'); box.undercutPercent:SetText('2')
        UI.saveButton:Click()
        local s = F.db.settings
        assert(s.vendorMargin == 90 and s.spendLimit == 2.5 and s.leaveLots == 3, 'the limits are saved')
        assert(math.abs(s.minROI - 0.4) < 1e-9 and math.abs(s.undercutPercent - 0.02) < 1e-9, 'the rest too')
        assert(box.vendorMargin:GetText() == '90%', 'the box shows what was kept')
        -- A number the setting does not take is refused with its range, not cut to fit.
        for text, key in pairs({ lots = 'leaveLots', ['3.7'] = 'leaveLots', ['150'] = 'vendorMargin' }) do
            box[key]:SetText(text); UI.saveButton:Click()
            assert(s.leaveLots == 3 and s.vendorMargin == 90 and F.Engine.message == 'not_number', key)
            UI.discardButton:Click()
        end''')

    def test_save_is_off_until_a_box_changes(self):
        run(BASE + r'''UI.show('settings')
        local box = boxes()
        assert(not UI.saveButton:IsEnabled(), 'nothing to save on a fresh page')
        UI.saveButton.scripts.OnEnter(UI.saveButton)
        assert(GameTooltip:GetText() == 'Nothing to save', tostring(GameTooltip:GetText()))
        box.leaveLots:SetText('4')
        assert(UI.saveButton:IsEnabled(), 'a changed box can be saved')
        box.leaveLots:SetText(box.leaveLots.saved)
        assert(not UI.saveButton:IsEnabled(), 'typed back as it was')
        box.minROI:SetText('40'); UI.saveButton:Click()
        assert(not UI.saveButton:IsEnabled(), 'off again once saved')
        UI.applyPreset('balanced')
        assert(not UI.saveButton:IsEnabled(), 'a preset is saved at once')''')

    def test_the_sections_do_not_overlap_and_stay_above_the_bottom_bar(self):
        run(BASE + r'''UI.ensurePage('settings')
        local pages = {unpack(UI.SETTING_PAGES)}
        pages[#pages + 1] = 'developer'
        for _, id in ipairs(pages) do
            UI.show('settings:' .. id)
            -- The page is 625 high; its bar with Save and Discard stands at the bottom.
            local bottom = 625 - (UI.settingsBar:IsVisible() and UI.PAGE_FOOT + UI.PAGE_GAP or 0)
            local ends = {0, 0}
            for _, c in ipairs(UI.settingFrames[id].settingsCards) do
                local top = -c.designTop
                local last = top + c.contentHeight
                for side = 1, 2 do
                    if c.side == 0 or c.side == side then
                        assert(top >= ends[side] and last <= bottom, id .. ' ' .. side)
                        ends[side] = last
                    end
                end
                if c.count > 0 then
                    local pitch = (c.contentHeight - UI.SET_HEAD) / c.count
                    assert(pitch >= 28 and pitch <= (id == 'developer' and 120 or 70), id .. ' ' .. pitch)
                else
                    assert(c.contentHeight > 40 and c.contentHeight < 250, id)
                end
            end
            assert(math.max(ends[1], ends[2]) < bottom, id)
        end''')

    def test_the_sync_card_keeps_its_height_and_names_what_goes_on(self):
        run(BASE + """
            UI.show('settings:scan')
            local status = UI.shareStatusPage
            local height = status.contentHeight
            assert(status.subtitle:GetText() == '')
            for i, cell in ipairs(UI.shareLines) do
                assert(cell.label:GetText() ~= '' and cell.value:GetText() ~= '', i)
            end
            F.Share.messagesLeft = function() return 3, 40 end
            UI.refreshShare()
            assert(status.contentHeight == height and status.subtitle:GetText():find('Sending', 1, true), status.subtitle:GetText())
            assert(height - status.designTop <= 623)
        """)

    def test_shared_scans_are_listed_in_both_looks(self):
        log = """F.db.shareLog = {
            { what = 'sent', how = 'GUILD', items = 80, takers = 2, t = now },
            { what = 'none', how = 'CHANNEL', items = 80, takers = 0, t = now },
            { what = 'stopped', how = 'WHISPER', who = 'Bob', items = 80, takers = 1, t = now },
            { what = 'in', how = 'CHANNEL', who = 'Ann', items = 70, t = now },
            { what = 'in', how = 'import', who = 'text', items = 60, t = now } }
        """
        lines = """for _, line in ipairs({ 'Sent to Guild (80 items, asked for by 2, ', 'Offered to Server (80 items, nobody asked for it, ',
            'Stopped sending to Bob (80 items, asked for by 1, ', 'Received from Ann (70 items, ', 'Imported text (60 items, ' }) do
            assert(UI.shareStatus:find(line, 1, true), UI.shareStatus)
        end
        """
        show = "UI.show('settings:scan')\n" + log + "UI.refreshShare()\n" + lines
        run(BASE + show)
        classic().execute(show)
        run(BASE + "UI.show('settings:scan')\n" + log + """UI.refreshShare()
        local cell = UI.shareLines[4]
        assert(cell.label:GetText() == 'Shared scans' and cell.value:GetText():find('^Sent • '), cell.value:GetText())
        local tip = {}
        GameTooltip.AddLine = function(_, line) tip[#tip + 1] = line end
        cell:GetScript('OnEnter')(cell)
        assert(tip[1]:find('Received from Ann', 1, true), tip[1])""")

    def test_what_was_learned_is_on_the_data_page(self):
        run(BASE + r'''UI.show('settings:data')
        local rows = {}
        for _, row in ipairs((UI.common.form.dataFacts())) do rows[row[1]] = row[2] end
        assert(rows['Vendor prices confirmed'] == '0' and rows['Disenchant bands learned'] == '0')
        assert(rows['Last full scan'] == 'No scans', rows['Last full scan'])
        assert(UI.resetDataButton and UI.resetSettingsButton, 'both resets are on the page')''')

    def test_market_reset_limits_save_and_refresh(self):
        run(BASE + r'''UI.show('settings')
        local box = boxes()
        assert(box.medianItemGold:IsVisible() and box.medianShare:IsVisible())
        box.medianItemGold:SetText('75'); box.medianShare:SetText('40'); UI.saveButton:Click()
        local s = F.db.settings
        assert(s.medianItemGold == 75 and math.abs(s.medianShare - 0.4) < 1e-9, 'saved as the Deals page saves them')
        -- Changed elsewhere: the page shows the new value when it is opened again.
        s.medianDayGold = 333
        UI.show('settings:keys'); UI.show('settings')
        assert(box.medianDayGold:GetText() == '333g', box.medianDayGold:GetText())
        -- A box being typed in keeps its text.
        box.minROI:SetText('41'); UI.show('settings:keys'); UI.show('settings')
        assert(box.minROI:GetText() == '41' and UI.saveButton:IsEnabled())''')

    def test_options_pages_follow_the_setting(self):
        run(BASE + r'''UI.show('settings:display')
        local boxes = UI.settingFrames.display.optionBoxes
        local mark
        for _, b in ipairs(boxes) do
            assert(b.setting ~= 'hideUnlearned')
            if b.setting == 'highlight' then mark = b end
        end
        assert(mark)
        F.db.settings.highlight = true
        UI.show('settings:keys'); UI.show('settings:display')
        assert(mark:GetChecked(), 'shown again, the box follows')
        mark:SetChecked(false); mark:Click()
        assert(F.db.settings.highlight == false)
        UI.show('settings:safety')
        local hold
        for _, b in ipairs(UI.settingFrames.safety.optionBoxes) do if b.setting == 'belowMin' then hold = b end end
        hold:SetChecked(true); hold:Click()
        assert(F.db.settings.belowMin == 'hold')''')

    def test_reset_settings_keeps_the_language_and_the_data(self):
        run(BASE + r'''local s = F.db.settings
        s.myProfile = F.Rules.capture(s)
        s.language = 'uk'; s.minROI = 0.9; s.belowMin = 'hold'; s.medianDayGold = 1
        F.Deals.setSniper(true)
        F.db.markets.keep = { marker = true }
        UI.show('settings:data')
        UI.resetSettings()
        s = F.db.settings
        local balanced = F.Data.PRESETS.balanced
        assert(s.language == 'uk', 'the language stays')
        assert(s.minROI == balanced.minROI and s.belowMin == 'min')
        assert(UI.currentPreset() == 'balanced' and s.myProfile == nil, 'the saved profile of the player is cleared')
        assert(s.medianDayGold == .6 and s.settingsUnits.medianDayGold == 'percent')
        assert(s.sniper == false and s.openSimple, 'as a new profile starts')
        assert(s.mode == 'expert' and not UI.simpleMode(), 'the visit goes on in the window that is open')
        assert(F.db.markets.keep and F.db.markets.keep.marker, 'the data stays')
        local box = boxes()
        assert(box.minROI:GetText() == '20%' and box.medianDayGold:GetText() == '60%', 'the boxes show it')''')


if __name__ == '__main__':
    unittest.main()
