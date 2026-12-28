"""Ukrainian is drawn in letters its font has: an English client showed empty squares in their place."""

import re
import struct
import unittest

from test_addon import ADDON, HERE, SETUP, load_lua, lupa, run, toc_files
from test_site_demand import SITE

# Fonts as the client has them. A game font brings a file for every alphabet, but GetFont names only the one
# for the client's language, and a text given that file by SetFont has no other letters.
FONTS = r'''
local function font(name, file)
    local f = { file = file, size = 12 }
    function f:GetFont() return self.file, self.size, '' end
    function f:SetFont(file, size) self.file, self.size, self.alone = file, size, true end
    function f:CopyFontObject(other) self.file, self.size, self.alone = other.file, other.size, other.alone end
    function f:SetTextColor() end
    function f:SetShadowOffset() end
    _G[name] = f
    return f
end
for _, name in ipairs({ 'GameFontNormal', 'GameFontNormalSmall', 'GameFontNormalLarge', 'GameFontHighlight',
    'GameFontHighlightSmall', 'GameFontHighlightLarge', 'GameFontDisable', 'GameFontDisableSmall',
    'GameFontDisableLarge', 'GameTooltipText' }) do
    font(name, 'Fonts\\FRIZQT__.TTF')
end
CreateFont = font
local text = {}
function text:SetFontObject(object)
    self.object, self.font = type(object) == 'string' and _G[object] or object, nil
end
function text:GetFontObject() return rawget(self, 'object') or GameTooltipText end
function text:GetFont()
    local own = rawget(self, 'font')
    if own then return own[1], own[2], own[3] end
    return self:GetFontObject():GetFont()
end
local meta = getmetatable(CreateFrame('Frame'))
local before = meta.__index
meta.__index = function(w, k) return text[k] or before(w, k) end
function squares()
    local out = {}
    for _, w in ipairs(widgets) do
        local said, own, object = rawget(w, 'text'), rawget(w, 'font'), rawget(w, 'object')
        local file = own and own[1] or object and object.alone and object.file
        if type(said) == 'string' and said:find('[\208-\210][\128-\191]') and file and file:find('^Fonts') then
            out[#out + 1] = said
        end
    end
    return table.concat(out, '\n')
end
'''

# What the client's own Cyrillic font draws (Fonts/FRIZQT___CYR.TTF, build 71619). A text with Ukrainian letters in
# a game font is drawn with this file alone, so a middle dot or an arrow in it came out as an empty square.
CLIENT_LETTERS = {code for first, last in (
    (0x20, 0x7E), (0xA0, 0xB6), (0xB8, 0xFF), (0x401, 0x44F), (0x451, 0x45F), (0x490, 0x491), (0x2013, 0x2014),
    (0x2018, 0x201A), (0x201C, 0x201E), (0x2020, 0x2022), (0x2026, 0x2026), (0x2030, 0x2030), (0x2039, 0x203A),
    (0x20AC, 0x20AC), (0x2116, 0x2116), (0x2122, 0x2122)) for code in range(first, last + 1)}

TOOLTIP = SITE[len(SETUP):] + r'''
    measureText = true
    GameTooltip.GetName = function() return 'GameTooltip' end
    GameTooltip.NumLines = function() return #tooltipLines end
    for i = 1, 60 do _G['GameTooltipTextLeft' .. i] = GameTooltip:CreateFontString() end
    GameTooltip.itemLink = link(10)
    tooltipLines = { 'Linen Cloth', 'Sell Price: 8' }
    tooltipCalls[1](GameTooltip)
    local title = GameTooltip.ffBands.head.words
    assert(title:GetText():find('АУКЦІОН АЛЬЯНСУ', 1, true), title:GetText())
    assert(squares() == '', squares())'''


def ukrainian(settings):
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / 'mock.lua')
    lua.execute(FONTS)
    for path in toc_files():
        load_lua(lua, path)
    lua.execute("ForeverFlipData = { settings = { language = 'uk', " + settings + ''' }, introSeen = true }
        fire('ADDON_LOADED', 'ForeverFlip')
        F, UI = ForeverFlip, ForeverFlip.UI
        F.db.settings.mode = 'expert'
        fire('AUCTION_HOUSE_SHOW')
        UI.frame:Show()''')
    lua.execute(SETUP)
    return lua


def letters(path):
    """The characters a TrueType file draws (its cmap table, formats 4 and 12)."""
    data, out = path.read_bytes(), set()

    def words(at, count, kind='H'):
        return struct.unpack_from('>%d%s' % (count, kind), data, at)

    tables = {data[at:at + 4]: words(at + 8, 1, 'I')[0] for at in range(12, 12 + 16 * words(4, 1)[0], 16)}
    cmap = tables[b'cmap']
    for i in range(words(cmap + 2, 1)[0]):
        at = cmap + words(cmap + 8 + 8 * i, 1, 'I')[0]
        if words(at, 1)[0] == 12:
            for group in range(words(at + 12, 1, 'I')[0]):
                first, last, _ = words(at + 16 + 12 * group, 3, 'I')
                out.update(range(first, last + 1))
        elif words(at, 1)[0] == 4:
            n = words(at + 6, 1)[0] // 2
            offsets = at + 16 + 6 * n
            parts = zip(words(at + 16 + 2 * n, n), words(at + 14, n), words(at + 16 + 4 * n, n), words(offsets, n))
            for j, (first, last, shift, offset) in enumerate(parts):
                for code in range(first, last + 1):
                    glyph = words(offsets + 2 * j + offset + 2 * (code - first), 1)[0] if offset else code + shift
                    if glyph & 0xFFFF:
                        out.add(code)
    return out


def texts():
    """The characters of the quoted texts in each file of the addon, without those in comments."""
    out = {}
    for path in ADDON.rglob('*.lua'):
        if 'Libs' not in path.parts:
            code = re.sub(r'^\s*--.*$', '', path.read_text(encoding='utf-8'), flags=re.M)
            found = ''.join(re.findall(r'"((?:[^"\\\n]|\\.)*)"', code))
            out[path.name] = {c for c in found if ' ' <= c < '\u3000'}  # over it: words read from Asian clients
    return out


class UkrainianLettersTests(unittest.TestCase):
    LOOKS = {'modern': '', 'warcraft': "look = 'warcraft'", 'classic': 'classicUI = true'}

    def test_the_title_of_the_tooltip(self):
        for look, settings in self.LOOKS.items():
            with self.subTest(look=look):
                ukrainian(settings).execute(TOOLTIP)

    def test_every_page(self):
        for look, settings in self.LOOKS.items():
            with self.subTest(look=look):
                ukrainian(settings).execute(r'''
                for _, page in ipairs({ 'deals:all', 'shop', 'sell', 'advisor', 'analytics', 'settings' }) do
                    UI.show(page)
                    UI.refresh()
                end
                for _, page in ipairs(UI.win and { 'buy', 'sell', 'mine' } or {}) do UI.win.show(page) end
                assert(squares() == '', squares())''')

    def test_the_games_font_has_every_character_of_the_texts(self):
        missing = {(name, c) for name, used in texts().items() for c in used if ord(c) not in CLIENT_LETTERS}
        # Util.lua holds the letters of other languages for names, and the long minus (T.minus) is for the
        # addon's own fonts.
        self.assertEqual({(name, c) for name, c in missing if not (name == 'Util.lua' and c.isalpha())},
                         {('UITheme.lua', '−')})

    def test_the_addons_fonts_have_every_character_of_its_texts(self):
        used = set('\u00a0').union(*texts().values())
        self.assertTrue({'ґ', 'Є', 'ї', '•', '−'} <= used)
        for path in sorted((ADDON / 'Media').glob('*.ttf')):
            with self.subTest(font=path.name):
                have = letters(path)
                self.assertEqual([c for c in sorted(used) if ord(c) not in have], [])

    def test_a_long_text_is_cut_between_letters(self):
        run('''local cut = ForeverFlip.Util.cut
        assert(cut('Ціна', 8) == 'Ціна' and cut('Ціна', 7) == 'Цін' and cut('Ціна', 6) == 'Цін')
        assert(cut('Price', 3) == 'Pri' and cut('', 3) == '' and cut('Ц', 1) == '')''')


if __name__ == '__main__':
    unittest.main()
