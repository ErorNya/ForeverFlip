"""Classic Settings pages, profile drafts and alert controls."""

import unittest

from test_classic_ui import classic, clean


class ClassicSettingsRefreshTests(unittest.TestCase):
    def test_settings_menu_uses_the_new_task_order_and_aliases(self):
        lua = classic()
        lua.execute(
            r'''
            local pages = UI.GROUPS[#UI.GROUPS].pages
            local ids = {}
            for i, page in ipairs(pages) do ids[i] = page[1] .. "=" .. page[2] end
            assert(table.concat(ids, ",") ==
                "settings:presets=Profile,settings=Trading,settings:auto=Scanning,settings:messages=Alerts," ..
                "settings:display=Interface,settings:keys=Shortcuts,settings:share=Sharing,settings:data=Data")
            UI.show("settings:safety")
            assert(UI.settingsTab == "general")
            UI.show("settings:developer")
            assert(UI.settingsTab == "messages")
            UI.show("settings:tooltips")
            assert(UI.settingsTab == "display")
            '''
        )
        clean(lua)

    def test_profile_buttons_and_discard_restore_a_numeric_draft(self):
        lua = classic()
        lua.execute(
            r'''
            UI.show("settings:presets")
            assert(UI.rememberButton and UI.useMineButton and UI.profileStatus)
            local box
            for _, e in ipairs(UI.settingBoxes) do
                if e.field[1] == "minProfit" then box = e end
            end
            assert(box and not UI.saveButton:IsEnabled() and not UI.discardButton:IsEnabled())
            local saved = box.saved
            box:SetText("999")
            assert(UI.saveButton:IsEnabled() and UI.discardButton:IsEnabled())
            UI.discardButton:Click()
            assert(box:GetText() == saved and not UI.saveButton:IsEnabled() and not UI.discardButton:IsEnabled())
            UI.rememberButton:Click()
            assert(UI.personalProfile() ~= nil and UI.useMineButton:IsEnabled())
            UI.presetButtons.hardcore:Click()
            assert(UI.profileStatus:GetText():find("Hardcore", 1, true))
            assert(UI.profileLimitsBox:GetChecked())
            UI.profileLimitsBox:SetChecked(false)
            UI.profileLimitsBox:Click()
            assert(not F.db.settings.profileLimits)
            UI.useMineButton:Click()
            assert(box:GetText() == saved and UI.profileLimitsBox:GetChecked())
            box:SetText("3s")
            UI.saveButton:Click()
            assert(F.db.settings.minProfit == 300 and UI.profileStatus:GetText():find("Custom"))
            '''
        )
        clean(lua)

    def test_alerts_keep_alert_controls_and_scanning_has_only_scan_options(self):
        lua = classic()
        lua.execute(
            r'''
            UI.show("settings:messages")
            assert(UI.alertFlashBox and UI.alertRepeatButtons and UI.alertRepeatButtons[10])
            UI.alertFlashBox:SetChecked(false)
            UI.alertFlashBox:Click()
            assert(F.db.settings.alertFlash == false and F.db.settings.alertSound)
            UI.alertRepeatButtons[5]:Click()
            assert(F.db.settings.alertRepeatMinutes == 5)
            UI.show("settings:auto")
            local found = {}
            for _, box in ipairs(UI.settingFrames.auto.optionBoxes) do found[box.setting] = true end
            assert(not found.soundSold and not found.alertSound and not found.tellAuctions and found.autoScan)
            '''
        )
        clean(lua)


if __name__ == "__main__":
    unittest.main()
