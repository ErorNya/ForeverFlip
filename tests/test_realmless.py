"""WoW Forever without realms: the house is named after the region and ruleset."""
import unittest

from test_addon import run

REALMLESS = """
GetRealmName = function() return '' end
GetNormalizedRealmName = function() return '' end
GetCurrentRegionName = function() return 'EU' end
Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2 }
C_GameRules = { IsGameRuleActive = function() return false end }
local F = ForeverFlip
local E, db = F.Engine, F.db
db.realmName = nil
"""



REHOME = """
db.markets['?-Alliance'] = { history = { a = { n = 'new' } } }
db.markets['-Alliance'] = { history = { a = { n = 'old' }, b = { n = 'kept' } } }
db.cuts = { ['?-Alliance'] = 0.05 }
db.chars['?-Me'] = { journal = { { at = 20 } }, invoices = { { at = 20 } },
    listings = { { at = 20, scope = '?-Alliance' } }, positions = {} }
db.chars['-Me'] = { journal = { { at = 10 } }, invoices = { { at = 10 } }, positions = { b = 1 } }
local rows = '1,1,100,0,0,3,0,c,'
local old = F.Raw.chain(F.Raw.chain(0, rows), '?-Alliance|500|1')
ForeverFlipRaw = { scans = { { scope = '?-Alliance', realm = '?', at = 500, count = 1, seal = old, rows = rows } } }
assert(E.rehome() == true)
local h = db.markets['EU Normal-Alliance'].history
assert(h.a.n == 'new' and h.b.n == 'kept', 'the newer record stays, the rest is added')
assert(db.markets['?-Alliance'] == nil and db.markets['-Alliance'] == nil and db.chars['?-Me'] == nil)
assert(db.cuts['EU Normal-Alliance'] == 0.05)
local c = db.chars['EU Normal-Me']
assert(c.journal[1].at == 10 and c.journal[2].at == 20 and c.invoices[1].at == 20 and c.positions.b == 1)
assert(c.listings[1].scope == 'EU Normal-Alliance')
assert(E.rehome() == false, 'once')
local s = ForeverFlipRaw.scans[1]
"""
class RealmlessTests(unittest.TestCase):
    def test_a_saved_name_from_another_region_does_not_override_the_active_ruleset(self):
        run(REALMLESS + """db.realmName = 'US Normal'
        C_GameRules = { IsGameRuleActive = function(rule) return rule == 1 end }
        assert(E.scope() == 'EU PvP-Alliance', E.scope())
        local function pack(scope, value)
            return 'FF3|'..scope..'|'..F.Share.enc(now)..'|c:10,'..value..',1,2,'
        end
        local eu, us, rp = E.scope(), 'US PvP-Alliance', 'EU Roleplay PvP-Alliance'
        ForeverFlipShared={scans={pack(eu,'a'),pack(us,'b'),pack(rp,'c')},
            official={[eu]=now,[us]=now,[rp]=now}}
        assert(F.Raw.importCommunity()==1)
        assert(db.markets[eu].history['c:10'].shared.m==10)
        assert(not db.markets[us] and not db.markets[rp])""")

    def test_home_market_is_saved_before_a_first_scan_even_on_hardcore(self):
        run(REALMLESS + """
        E.house = 'Neutral'
        E.handle('PLAYER_ENTERING_WORLD')
        assert(db.chars['EU Normal-Me'].homeScope == 'EU Normal-Alliance')
        Enum.GameRule.HardcoreRuleset = 3
        C_GameRules = { IsGameRuleActive = function(rule) return rule == 3 end }
        UnitFactionGroup = function() return 'Horde' end
        E.handle('PLAYER_ENTERING_WORLD')
        assert(db.chars['EU Normal-Me'].homeScope == 'EU Normal (HC)-Horde')
        UnitFactionGroup = function() return nil end
        E.handle('PLAYER_ENTERING_WORLD')
        assert(db.chars['EU Normal-Me'].homeScope == 'EU Normal (HC)-Horde')""")

    def test_the_house_is_named_after_the_ruleset(self):
        run(REALMLESS + """assert(E.realmName() == 'EU Normal', E.realmName())
        assert(E.scope() == 'EU Normal-Alliance' and E.owner() == 'EU Normal-Me', E.scope())
        C_GameRules = { IsGameRuleActive = function(rule) return rule == 1 end }
        assert(E.realmName() == 'EU PvP', E.realmName())""")

    def test_what_was_saved_without_a_name_moves_there(self):
        """The Sync repository checks the renamed scan against its own seal."""
        run(REALMLESS + REHOME + """
        assert(s.scope == 'EU Normal-Alliance' and s.realm == 'EU Normal', s.scope)
        assert(s.count == 1, s.count)
        assert(s.seal == F.Raw.chain(F.Raw.chain(0, rows), 'EU Normal-Alliance|500|1'),
               'sealed under the new name')""")
    def test_a_scan_refused_for_its_empty_name_is_renamed_too(self):
        """Issue 3: 3.3.0 kept scans of "-Horde", which Sync refused as a bad auction house name."""
        run(REALMLESS + """
        local rows = '1,1,100,0,0,3,0,c,'
        local old = F.Raw.chain(F.Raw.chain(0, rows), '-Horde|500|1')
        ForeverFlipRaw = { scans = { { scope = '-Horde', realm = '', at = 500, count = 1, seal = old, rows = rows } } }
        assert(E.rehome() == true)
        local s = ForeverFlipRaw.scans[1]
        assert(s.scope == 'EU Normal-Horde' and s.realm == 'EU Normal', s.scope)
        assert(s.seal == F.Raw.chain(F.Raw.chain(0, rows), 'EU Normal-Horde|500|1'), 'sealed under the new name')""")

    def test_a_realm_with_a_name_is_left_alone(self):
        run("""local F = ForeverFlip
        F.db.markets['?-Alliance'] = { history = {} }
        assert(F.Engine.rehome() == false and F.db.markets['?-Alliance'])""")

    OLD_NAME = REALMLESS + """
        UnitName = function() return 'Me', 'Surname' end
        UnitGUID = function() return 'Player-1' end
        db.realmName = 'Old Realm'
        db.chars, db.characterIdentity, db.identityCollisions, db.gold = {}, {}, {}, {}
        local function bought(at, qty, id)
            return {
                journal = { { at = at, kind = 'buy', key = 'c:10', name = 'Linen Cloth', qty = qty, amount = qty * 50,
                    lots = { { id = id, qty = qty, amount = qty * 50 } } } },
                lots = { { id = id, key = 'c:10', name = 'Linen Cloth', at = at, qty = qty, cost = qty * 50,
                    left = qty, sold = 0, received = 0, lost = 0, events = {} } },
                lotSeq = id, lotsJoined = 1, positions = { ['c:10'] = { qty = qty, cost = qty * 50 } },
            }
        end
    """

    def test_history_3_4_kept_under_the_last_realm_name_moves_to_the_ruleset(self):
        run(self.OLD_NAME + """
        db.chars['Old Realm-Me'] = bought(now - 9000, 5, 1)
        db.gold['Old Realm-Me'] = { [20000] = 5000 }
        db.markets['Old Realm-Alliance'] = { history = { ['c:10'] = { n = 'kept' } } }
        assert(E.rehome() == true)
        assert(E.owner() == 'EU Normal-Me Surname', E.owner())
        assert(#E.char().journal == 1 and #F.Data.lots(E.char()) == 1, 'the Journal has the old trade')
        assert(db.gold[E.owner()][20000] == 5000)
        assert(db.markets['EU Normal-Alliance'].history['c:10'].n == 'kept')
        assert(not db.chars['Old Realm-Me'] and not db.markets['Old Realm-Alliance'])
        assert(E.rehome() == false, 'once')""")

    def test_old_purchases_join_the_ones_made_since_the_update(self):
        run(self.OLD_NAME + """
        db.chars['Old Realm-Me'] = bought(now - 9000, 5, 1)
        db.chars['EU Normal-Me Surname'] = bought(now - 10, 2, 1)
        E.rehome()
        local c = E.char()
        local lots = F.Data.lots(c)
        assert(#lots == 2 and lots[1].qty == 5 and lots[2].qty == 2, 'both purchases, oldest first')
        assert(lots[1].id ~= lots[2].id and c.lotSeq >= lots[1].id and c.lotSeq >= lots[2].id)
        for i, e in ipairs(c.journal) do
            assert(e.lots[1].id == lots[i].id, 'an entry still names its purchase')
        end
        assert(c.positions['c:10'].qty == 7 and c.positions['c:10'].cost == 350)""")

    def test_crafts_of_both_records_keep_their_own_chain(self):
        run(self.OLD_NAME + """
        local old, new = bought(now - 9000, 5, 1), bought(now - 10, 2, 1)
        old.chains, old.chainSeq, old.lots[1].chain = { { id = 1, op = 'craft', cost = 111 } }, 1, 1
        new.chains, new.chainSeq, new.lots[1].chain = { { id = 1, op = 'craft', cost = 222 } }, 1, 1
        new.lots[1].events = { { kind = 'buy', chain = 1 } }
        db.chars['Old Realm-Me'], db.chars['EU Normal-Me Surname'] = old, new
        E.rehome()
        local c = E.char()
        local lots = F.Data.lots(c)
        assert(F.Data.chainProfit(c, lots[1].chain).cost == 111)
        assert(F.Data.chainProfit(c, lots[2].chain).cost == 222)
        assert(lots[2].events[1].chain == lots[2].chain and c.chainSeq == 2)""")

    def test_purchases_saved_only_in_the_journal_are_joined_too(self):
        run(self.OLD_NAME + """
        local old = bought(now - 9000, 5, 1)
        old.lots, old.lotSeq, old.lotsJoined = nil, nil, nil
        db.chars['Old Realm-Me'], db.chars['EU Normal-Me Surname'] = old, bought(now - 10, 2, 1)
        E.rehome()
        local lots = F.Data.lots(E.char())
        assert(#lots == 2 and lots[1].qty == 5 and lots[2].qty == 2)""")

    def test_an_old_record_of_another_character_is_not_joined(self):
        run(self.OLD_NAME + """
        db.chars['Old Realm-Me Surname'] = bought(now - 9000, 5, 1)
        db.gold['Old Realm-Me Surname'] = { [20000] = 5000 }
        db.characterIdentity['Old Realm-Me Surname'] = { owner = 'Old Realm-Me Surname', guid = 'Player-2',
            name = 'Me Surname', realm = 'Old Realm' }
        assert(E.owner() == 'EU Normal-Me Surname')
        E.rehome()
        assert(#E.char().journal == 0 and #db.chars['Old Realm-Me Surname'].journal == 1)
        assert(db.gold['Old Realm-Me Surname'], 'the gold stays with its character')""")

    def test_records_of_another_ruleset_stay_apart(self):
        run(self.OLD_NAME + """
        for _, name in ipairs({ 'US Normal', 'EU PvP', 'EU Roleplay PvP' }) do
            db.realmName = name
            db.chars[name .. '-Me'] = bought(now - 9000, 5, 1)
            assert(E.rehome() == false and db.chars[name .. '-Me'], name)
        end""")

    def test_scans_of_the_old_name_are_not_renamed_for_sharing(self):
        run(self.OLD_NAME + """
        db.chars['Old Realm-Me'] = bought(now - 9000, 5, 1)
        ForeverFlipRaw = { scans = { { scope = 'Old Realm-Alliance', realm = 'Old Realm', at = 500, count = 1 } } }
        E.rehome()
        assert(ForeverFlipRaw.scans[1].scope == 'Old Realm-Alliance')""")

    def test_own_auctions_under_a_surname(self):
        run("""UnitName = function() return 'Me', 'Surname' end
        local A = ForeverFlip.AH
        A.refreshPlayer()
        assert(A.isPlayer('Me Surname') and A.isPlayer('Me') and not A.isPlayer('Me Other'))""")


if __name__ == '__main__':
    unittest.main()
