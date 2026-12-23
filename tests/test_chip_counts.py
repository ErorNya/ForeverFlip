"""The counts in the tabs of Deals stay where they are while a scan changes them.

The client keeps a frame's width as a rounded number, so it is a hair off the one the layout asked for.
A tab exactly as wide as its text then had its gaps closed by one redraw and opened by the next."""
import unittest

from test_addon import run


CHIPS = """
local F, UI = ForeverFlip, ForeverFlip.UI
local T = UI.theme
F.db.settings.autoVerify, F.db.settings.autoScan, F.db.settings.sniper = false, false, false
measureText = true
local room = 1013
function UI.chipBar:GetWidth() return room end
UI.show('deals:all')
local rows = {}
for _, chip in ipairs(UI.chips) do
    local row = chip.row
    rows[#rows + 1] = row
    local function place(region)
        function region:SetPoint(point, _, _, x) if point ~= 'RIGHT' then self.x = x end end
    end
    place(row); place(row.label)
    if row.ffNavIcon then place(row.ffNavIcon) end
    T.chipCount(row, 0)
    place(row.ffBadge.text)
    function row:GetWidth() return (self.width or 0) + nudge end
end
nudge = 0
local function set(counts)
    for i, row in ipairs(rows) do T.chipCount(row, counts[i]) end
    UI.layoutChips(UI.chips)
end
local function shape()
    local out = {}
    for _, row in ipairs(rows) do
        out[#out + 1] = string.format('%s %.2f+%.2f icon %.2f caption %.2f count %.2f', row.id, row.x, row.width,
            row.ffNavIcon and row.ffNavIcon.x or -1, row.label.x, row.ffBadge.text.x)
    end
    return table.concat(out, '\\n')
end
UI.layoutChips(UI.chips, true)
"""


class ChipCountTests(unittest.TestCase):
    def test_a_rounded_width_does_not_move_the_counts(self):
        run("nudge = 0" + CHIPS + """
        set({328, 91, 82, 6, 339, 7, 0, 0, 0})
        local before = shape()
        for _, off in ipairs({-0.0004, 0.0004, -0.2, 0}) do
            nudge = off
            set({328, 91, 82, 6, 339, 7, 0, 0, 0})
            assert(shape() == before, off .. '\\n' .. before .. '\\n--\\n' .. shape())
            set({327, 92, 81, 5, 338, 8, 1, 2, 3})
            assert(shape() == before, off .. '\\n' .. before .. '\\n--\\n' .. shape())
        end
        """)

    def test_a_count_with_more_digits_moves_neither_its_caption_nor_the_other_tabs(self):
        run("nudge = 0" + CHIPS + """
        set({0, 0, 0, 0, 0, 0, 0, 0, 0})
        local before = shape()
        for _, counts in ipairs({
            {9, 1, 0, 0, 8, 0, 0, 0, 0}, {10, 2, 0, 0, 8, 0, 0, 0, 0}, {99, 45, 10, 1, 43, 0, 0, 0, 0},
            {100, 45, 11, 1, 43, 0, 0, 0, 0}, {341, 101, 99, 12, 129, 10, 1, 0, 0}, {99, 9, 9, 9, 9, 9, 9, 9, 9},
        }) do
            set(counts)
            assert(shape() == before, before .. '\\n--\\n' .. shape())
        end
        """)

    def test_the_fourth_digit_makes_room_once_and_keeps_it(self):
        run("nudge = 0" + CHIPS + """
        set({999, 1, 1, 1, 1, 1, 1, 1, 1})
        local before = shape()
        set({1000, 1, 1, 1, 1, 1, 1, 1, 1})
        local after = shape()
        for i, row in ipairs(rows) do
            local count = row.ffBadge.text
            assert(count.x + #count:GetText() * 5.7 <= row.width, row.id)
        end
        set({999, 1, 1, 1, 1, 1, 1, 1, 1})
        assert(shape() == after, 'the place stays for the next time')
        """)

    def test_a_narrow_window_keeps_every_count_and_caption(self):
        # Without the room for three digits everywhere the tabs hold the most digits seen.
        run("nudge = 0" + CHIPS + """
        local need = 0
        for _, row in ipairs(rows) do need = need + T.chipWidth(row) + 3.5 end
        set({328, 91, 82, 6, 339, 7, 0, 0, 0})
        for _, width in ipairs({need - 40, need - 90}) do
            room = width
            set({328, 91, 82, 6, 339, 7, 0, 0, 0})
            local before, right = shape(), 0
            for i, row in ipairs(rows) do
                assert(row.x >= right - .001, row.id)
                right = row.x + row.width
                local count = row.ffBadge.text
                assert(count.x + #count:GetText() * 5.7 <= row.width + .001, row.id)
            end
            assert(right <= room + .001, right .. ' of ' .. room)
            set({99, 9, 82, 6, 100, 7, 0, 0, 1})
            assert(shape() == before, before .. '\\n--\\n' .. shape())
        end
        """)

    def test_a_count_that_fits_its_place_lays_nothing_out_again(self):
        run("nudge = 0" + CHIPS + """
        set({328, 91, 82, 6, 339, 7, 0, 0, 0})
        local moved = 0
        for _, row in ipairs(rows) do
            for _, region in ipairs({row, row.label, row.ffBadge.text}) do
                function region:SetPoint() moved = moved + 1 end
            end
        end
        set({329, 92, 83, 7, 340, 8, 1, 1, 1})
        assert(rows[1].ffBadge.text:GetText() == '329')
        assert(moved == 0, moved .. ' points set')
        """)


if __name__ == "__main__":
    unittest.main()
