"""Saved files as each release writes them, for tests/test_release_saves.py.

    python tools/release_saves.py v3.6.0 v3.7.0

Each tag is unpacked into a temporary folder, its own simulated auction house plays four ticks and
logs out, and ForeverFlipData goes to tests/saves/<version>.lua.gz with a few counts the test compares
after today's code has opened the file. Add the new version after each release.
"""

import gzip
import io
import json
import pathlib
import subprocess
import sys
import tarfile
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SAVES = ROOT / "tests" / "saves"

# Runs inside the release's own tests folder.
PLAY = '''
import json, sys
sys.path.insert(0, ".")
import test_simulation as sim
from test_addon import runtime
lua = runtime()
if hasattr(sim, "load_lua"):
    sim.load_lua(lua, sim.HERE / "sim.lua")
else:
    lua.execute((sim.HERE / "sim.lua").read_text(encoding="utf-8"))
values = dict(seed=11, ticks=4, commodities=12, items=6, gear=4, start=400, perTick=80, buyers=60, chaos=0)
lua.execute(sim.SESSION % values)
lua.execute("ForeverFlip.db.settings.minProfit = 777")
counts = lua.eval("""(function()
    local F = ForeverFlip
    local c = F.Data.char(F.db, F.Engine.owner())
    local stock, items, priced = 0, 0, 0
    for _, p in pairs(c.positions) do stock = stock + p.qty end
    for _, market in pairs(F.db.markets) do
        for _, h in pairs(market.history or {}) do
            h = F.Data.openHistory and F.Data.openHistory(h) or h
            items = items + 1
            if h.days and #h.days > 0 then priced = priced + 1 end
        end
    end
    return table.concat({ #c.journal, stock, items, priced }, " ")
end)()""")
lua.execute("fire('PLAYER_LOGOUT')")
journal, stock, items, priced = map(int, counts.split())
print(json.dumps({"now": int(lua.eval("now")), "journal": journal, "stock": stock, "items": items, "priced": priced}))
sys.stdout.write(sim.saved_variables(lua))
'''


def write(tag: str) -> None:
    packed = subprocess.run(["git", "archive", "--format=tar", tag], cwd=ROOT, capture_output=True, check=True).stdout
    with tempfile.TemporaryDirectory() as folder:
        with tarfile.open(fileobj=io.BytesIO(packed)) as tar:
            tar.extractall(folder, filter="data")
        ran = subprocess.run([sys.executable, "-B", "-X", "utf8", "-c", PLAY],
                             cwd=pathlib.Path(folder) / "tests", capture_output=True)
    if ran.returncode:
        raise SystemExit(f"{tag}: {ran.stderr.decode('utf-8', 'replace')[-1500:]}")
    text = ran.stdout.replace(b"\r\n", b"\n")
    facts = json.loads(text[:text.index(b"\n")])
    SAVES.mkdir(exist_ok=True)
    path = SAVES / f"{tag.removeprefix('v')}.lua.gz"
    path.write_bytes(gzip.compress(text, 9, mtime=0))
    print(tag, facts, path.stat().st_size, "bytes")


if __name__ == "__main__":
    for name in sys.argv[1:] or [__doc__]:
        if name == __doc__:
            raise SystemExit(__doc__)
        write(name)
