"""Settings > Farm in both windows: the switches, the maps' choice and the question before sharing."""

import unittest

from farm_world import BASE as FARM, world
from test_classic_ui import classic

BASE = '''
UI=F.UI
function box(key)
    for _,b in ipairs(UI.settingFrames.farm.optionBoxes) do if b.setting==key then return b end end
    error('no switch '..key)
end
function press(key) local b=box(key) b:SetChecked(not b:GetChecked()) b:GetScript('OnClick')(b,'LeftButton') end
'''


class FarmSettingsTests(unittest.TestCase):
    def both(self, code):
        with self.subTest('Modern'):
            world(BASE + code)
        with self.subTest('Classic'):
            classic().execute(FARM + BASE + code)

    def test_the_switches_and_the_maps(self):
        self.both('''
        UI.show('settings:farm')
        for _,key in ipairs({'farmPanel','farmSkip','farmCrowded','farmTip','farmCan'}) do assert(box(key):GetChecked(),key) end
        for _,key in ipairs({'farmSmall','farmLock','farmCombat','farmShare'}) do assert(not box(key):GetChecked(),key) end
        press('farmLock') assert(F.db.settings.farmLock==true)
        F.db.settings.farmPlace={900,900}
        UI.common.farmRun.home() assert(F.db.settings.farmPlace==false)
        for _,choice in ipairs(UI.common.farmMap.CHOICES) do
            UI.common.farmMap.choose(choice[2]) assert(UI.common.farmMap.mode()==choice[2])
        end
        ''')

    def test_sharing_waits_for_the_answer(self):
        self.both('''
        local asked UI.common.ask=function(id,o) asked=o end
        UI.show('settings:farm')
        press('farmShare')
        assert(asked and F.db.settings.farmShare==false and not box('farmShare'):GetChecked(),'nothing before the answer')
        assert(asked.note:find('Never sent',1,true))
        asked.onAccept()
        assert(F.db.settings.farmShare==true and box('farmShare'):GetChecked())
        asked=nil press('farmShare')
        assert(not asked and F.db.settings.farmShare==false and not box('farmShare'):GetChecked())
        ''')

    def test_a_settings_package_never_turns_sharing_on(self):
        world('''
        F.db.settings.farmShare=true F.db.settings.farmDots='herb' F.db.settings.farmPlace={1,2}
        local text=F.Rules.export(F.db.settings)
        assert(text:find('set farmDots herb',1,true) and not text:find('farmShare',1,true) and not text:find('farmPlace',1,true),text)
        ''')


if __name__ == '__main__':
    unittest.main()
