"""Prices typed or pasted with a comma: 1,250g is how the addon writes 1250 gold, and 1,5g is how many
players type one gold fifty."""

import unittest

from test_addon import SETUP, run

PARSE = SETUP + """local F = ForeverFlip
local U = F.Util
local function is(text, copper)
    local got = U.parseMoney(text)
    assert(got == copper, text .. ' reads as ' .. tostring(got) .. ', not ' .. tostring(copper))
end
"""


class ThousandsTests(unittest.TestCase):
    def test_a_comma_before_three_digits_groups_thousands(self):
        run(PARSE + """is('1,250g', 12500000); is('12,250g', 122500000); is('1,250,000g', 12500000000)
        is('1,250g 20s 5c', 12502005); is('1,250', 125000); is('1,250.5g', 12505000)""")

    def test_any_other_comma_is_still_a_decimal_point(self):
        run(PARSE + """is('1,5g', 15000); is('12,5', 1250); is('1,25g', 12500); is('0,125g', 1250)
        is('1.250g', 12500); is('1,2500g', 12500); is('1250,5g', 12505000)
        assert(U.parseMoney('1,25,000g') == nil, 'not a number in either way of writing')""")

    def test_every_price_the_addon_writes_is_read_back(self):
        run(PARSE + """for _, copper in ipairs({ 1, 99, 100, 12345, 9999999, 10000000, 12500000, 12502005, 99999999,
            1234567890, 10000000000 }) do
            local shown = U.exactMoney(copper):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
            is(shown, copper)
            is(U.plainMoney(copper), copper)
        end""")

    def test_the_filter_and_the_settings_read_the_same_price(self):
        run(PARSE + """assert(F.DealFilter.parse('cost<1,250g').terms[1].limit == 12500000)
        assert(F.Rules.read('spendShare', 'exact', '1,250') == 12500000)
        assert(F.Rules.read('minProfit', 'exact', '1,250g') == 12500000)
        assert(F.Rules.read('minROI', 'percent', '12,5 %') == .125)""")


if __name__ == "__main__":
    unittest.main()
