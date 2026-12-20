"""The modern deal table keeps its visible controls and paints only rows entering a scroll."""
import unittest

from test_addon import runtime


class IncrementalDealsTests(unittest.TestCase):
    def test_one_row_scroll_reuses_the_other_visible_controls(self):
        runtime().execute(
            """
            local F, UI = ForeverFlip, ForeverFlip.UI
            local D = F.Deals
            D.list = {}
            for id = 1, 24 do
                addItem(id, 'Item ' .. id, 100, 'commodity')
                D.list[#D.list + 1] = {
                    key = 'c:' .. id, id = id, kind = 'commodity', mode = 'vendor',
                    qty = 1, cost = id, profit = 10, maxUnit = id, exit = id + 10,
                }
            end
            UI.show('deals:all')
            UI.refreshDeals()
            local tableView = UI.dealTable
            local first = tableView.rows[1]
            local secondKey = tableView.rows[2].key
            local painted = 0
            for _, row in ipairs(tableView.rows) do
                local setText = row.name.SetText
                row.name.SetText = function(self, value)
                    painted = painted + 1
                    return setText(self, value)
                end
            end
            painted = 0
            tableView.bar.forward:Click()
            assert(tableView.offset == 1, tableView.offset)
            assert(painted == 1, 'only the entering deal row is repainted: ' .. painted)
            assert(tableView.rows[#tableView.rows] == first, 'the row pool rotated')
            assert(tableView.rows[1].key == secondKey, tableView.rows[1].key)
            """
        )


if __name__ == "__main__":
    unittest.main()
