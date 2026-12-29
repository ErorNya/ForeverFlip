"""Checks the real saved data against rules the made-up data of the tests cannot break.

Reads saved data and the installed community and official price packs in the simulator without writing.
A language of gear names that matched no lot filled the Deals page with finds that vanished at their
check; no test could see it, because no test holds your data.

    python tools/check_savedata.py [game folder]     default: FF_GAME / ff.game, as devflow.py

Exit code 1 when a rule is broken. The times are this PC's in the simulator: compare runs, not frames.
"""

from __future__ import annotations

import pathlib
import re
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "tests"))
import devflow  # noqa: E402
import savedata  # noqa: E402
from saved_literals import Reader, add_encoding, price_pack  # noqa: E402

# Milliseconds. Logging in and out may take a moment; one frame of the shared import may not.
BUDGET = {"login": 700, "import frame": 100, "logout": 2500}


def client_locale(game: pathlib.Path) -> str:
    config = game / "WTF" / "Config.wtf"
    if config.is_file():
        found = re.search(r'SET textLocale "(\w+)"', config.read_text(encoding="utf-8", errors="replace"))
        if found:
            return found.group(1)
    return "enUS"


def played_locale(data: dict, game: pathlib.Path, notes: list[str]) -> str:
    """The language this account was last played in: Config.wtf holds one for all accounts."""
    client = client_locale(game)
    saved = data[b"ForeverFlipData"]
    played = saved.get(b"gearLocale") if isinstance(saved, dict) else None
    if not isinstance(played, bytes) or not re.fullmatch(rb"[a-z]{2}[A-Z]{2}", played):
        return client
    locale = played.decode()
    if locale != client:
        notes.append(f"last played in {locale}, the game is set to {client}: read as {locale}. "
                     "In another language the addon learns the gear names again from the next scans")
    return locale


def check(game: pathlib.Path, saved: pathlib.Path) -> tuple[list[str], list[str]]:
    """(what was found, what is wrong) for one account's saved data."""
    from lupa import lua51
    from test_addon import toc_files

    notes: list[str] = []
    broken: list[str] = []
    shared = None
    try:
        for name in ("ForeverFlip_Shared", "ForeverFlip_Official"):
            pack = game / "Interface" / "AddOns" / name / "Data.lua"
            if pack.is_file():
                shared = price_pack(pack, shared)
                notes.append(f"loaded {name}")
        name = "ForeverFlip.lua"
        notes.append(f"saved data: {saved.stat().st_size / 1048576:.1f} MB")
        start = time.perf_counter()
        data = Reader(saved).assignments(b"ForeverFlipData", b"ForeverFlipRaw")
        notes.append(f"reading the file: {1000 * (time.perf_counter() - start):.0f} ms")
    except (ValueError, KeyError, TypeError, OverflowError, AttributeError) as error:
        return notes, [f"{name} has an unsupported data format ({type(error).__name__})"]
    if b"ForeverFlipData" not in data:
        return notes, ["the file holds no ForeverFlipData"]
    locale = played_locale(data, game, notes)

    lua = lua51.LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    lua.execute((HERE.parent / "tests" / "mock.lua").read_text(encoding="utf-8"))
    add_encoding(lua)
    if shared is not None:
        lua.globals().ForeverFlipShared = lua.table_from(shared, recursive=True)
    for path in toc_files():
        lua.execute(path.read_text(encoding="utf-8"))
    for key in list(data):
        lua.globals()[key] = lua.table_from(data.pop(key), recursive=True)
    del shared

    def timed(name: str, code: str) -> None:
        start = time.perf_counter()
        lua.execute(code)
        took = 1000 * (time.perf_counter() - start)
        notes.append(f"{name}: {took:.0f} ms")
        if took > BUDGET.get(name, float("inf")):
            broken.append(f"{name} took {took:.0f} ms, over the budget of {BUDGET[name]} ms")

    lua.globals().CLIENT_LOCALE = locale
    lua.globals().debugprofilestop = lambda: time.perf_counter() * 1000
    lua.execute("""
        GetLocale = function() return CLIENT_LOCALE end
        local newest = 0
        for scope, market in pairs(ForeverFlipData.markets or {}) do
            local last = market.last
            if last and (last.at or 0) > newest then
                newest, HOUSE = last.at, scope
            end
        end
        -- Import checks use the realm as well as the house. The mock realm would
        -- reject otherwise valid prices for the player's own auction houses.
        local realm = HOUSE and HOUSE:match("^(.+)%-[^%-]+$")
        if realm then
            local name, hc = realm:gsub(" %(HC%)$", "")
            GetRealmName = function() return name end
            ForeverFlip.Engine.hardcore = function() return hc > 0 end
        end
        if ForeverFlipShared then
            newest = math.max(newest, ForeverFlipShared.generated or 0)
            for _, at in pairs(ForeverFlipShared.official or {}) do
                newest = math.max(newest, at)
            end
        end
        if newest > 0 then now = newest end
    """)
    timed("login", "fire('ADDON_LOADED', 'ForeverFlip'); if HOUSE then ForeverFlip.Engine.scope = function() return HOUSE end end")

    # The game starts the import from a login task once every addon has loaded (the price packs
    # load after Forever Flip): here the packs are already read, so it starts now.
    lua.execute("ForeverFlip.Raw.startImport()")

    worst = 0.0
    for _ in range(20000):
        if not lua.eval("ForeverFlip.Raw.job ~= nil"):
            break
        start = time.perf_counter()
        lua.execute("ForeverFlip.Raw.step()")
        worst = max(worst, 1000 * (time.perf_counter() - start))
    if lua.eval("ForeverFlip.Raw.job ~= nil"):
        broken.append("shared import did not finish in 20000 frames")
    notes.append(f"shared import, slowest frame: {worst:.0f} ms")
    if worst > BUDGET["import frame"]:
        broken.append(f"a frame of the shared import took {worst:.0f} ms, over {BUDGET['import frame']} ms")

    # The house of the newest scan, as the client plays it now; another one may have been scanned
    # with the client in another language. So may the newest scan itself, when the language changed
    # after it: then the present one knows no more of its gear (`own`) than tooltips taught since.
    lua.execute("if HOUSE then ForeverFlip.Scan.restore(HOUSE) end")
    result = lua.eval("""(function()
        local F, U = ForeverFlip, ForeverFlip.Util
        local out = {}
        for scope, market in pairs(ForeverFlipData.markets or {}) do
            local history, last = market.history or {}, market.last
            local entries, foreign, fresh, own = 0, 0, 0, 0
            for key, h in pairs(history) do
                entries = entries + 1
                local newest = last and h.scan and h.scan.at == last.at
                if U.otherLanguage(key) then
                    foreign = foreign + 1
                    fresh = fresh + (newest and 1 or 0)
                end
                local gear = newest and tonumber(key:match("^g:(%d+):"))
                if gear and (not U.otherLanguage(key) or (ForeverFlipData.gearEndings or {})[gear]) then
                    own = own + 1
                end
            end
            -- What the Deals page would list. A vendor deal needs no history: the merchant's price.
            local deals, unknown = 0, {}
            if scope == HOUSE then
                for _, d in ipairs(F.Deals.list) do
                    deals = deals + 1
                    local h = history[d.key]
                    if d.mode == "flip" and not (h and (h.scan or h.community or h.shared)) then
                        unknown[#unknown + 1] = d.key
                    end
                end
            end
            out[#out + 1] = { scope = scope, entries = entries, foreign = foreign, fresh = fresh, own = own,
                current = scope == HOUSE, deals = deals, unknown = #unknown, unknownKey = unknown[1] }
        end
        table.sort(out, function(a, b) return a.scope < b.scope end)
        return out
    end)()""")

    before = {}
    for i in range(1, len(result) + 1):
        m = result[i]
        before[m.scope] = m.entries
        notes.append(f"{m.scope}: {m.entries} price entries, "
                     f"{m.foreign} gear entries in another language (ignored)"
                     + (f", {m.deals} deals listed" if m.current else ""))
        if m.current and m.fresh > 10 * m.own:
            notes.append(f"{m.scope}: the newest scan was made in another language, so its {m.fresh} gear entries "
                         f"wait for a scan in {locale}")
        elif m.current and m.fresh:
            broken.append(f"{m.scope}: {m.fresh} gear entries of the newest scan are not in the client's "
                          f"language ({locale})")
        if m.unknown:
            broken.append(f"{m.scope}: {m.unknown} resale deals have no price data, for example {m.unknownKey}")
    # The client chunks history before checking the constant limit. Calling fitSave
    # alone would discard records which fit comfortably in chunks.
    lua.execute("""
        local D = ForeverFlip.Data
        local fit = D.fitSave
        D.fitSave = function(...)
            savedConstants, droppedItems = fit(...)
            return savedConstants, droppedItems
        end
    """)
    timed("logout", "fire('PLAYER_LOGOUT')")
    count, dropped = lua.globals().savedConstants, lua.globals().droppedItems
    if count is None or dropped is None:
        return notes, broken + ["logout did not finish checking the save"]
    notes.append(f"logout saved {count} constants and dropped {dropped} items")
    limit = lua.eval("ForeverFlip.Data.SAVE_LIMIT")
    if count > limit:
        broken.append(f"{count} saved constants, over the {limit} the addon keeps")
    if dropped:
        broken.append(f"logout dropped {dropped} price entries")
    opened, after, unread = lua.execute("""
        local D = ForeverFlip.Data
        local opened = D.openChunks(ForeverFlipData)
        local after, unread = {}, 0
        for scope, market in pairs(ForeverFlipData.markets) do
            local n = 0
            for _ in pairs(market.history or {}) do n = n + 1 end
            after[scope] = n
            unread = unread + D.unreadChunks(market)
        end
        return opened, after, unread
    """)
    notes.append(f"reopened {opened} price entries from chunks, {unread} unread chunks")
    if unread:
        broken.append(f"could not reopen {unread} history chunks")
    for scope, entries in before.items():
        if after[scope] != entries:
            broken.append(f"{scope}: {entries} price entries before logout, {after[scope]} after reopening")
    return notes, broken


def main(args: list[str]) -> int:
    game = pathlib.Path(args[0]) if args else devflow.game_folder()
    if not game:
        print("WoW Forever not found (set FF_GAME or git config ff.game)")
        return 1
    files = savedata.active_files(game)
    if not files:
        print("no saved Forever Flip data found under", game / "WTF")
        return 1
    failed = 0
    for saved in files:
        print(f"account {saved.parent.parent.name}")
        notes, broken = check(game, saved)
        for line in notes:
            print("  " + line)
        for line in broken:
            print("  BROKEN: " + line)
        failed += len(broken)
    print("all rules hold" if not failed else f"{failed} rule(s) broken")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
