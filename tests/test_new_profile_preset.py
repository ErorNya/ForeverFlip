"""New profiles start on Balanced and existing profiles keep their values."""

import unittest

import lupa.lua51 as lupa

from test_addon import HERE, load_lua, toc_files


def load(saved):
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / 'mock.lua')
    for path in toc_files():
        load_lua(lua, path)
    lua.execute(saved)
    lua.execute("fire('ADDON_LOADED','ForeverFlip')")
    return lua


class NewProfilePresetTests(unittest.TestCase):
    def test_existing_sound_preferences_and_custom_limits_survive_upgrade(self):
        load('ForeverFlipData={settings={alertSound=false,spendShare=.95,itemShare=.5}}').execute('''
        local F = ForeverFlip
        local s = F.db.settings
        assert(s.alertFlash == false and s.alertRepeatMinutes == 10 and not s.allReadyOnly)
        assert(s.spendShare == .95 and s.itemShare == .5)
        s.alertFlash = true
        F.Data.open(F.db)
        assert(s.alertFlash and not s.alertSound)''')

    def test_a_new_profile_starts_on_balanced_with_its_units(self):
        load('ForeverFlipData=nil').execute('''local F=ForeverFlip
        local s,p=F.db.settings,F.Data.PRESETS.balanced
        for key,value in pairs(p) do assert(s[key]==value, key..' '..tostring(s[key])) end
        assert(F.Rules.matches(s,p,F.Data.PRESET_UNITS.balanced) and F.UI.currentPreset()=='balanced')
        assert(s.settingsUnits.spendLimit=='percent' and s.settingsUnits.minProfit=='exact')''')

    def test_an_existing_profile_keeps_what_it_has(self):
        load('ForeverFlipData={settings={minProfit=123}}').execute('''local s=ForeverFlip.db.settings
        assert(s.minProfit==123, 'the saved value stays')
        assert(s.vendorMinProfit==10, 'a missing value gets the old default, not the new profile')
        assert(s.reserveShare==0 and s.listingCap==0 and s.relistGain==0 and s.skipOwn and not s.matchLowest,
            'selling works as before the new settings')
        assert(s.settingsUnits.spendLimit=='exact' and s.settingsUnits.spendShare=='percent')''')

    def test_safe_start_keeps_its_name_without_a_card(self):
        load('ForeverFlipData={settings={minROI=0.35,minProfit=500,vendorMinProfit=15,vendorMinDeal=1000,'
             'vendorMinROI=0.05,spendShare=0.5,itemShare=0.15,alertMinProfit=100}}').execute('''
        local F=ForeverFlip
        assert(F.UI.PRESETS==F.Data.PRESETS, 'the Settings buttons use the same table')
        assert(F.UI.currentPreset()=='careful' and F.UI.PRESET_LABELS.careful=='Safe start')
        for _,name in ipairs(F.UI.PRESET_ORDER) do assert(name~='careful') end''')


if __name__ == '__main__':
    unittest.main()
