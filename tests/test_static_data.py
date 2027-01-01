"""The recipe table made from the game's own data (tools/make_static.py): materials and cooldowns of the
build named in its header."""

import pathlib
import sys
import tempfile
import unittest

from test_addon import HERE, SETUP, run

sys.path.insert(0, str(HERE.parent / "tools"))
import devflow  # noqa: E402
import make_static  # noqa: E402

RECIPES = {
    171: {17635: "300,315,345,1,R,,13510,1,8846:30,13423:10,13468:1,8925:1"},
    129: {30021: "285,300,360,1,R,,23684,4,23567:1,14047:10", 3275: "1,30,60,1,T,,1251,1,2589:1"},
    185: {818: ",25,75,1,U,,0,1,4470:1", 18245: "275,315,355,1,R,,13933,1,13888:1,159:1"},
    356: {7620: "1,1,1,1,T,,0,1,"},
}


def reagents(spell, *pairs):
    row = {"SpellID": str(spell)}
    for i in range(8):
        item, count = pairs[i] if i < len(pairs) else (0, 0)
        row[f"Reagent_{i}"], row[f"ReagentCount_{i}"] = str(item), str(count)
    return row


class MakeStaticTests(unittest.TestCase):
    TABLE = [reagents(17635, (8846, 20), (13423, 6), (13468, 1), (8925, 1)), reagents(3275, (2589, 1)),
             reagents(818, (4470, 1)), reagents(18245, (13888, 1), (159, 1))]

    def test_materials_come_from_the_games_table_and_the_rest_stays(self):
        made = make_static.with_reagents(RECIPES, self.TABLE)
        self.assertEqual(made[171], {17635: "300,315,345,1,R,,13510,1,8846:20,13423:6,13468:1,8925:1"})

    def test_what_nobody_can_learn_and_professions_not_planned_are_left_out(self):
        made = make_static.with_reagents(RECIPES, self.TABLE)
        self.assertEqual(set(made), {171, 129, 185})
        self.assertEqual(set(made[129]), {3275})
        self.assertEqual(set(made[185]), {18245}, 'a campfire is no recipe')

    def test_a_recipe_missing_from_the_table_stops_it(self):
        with self.assertRaisesRegex(SystemExit, "17635"):
            make_static.with_reagents(RECIPES, self.TABLE[1:])

    def test_cooldowns_of_ten_minutes_and_longer_are_kept(self):
        rows = [{"SpellID": "1", "RecoveryTime": "0", "CategoryRecoveryTime": "169200000"},
                {"SpellID": "2", "RecoveryTime": "600000", "CategoryRecoveryTime": "0"},
                {"SpellID": "3", "RecoveryTime": "2000", "CategoryRecoveryTime": "0"},
                {"SpellID": "4", "RecoveryTime": "7200000", "CategoryRecoveryTime": "0"}]
        self.assertEqual(make_static.cooldowns({171: {1: "", 2: "", 3: ""}}, rows), {1: 169200, 2: 600})


    def test_recipes_made_only_at_a_thing_the_player_builds_name_its_recipe(self):
        focus = [{"ID": "1", "Name_lang": "Anvil"}, {"ID": "9", "Name_lang": "Iron Oven"}]
        needs = [{"SpellID": "18245", "RequiresSpellFocus": "9"}, {"SpellID": "2660", "RequiresSpellFocus": "1"},
                 {"SpellID": "77", "RequiresSpellFocus": "9"}]
        self.assertEqual(make_static.stations({185: {18245: "", 1263067: ""}, 164: {2660: ""}}, needs, focus),
                         {18245: 1263067})
        with self.assertRaisesRegex(SystemExit, "Iron Oven"):
            make_static.stations({185: {18245: ""}}, needs, focus)


class ShippedRecipesTests(unittest.TestCase):
    def test_materials_of_build_71619(self):
        known = {(171, 17635): "8846:20,13423:6,13468:1,8925:1",  # Flask of the Titans
                 (171, 11476): "8845:2,8925:1",  # Elixir of Shadow Power
                 (202, 1266893): "2589:1,249409:1",
                 (165, 1294289): "4304:12,8343:2",  # Centaur Hoofwarmers, new in 71309
                 (164, 9957): "3860:12,7067:1",
                 (185, 2540): "769:1", (186, 2659): "2840:1,3576:1"}
        for (line, spell), materials in known.items():
            with self.subTest(spell=spell):
                run(SETUP + f"""local r = ForeverFlip.Levelling.recipe({line}, {spell})
                local got = {{}}
                for _, one in ipairs(r.reagents) do got[#got + 1] = one[1] .. ':' .. one[2] end
                assert(table.concat(got, ',') == '{materials}', table.concat(got, ','))""")

    def test_bandages_no_item_teaches_are_gone(self):
        run(SETUP + """for _, spell in ipairs(ForeverFlip.Levelling.spells(129)) do
            assert(spell ~= 30021 and spell ~= 470349, spell)
        end""")

    def test_the_cooldowns_are_the_games(self):
        run(SETUP + """local cooldown = ForeverFlip.Crafting.COOLDOWN
        assert(cooldown[18560] == 95 * 3600 and cooldown[17187] == 47 * 3600)
        assert(cooldown[1317279] and cooldown[22430], 'Legionite and the Refined Scale of Onyxia')
        assert(not cooldown[17635])""")


class NoDisenchantTests(unittest.TestCase):
    def test_the_list_follows_the_flag_of_the_client(self):
        def item(number, quality=2, slot=1, flag=0x8000):
            return {"ID": str(number), "Flags_0": str(flag | 64), "OverallQualityID": str(quality), "InventoryType": str(slot)}

        rows = [item(12), item(10), item(11), item(20), item(21, flag=0), item(30, quality=1), item(31, quality=5), item(32, slot=0)]
        self.assertEqual(make_static.never_disenchanted(rows), '    "10-12,20",\n')

    def test_the_shipped_list_knows_them(self):
        run(SETUP + """
        local F=ForeverFlip for _,id in ipairs({44803,18834,11287,11289,289303}) do assert(F.Disenchant.never(id),id) end
        assert(not F.Disenchant.never(2589) and not F.Disenchant.never(44802))
        """)


class BuildCheckTests(unittest.TestCase):
    INFO = ("Branch!STRING:0|Active!DEC:1|Version!STRING:0|Product!STRING:0\n"
            "eu|1|12.1.7.71586|wow\n"
            "eu|0|1.60.1.70938|wowf\n"
            "eu|1|{}|wowf\n")

    def message(self, build):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            (root / "_forever_").mkdir()
            (root / ".build.info").write_text(self.INFO.format(build), encoding="utf-8")
            return devflow.old_recipes(root / "_forever_")

    def test_recipes_of_another_build_are_named(self):
        made = devflow.recipe_build()
        self.assertEqual(self.message(made), "")
        warning = self.message("1.60.1.99999")
        self.assertIn("1.60.1.99999", warning)
        self.assertIn(made, warning)

    def test_an_unknown_client_says_nothing(self):
        self.assertEqual(devflow.old_recipes(None), "")
        self.assertEqual(devflow.old_recipes(pathlib.Path("no such folder")), "")


if __name__ == "__main__":
    unittest.main()
