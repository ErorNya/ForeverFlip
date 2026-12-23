"""Settings > Interface > Colour-blind colours: good and bad stop being green and red, in both windows."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean


class SafeColourTests(unittest.TestCase):
    def test_the_modern_window_changes_and_comes_back(self):
        run(SETUP + '''local F,UI=ForeverFlip,ForeverFlip.UI
        local s,C,rgb=F.db.settings,UI.C,UI.theme.rgb
        local good,bad,green,red=C.good,C.bad,rgb.green[1],rgb.red[2]
        assert(s.safeColors==false and UI.ROUTE.auction[1]==good)
        s.safeColors=true;UI.theme.applyPreferences()
        assert(C.good~=good and C.bad~=bad and rgb.green[1]~=green and rgb.red[2]~=red)
        assert(rgb.green[3]>rgb.green[1] and rgb.red[1]>rgb.red[3],'blue and orange')
        assert(UI.ROUTE.auction[1]==C.good and UI.ROUTE.craft[1]==C.good,'the routes follow')
        assert(UI.ROUTE.vendor[1]==C.vendor)
        s.look='warcraft';UI.theme.applyPreferences()
        assert(rgb.green[3]>rgb.green[1],'the Warcraft look keeps them')
        s.look,s.safeColors=nil,false;UI.theme.applyPreferences()
        assert(C.good==good and C.bad==bad and rgb.green[1]==green and rgb.red[2]==red)''')

    def test_the_box_is_on_the_interface_page(self):
        run(SETUP + '''local F,UI=ForeverFlip,ForeverFlip.UI
        UI.show('settings:display')
        local box,plain=UI.safeColorsBox,UI.C.good
        box:SetChecked(true);box:GetScript('OnClick')(box)
        assert(F.db.settings.safeColors==true and UI.C.good~=plain)''')

    def test_the_classic_window_changes_at_once(self):
        lua = classic()
        lua.execute('''local plain=UI.C.good
        UI.optionSet('safeColors',true)
        assert(UI.C.good~=plain and UI.ROUTE.auction[1]==UI.C.good)
        UI.show('sell:undercuts');UI.refresh()
        UI.optionSet('safeColors',false)
        assert(UI.C.good==plain)''')
        clean(lua)

    def test_a_reset_and_a_package_change_the_colours_at_once_in_both_windows(self):
        body = '''local F,UI=ForeverFlip,ForeverFlip.UI
        local plain=UI.C.good
        UI.optionSet('safeColors',true)
        local apart=UI.C.good
        assert(apart~=plain)
        UI.show('settings:data');UI.exportSettings()
        local text=UI.exportFrame.box:GetText()
        UI.exportFrame:Hide()
        UI.resetSettings()
        assert(F.db.settings.safeColors==false and UI.C.good==plain,'after a reset')
        assert(UI.common.form.import(text))
        assert(F.db.settings.safeColors==true and UI.C.good==apart,'after a package')
        assert(UI.ROUTE.auction[1]==apart)'''
        run(SETUP + body)
        lua = classic()
        lua.execute(body)
        clean(lua)

    def test_every_status_of_an_own_auction_is_a_word(self):
        run(SETUP + '''local UI=ForeverFlip.UI
        for _,status in ipairs({'sold','undercut','cheapest','alone','no_answer','pending'}) do
            local kept=ForeverFlip.Trade.ownedStatus
            ForeverFlip.Trade.ownedStatus=function() return status end
            local word=UI.common.ownedWord({})
            ForeverFlip.Trade.ownedStatus=kept
            assert(type(word)=='string' and word~='',status)
        end''')


if __name__ == '__main__':
    unittest.main()
