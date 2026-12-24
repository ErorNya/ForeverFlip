"""What the addon says by itself: auction letters about to be deleted, and an account the game keeps
out of the auction house."""
import unittest

from test_addon import SETUP, run

MAIL = SETUP + '''local F, E = ForeverFlip, ForeverFlip.Engine
local said = {}
F.Log.say = function(text) said[#said + 1] = text end
local c = F.Data.char(F.db, E.owner())
local function letter(days, more)
    local m = { sender = 'Auction House', subject = 'Auction expired: Silk Bag', items = 1, days = days }
    for k, v in pairs(more or {}) do m[k] = v end
    return m
end
local function visit(...)
    inbox = { ... }
    fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE'); fire('MAIL_CLOSED')
    said = {}
end
local function login(first)
    fire('PLAYER_ENTERING_WORLD', first, not first)
    run(10)
    return table.concat(said, '\\n')
end
'''


class MailDeadlineTests(unittest.TestCase):
    def test_the_earliest_deletion_is_kept_and_said_at_login(self):
        run(MAIL + '''visit(letter(20.5), letter(4.5), letter(1, { sender = 'Friend', subject = 'Hi' }))
        assert(c.mailEnds == now + 4.5 * 86400, tostring(c.mailEnds))
        assert(not login(true):find('deleted'), 'more than three days are left')
        now = now + 2 * 86400
        local text = login(true)
        assert(text:find('deleted', 1, true) and text:find('2.5 days', 1, true), text)
        said = {}
        assert(login(false) == '', 'a reload or a loading screen says nothing')''')

    def test_other_characters_are_named(self):
        run(MAIL + '''local other = F.Data.char(F.db, 'Forever-Zug')
        other.mailEnds = now + 86400
        assert(login(true):find('Zug', 1, true), table.concat(said))''')

    def test_an_emptied_mailbox_has_no_deadline(self):
        run(MAIL + '''visit(letter(2))
        assert(c.mailEnds)
        visit()
        assert(c.mailEnds == nil and login(true) == '')''')

    def test_a_missing_time_is_unknown(self):
        run(MAIL + '''visit(letter(nil))
        assert(c.mailEnds == nil and login(true) == '')''')

    def test_a_passed_deadline_is_dropped(self):
        run(MAIL + '''visit(letter(2))
        now = now + 3 * 86400
        assert(login(true) == '' and c.mailEnds == nil)''')


class LimitedAccountTests(unittest.TestCase):
    def test_a_trial_account_is_told_why_nothing_opens(self):
        run(MAIL + '''fire('AUCTION_HOUSE_CLOSED')
        local visits = E.visit
        GameLimitedMode_IsActive = function() return true end
        AuctionHouseFrame = nil
        fire('AUCTION_HOUSE_SHOW'); fire('AUCTION_HOUSE_CLOSED')
        assert(#said == 1 and said[1]:find('Free Trial', 1, true), table.concat(said, '|'))
        assert(E.visit == visits and not F.UI.awaitingHouse, 'no window waits for a house that never comes')
        fire('AUCTION_HOUSE_SHOW')
        assert(#said == 1, 'said once')''')


if __name__ == '__main__':
    unittest.main()
