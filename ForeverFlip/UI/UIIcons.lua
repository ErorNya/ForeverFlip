-- Written by tools/icons/render.mjs: the cell of each line icon in Media/Codex-icons.tga, counted
-- from 0, left to right and top to bottom, 8 cells of 64 px a row.
ForeverFlip.UI.ICONS = {
    ["arrow-down"] = 0,
    ["arrow-up"] = 1,
    ["calendar-days"] = 2,
    ["chart-no-axes-column-increasing"] = 3,
    ["check"] = 4,
    ["chevron-down"] = 5,
    ["chevron-left"] = 6,
    ["chevron-right"] = 7,
    ["chevron-up"] = 8,
    ["circle"] = 9,
    ["clock"] = 10,
    ["coins"] = 11,
    ["crosshair"] = 12,
    ["dot"] = 13,
    ["eye-off"] = 14,
    ["gavel"] = 15,
    ["hammer"] = 16,
    ["house"] = 17,
    ["layers"] = 18,
    ["layout-grid"] = 19,
    ["lightbulb"] = 20,
    ["minus"] = 21,
    ["package"] = 22,
    ["refresh-cw"] = 23,
    ["scan-search"] = 24,
    ["search"] = 25,
    ["settings"] = 26,
    ["shopping-bag"] = 27,
    ["shopping-cart"] = 28,
    ["sparkles"] = 29,
    ["star"] = 30,
    ["store"] = 31,
    ["tag"] = 32,
    ["target"] = 33,
    ["trending-up"] = 34,
    ["upload"] = 35,
    ["x"] = 36,
    ["coin-gold"] = 37,
    ["coin-silver"] = 38,
    ["coin-copper"] = 39,
    ["wallet"] = 40,
    ["list"] = 41,
    ["split"] = 42,
    ["time-buy"] = 43,
    ["time-sell"] = 44,
    ["swing"] = 45,
    ["expert"] = 46,
    ["down"] = 47,
    ["route"] = 48,
    ["sprout"] = 49,
    ["swords"] = 50,
    ["book"] = 51,
    ["filter"] = 52,
    ["favorite"] = 53,
    ["ascending"] = 54,
    ["descending"] = 55,
    ["slot"] = 56,
}

-- Pick the nearest prefiltered mask for the physical width of a control.
local masks = {
    [12] = { 29, 46 },
    [14] = { 46, 46 },
    [16] = { 44, 26 },
    [20] = { 42, 2 },
    [22] = { 2, 40 },
    [36] = { 2, 2 },
}
local coins = {
    { 9, 355, 309, 64 },
    { 10, 343, 309, 64 },
    { 11, 372, 290, 64 },
    { 12, 358, 290, 64 },
    { 13, 343, 294, 64 },
    { 14, 368, 305, 64 },
    { 15, 444, 492, 21 },
    { 16, 381, 492, 21 },
    { 18, 402, 471, 21 },
    { 20, 321, 295, 64 },
    { 24, 355, 260, 64 },
    { 32, 321, 260, 64 },
}

function ForeverFlip.UI.iconPixels(n, width)
    local x, y = n % 8 * 64, math.floor(n / 8) * 64
    if n >= 37 and n <= 39 then
        local slot = coins[#coins]
        -- The next cell up: a coin drawn a little smaller than its cell stays sharp, one stretched
        -- to a fraction of a pixel more than its cell blurred in the tables at 80% and 117% scale.
        local pixels = math.ceil(width - 0.05)
        for _, candidate in ipairs(coins) do
            if candidate[1] >= pixels then
                slot = candidate
                break
            end
        end
        local size = slot[1]
        return slot[2] + (n - 37) * slot[4], slot[3], size
    end
    local size = width > 25 and 36 or math.max(12, math.min(22, math.floor(width / 2 + 0.5) * 2))
    if size == 18 then
        return 66 + n % 21 * 21, 450 + math.floor(n / 21) * 21, 18
    end
    local slot = masks[size]
    return x + slot[1], y + slot[2], size
end

-- The cell of each mark in Media/Codex-marks.tga, eight cells a row, and its sizes in a cell.
ForeverFlip.UI.MARKS = {
    ["arrow-up-right"] = 0,
    ["bell"] = 1,
    ["keyboard"] = 2,
    ["database"] = 3,
    ["book-open"] = 4,
    ["plus"] = 5,
    ["info"] = 6,
    ["download"] = 7,
    ["monitor"] = 8,
    ["mail"] = 9,
    ["chat"] = 10,
    ["sound"] = 11,
    ["eye"] = 12,
    ["discord"] = 13,
    ["github"] = 14,
    ["x"] = 15,
    ["shopping-cart"] = 16,
    ["tag"] = 17,
    ["gavel"] = 18,
    ["layers"] = 19,
    ["house"] = 20,
    ["coins"] = 21,
    ["lightbulb"] = 22,
    ["chart-no-axes-column-increasing"] = 23,
    ["settings"] = 24,
    ["search"] = 25,
    ["crosshair"] = 26,
    ["check"] = 27,
    ["chevron-right"] = 28,
    ["chevron-left"] = 29,
    ["chevron-down"] = 30,
    ["trending-up"] = 31,
    ["wallet"] = 32,
    ["shopping-bag"] = 33,
    ["layout-grid"] = 34,
    ["upload"] = 35,
    ["filter"] = 36,
    ["clock"] = 37,
    ["refresh-cw"] = 38,
    ["sparkles"] = 39,
    ["hammer"] = 40,
    ["time-buy"] = 41,
    ["time-sell"] = 42,
    ["pickaxe"] = 43,
    ["map"] = 44,
}
local markSizes = {
    { 12, 19, 51 },
    { 14, 19, 36 },
    { 16, 1, 36 },
    { 20, 36, 28 },
    { 24, 36, 1 },
    { 32, 1, 1 },
}

function ForeverFlip.UI.markPixels(n, width)
    local slot = markSizes[#markSizes]
    for _, candidate in ipairs(markSizes) do
        if candidate[1] >= width - 1 then
            slot = candidate
            break
        end
    end
    return n % 8 * 64 + slot[2], math.floor(n / 8) * 64 + slot[3], slot[1]
end

-- The wordmark on the same sheet: width, x and y of each size.
ForeverFlip.UI.WORDMARKS = {
    { 120, 300, 492 },
    { 152, 316, 470 },
    { 180, 316, 438 },
    { 228, 1, 470 },
    { 304, 1, 438 },
    { 436, 1, 392 },
}
