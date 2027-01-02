"""Use the client labels once a game build, separately from the player's preferred duration."""
import unittest

from test_startup_steps import client


START = """
local F=ForeverFlip
local C, T, M=F.Compat, F.Trade, F.Market
local hours=T.DURATION_HOURS
local labels,reads={},0
local interface=16001
GetBuildInfo=function() return '1.60.1','71542','',interface end
local mt=getmetatable(_G) or {}
local prior=mt.__index
mt.__index=function(t,k)
    if type(k)=='string' and k:find('^AUCTION_DURATION_') then
        reads=reads+1
        return labels[k]
    elseif prior then return prior(t,k) end
end
setmetatable(_G,mt)
local function set(a,b,c)
    labels.AUCTION_DURATION_ONE,labels.AUCTION_DURATION_TWO,labels.AUCTION_DURATION_THREE=a,b,c
end
local function login(saved)
    ForeverFlipData={settings={auctionDurations=saved,duration=1}}
    fire('ADDON_LOADED','ForeverFlip')
    return F.db.settings
end
local function check(a,b,c)
    assert(T.DURATION_HOURS==hours and hours[1]==a and hours[2]==b and hours[3]==c)
    assert(C.auctionHours(1)==a and C.auctionHours(2)==b and C.auctionHours(3)==c)
    assert(C.auctionHours(0)==nil and C.auctionHours(4)==nil)
    assert(C.maxAuctionHours()==c and M.MAX_LISTING_HOURS==c)
    assert(M.env.durationHours(3)==c)
end
"""


class AuctionDurations(unittest.TestCase):
    def test_setup_uses_a_complete_triple_once(self):
        client().execute(START + """
        set('6 h','18 Hours','36 hours')
        local s=login()
        check(6,18,36)
        assert(s.duration==1 and reads==3)
        assert(s.auctionDurations.forever[3]==36 and not s.auctionDurations.retail)
        set('2 h','8 h','24 h')
        fire('PLAYER_ENTERING_WORLD',true)
        fire('ADDON_LOADED','Blizzard_AuctionHouseUI')
        fire('AUCTION_HOUSE_SHOW')
        for i=1,1000 do check(6,18,36) end
        assert(reads==3)
        F.Data.resetSettings(F.db)
        assert(F.db.settings.auctionDurations.forever[3]==36)
        """)

    def test_existing_settings_and_client_families(self):
        client().execute(START + """
        interface=120107
        set('12 h','24 h','2 days')
        local s=login({forever={2,8,24}})
        check(12,24,48)
        assert(reads==3 and s.auctionDurations.forever[3]==24 and s.auctionDurations.retail[3]==48)
        """)
        client().execute(START + """
        interface=120107
        set('2 h','8 h','24 h')
        local s=login({forever={2,8,24},retail={6,18,36,build='1.60.1.71542'}})
        check(6,18,36)
        fire('PLAYER_ENTERING_WORLD',true)
        fire('AUCTION_HOUSE_SHOW')
        assert(reads==0 and s.auctionDurations.retail[3]==36)
        """)

    def test_a_new_game_build_reads_the_labels_again(self):
        # Saved by an earlier build, or by a version that did not write the build down.
        for saved in ("{2,8,24,build='1.60.1.71000'}", '{2,8,24}'):
            with self.subTest(saved=saved):
                client().execute(START + """
                set('12 h','24 h','48 h')
                local s=login({forever=""" + saved + """,retail={12,24,48}})
                check(12,24,48)
                assert(reads==3 and s.auctionDurations.forever.build=='1.60.1.71542')
                assert(s.auctionDurations.retail[3]==48 and not s.auctionDurations.retail.build)
                fire('PLAYER_ENTERING_WORLD',true)
                fire('AUCTION_HOUSE_SHOW')
                assert(reads==3,'once a build')
                """)

    def test_labels_a_new_build_cannot_be_read_from_leave_the_saved_hours(self):
        client().execute(START + """
        set('Short','Medium','Long')
        local s=login({forever={6,18,36,build='1.60.1.71000'}})
        check(6,18,36)
        assert(s.auctionDurations.forever[3]==36 and s.auctionDurations.forever.build=='1.60.1.71000')
        set('2 h','8 h','24 h')
        fire('AUCTION_HOUSE_SHOW')
        check(2,8,24)
        assert(s.auctionDurations.forever.build=='1.60.1.71542')
        """)

    def test_late_labels_retry_on_the_next_event(self):
        client().execute(START + """
        local s=login({forever={2,2,24},retail={12,24,48}})
        check(2,8,24)
        set('2 ч.', '8 часов', '48 min')
        fire('PLAYER_ENTERING_WORLD',true)
        local failed=reads
        fire('PLAYER_ENTERING_WORLD',false)
        fire('ADDON_LOADED','Unrelated')
        assert(reads==failed and s.auctionDurations.forever[2]==2)
        set('2 ч.', '8 часов', '36 часов')
        fire('ADDON_LOADED','Blizzard_AuctionHouseUI')
        check(2,8,36)
        assert(reads==failed+3 and s.auctionDurations.forever[2]==8)
        assert(s.auctionDurations.retail[3]==48)
        """)

    def test_no_build_or_unreadable_labels_never_save_a_guess(self):
        client().execute(START + """
        interface=nil
        set('2 h','8 h','24 h')
        local s=login()
        assert(not s.auctionDurations and reads==0)
        interface=120107
        set('12 Std.','24 Stunden','1 Tag')
        fire('PLAYER_ENTERING_WORLD',true)
        check(12,24,48)
        assert(not s.auctionDurations)
        set('12 Std.','24 Stunden','2 Tage')
        fire('AUCTION_HOUSE_SHOW')
        assert(s.auctionDurations.retail[3]==48 and not s.auctionDurations.forever)
        """)

    def test_label_units_and_saved_data_validation(self):
        for labels in [('2 год', '8\u00a0годин', '24 години'), ('2 horas', '8 horas', '24 horas'),
                       ('2小时', '8小时', '24小时'), ('2시간', '8시간', '24시간'),
                       ('2 heures', '8 heures', '1 jour')]:
            with self.subTest(labels=labels):
                client().execute(START + """
                set(...)
                local s=login('invalid')
                check(2,8,24)
                assert(s.auctionDurations.forever[3]==24)
                """, *labels)
        for label in ('24', '2 h 30 min', '48:00', '12–48 h', 24, '8 h', '4 h', '48 min',
                      '24.5 hours', 'Short', '0 h', '', None, '999999999 h'):
            with self.subTest(label=label):
                client().execute(START + """
                set('2 h','8 h',...)
                local s=login()
                check(2,8,24)
                assert(not s.auctionDurations)
                """, label)
