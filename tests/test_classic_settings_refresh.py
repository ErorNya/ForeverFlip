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
                "settings:presets=Profile,settings=Buying,settings:checks=Deal checks,settings:safety=Selling,settings:scan=Scanning," ..
                "settings:sniper=Sniper," ..
                "settings:messages=Alerts,settings:display=Interface,settings:tooltips=Tooltips," ..
                "settings:keys=Shortcuts,settings:data=Data")
            UI.show("settings:safety")
            assert(UI.settingsTab == "safety")
            for _, old in ipairs({ "settings:auto", "settings:share" }) do
                UI.show("settings:data")
                UI.show(old)
                assert(UI.settingsTab == "scan", old)
            end
            UI.show("settings:developer")
            assert(UI.settingsTab == "messages")
            UI.show("settings:tooltips")
            assert(UI.settingsTab == "tooltips")
            '''
        )
        clean(lua)

    def test_profile_buttons_and_discard_restore_a_numeric_draft(self):
        lua = classic()
        lua.execute(
            r'''
            UI.show("settings:presets")
            assert(UI.rememberButton and UI.useMineButton and UI.profileStatus)
            local box = UI.common.form.byKey.minProfit
            assert(box and not UI.saveButton:IsEnabled() and not UI.discardButton:IsEnabled())
            local saved = box.saved
            box:SetText("999")
            assert(UI.saveButton:IsEnabled() and UI.discardButton:IsEnabled())
            UI.discardButton:Click()
            assert(box:GetText() == saved and not UI.saveButton:IsEnabled() and not UI.discardButton:IsEnabled())
            UI.rememberButton:Click()
            assert(UI.personalProfile() ~= nil and UI.useMineButton:IsEnabled())
            UI.presetButtons.hardcore:Click()
            assert(UI.profileStatus:GetText():find("Capital guard", 1, true))
            assert(UI.profileLimitsBox:GetChecked())
            UI.profileLimitsBox:SetChecked(false)
            UI.profileLimitsBox:Click()
            assert(not F.db.settings.profileLimits)
            UI.presetButtons.hardcore:Click()
            assert(F.db.settings.profileLimits)
            UI.useMineButton:Click()
            assert(box:GetText() == saved and not UI.profileLimitsBox:GetChecked())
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
            assert(UI.alertFlashBox)
            UI.alertFlashBox:SetChecked(false)
            UI.alertFlashBox:Click()
            assert(F.db.settings.alertFlash == false and F.db.settings.alertSound)
            local again = UI.common.form.byKey.alertRepeatMinutes
            assert(again:IsVisible() and again:GetText() == "10 min", again:GetText())
            again:SetText("5")
            UI.saveButton:Click()
            assert(F.db.settings.alertRepeatMinutes == 5)
            UI.show("settings:scan")
            local found = {}
            for _, box in ipairs(UI.settingFrames.scan.optionBoxes) do found[box.setting] = true end
            assert(not found.soundSold and not found.alertSound and not found.tellAuctions and found.autoScan)
            '''
        )
        clean(lua)

    def test_ignored_items_are_named_on_data_and_brought_back(self):
        # The list holds entries with a key and a name. Data read them as plain keys: with one item ignored
        # the page stopped with an error, and Bring back changed nothing.
        lua = classic()
        lua.execute(r'''
            local F = ForeverFlip
            F.Shopping.block("c:10", "Copper Ore")
            F.Sellers.set("Thornwick", true, F.Engine.scope())
            UI.show("settings:data")
            assert(UI.ignoredItems:IsEnabled() and UI.ignoredSellers:IsEnabled())
            UI.ignoredItems:Click()
            assert(not F.Shopping.blocked("c:10") and #F.Shopping.blockedKeys() == 0, "the item is back")
            assert(not UI.ignoredItems:IsEnabled())
            UI.ignoredSellers:Click()
            assert(#F.Sellers.names() == 0 and not UI.ignoredSellers:IsEnabled())
        ''')
        clean(lua)


if __name__ == "__main__":
    unittest.main()
