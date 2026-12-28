"""Run native QA cases in isolation with simulated clients and deliberately damaged inputs."""

import unittest

from test_addon import run, runtime
from test_architecture import DUMP
from test_share_packed import client as packed_client


CASES = """
local F = ForeverFlip
local tests, categories = {}, {}
F.QA.cases(function(category, id, expected, probe)
    assert(not tests[id] and id:match('^[a-z][a-z0-9.%-]+$'), id)
    assert(id:sub(1, #category + 1) == category .. '.', id)
    tests[id] = { expected = expected, probe = probe }
    categories[category] = true
end)
local function check(id, wrong, blocked)
    local test = assert(tests[id], id)
    local actual, reason = test.probe()
    assert(reason == blocked, id .. ' ' .. tostring(reason))
    assert((actual ~= test.expected) == (wrong == true), id .. ' ' .. tostring(actual))
end
"""


class NativeCaseTests(unittest.TestCase):
    def test_suites_run_twice_without_trading_sending_or_changing_saved_data(self):
        for interface in (16001, 120107):
            with self.subTest(interface=interface):
                lua = packed_client()
                lua.globals()[b'interface'] = interface
                lua.execute((DUMP + CASES + """
                    function GetBuildInfo() return 'test', '1', 'date', interface end
                    local messages, requests = 0, #calls
                    C_ChatInfo = { SendAddonMessage = function() messages = messages + 1 end }
                    local db = { schemaVersion = F.Data.SCHEMA_VERSION, settings = { clearDealsMinutes = 1 },
                        markets = { private = { history = { ['c:10'] = { dz = '1:1,1' } } } }, chars = {} }
                    local raw = { format = 'FFR1', scans = { { scope = 'private', count = 1, at = 1, rows = 'private' } } }
                    ForeverFlipData, F.db, ForeverFlipRaw = db, db, raw
                    local saved, scans = dump(db), dump(raw)
                    for _, category in ipairs({'smoke','contracts','data','regression','transfer'}) do
                        assert(categories[category], category)
                    end
                    for id in pairs(tests) do check(id) check(id) end
                    assert(messages == 0 and #calls == requests)
                    assert(F.db == db and ForeverFlipData == db and ForeverFlipRaw == raw)
                    assert(saved == dump(db) and scans == dump(raw))
                """).encode())

    def test_missing_optional_contracts_are_blocked(self):
        runtime(open_ah=False).execute(CASES + """
            C_ChatInfo, C_EncodingUtil, GetBuildInfo = nil, nil, nil
            F.QA.registered = function() return nil end
            check('contracts.addon-messages', true, 'addon-messages-unavailable')
            check('contracts.interface', true, 'build-unavailable')
            check('transfer.compression', true, 'codec-unavailable')
            check('smoke.event.player-logout', true, 'event-query-unavailable')
            check('contracts.auction-frame')
            check('smoke.window')
        """)

    def test_injected_failures_reach_the_assertions(self):
        run(CASES + """
            F.Engine.report('synthetic startup fault')
            F.frame:UnregisterEvent('AUCTION_HOUSE_SHOW')
            F.UI.refresh = nil
            C_AuctionHouse.ReplicateItems = nil
            F.Market.net = function() return 2494 end
            F.Share.encode = function() return '' end
            check('smoke.startup-errors', true)
            check('smoke.event.auction-house-show', true)
            check('smoke.event.auction-house-closed')
            check('smoke.window', true)
            check('contracts.auction-api', true)
            check('regression.stack-cut', true)
            check('transfer.scan-roundtrip', true)
        """)

    def test_waiting_can_include_reading_partial_rows(self):
        run(CASES + """
            local checkScan = function(wrong) check('regression.scan-state', wrong) end
            checkScan()
            local job = { state = 'waiting' }
            F.Scan.job = job
            checkScan()
            job.index = 1
            checkScan()
            for _, state in ipairs({ 'reading', 'recovering', 'unread', 'finishing' }) do
                job.state = state
                checkScan()
            end
            job.state = 'unexpected'
            checkScan(true)
            job.state = 'waiting'
            F.Scan.blocking = function() return false end
            checkScan(true)
        """)

    def test_damaged_saved_tables_are_detected_without_repair(self):
        run(CASES + """
            ForeverFlipData = {}
            F.db.schemaVersion = F.Data.SCHEMA_VERSION + 1
            F.db.settings.clearDealsMinutes = 0
            ForeverFlipRaw = { format = 'FFR1', scans = { { scope = 'private', count = -1, at = 20, rows = 'x' } } }
            check('data.roots', true)
            check('data.schema', true)
            check('data.offer-expiry', true)
            check('data.raw-scan-headers', true)
            assert(next(ForeverFlipData) == nil and F.db.schemaVersion == F.Data.SCHEMA_VERSION + 1)
            assert(F.db.settings.clearDealsMinutes == 0 and ForeverFlipRaw.scans[1].count == -1)
            F.db.settings.clearDealsMinutes = 1.5
            check('data.offer-expiry', true)
            F.db.settings.clearDealsMinutes = F.Rules.OPTIONS.clearDealsMinutes.max
            check('data.offer-expiry')
            ForeverFlipRaw.scans = { [2] = {scope = 'private', count = 1, at = 20, rows = 'x'} }
            check('data.raw-scan-headers', true)
            ForeverFlipRaw = nil
            check('data.raw-scan-headers')
        """)
