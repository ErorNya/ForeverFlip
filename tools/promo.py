"""Release posts and public numbers for promoting Forever Flip, without any telemetry in the addon.

    python tools/promo.py post --version 3.7.0 --channel reddit     # draft for r/wowaddons
    python tools/promo.py metrics                                   # downloads and sharing players

`post` takes the bold headlines of the version's Added and Fixed sections and wraps them for a
channel (reddit, discord, telegram); it prints a draft to read and edit before posting by hand.
`metrics` reads only public data: the download counts of the GitHub releases and, per auction
house, how many players' scans the community prices rest on (status.json of the data repository).
"""

import argparse
import datetime
import json
import pathlib
import re
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from version_names import brand, sync_brand  # noqa: E402
from release_notes import render  # noqa: E402

REPO = "ErorNya/ForeverFlip"
DATA_REPO = "ErorNya/ForeverFlip-Data"
CHANNELS = ("reddit", "discord", "telegram")


def headlines(notes: str) -> dict:
    """{section: [headline]} from the bold lead of each '- **...**' item of Added and Fixed."""
    found, section = {}, None
    for line in notes.splitlines():
        heading = re.match(r"^### (\w+)", line)
        if heading:
            section = heading.group(1)
        elif section in ("Added", "Fixed"):
            item = re.match(r"^- \*\*(.+?)\*\*", line)
            if item:
                found.setdefault(section, []).append(item.group(1).rstrip(".,"))
    return found


def post(changelog: str, version: str, channel: str, repository: str = REPO) -> str:
    news = headlines(render(changelog, version, repository))
    title = f"Forever Flip {brand(version)} + Sync {sync_brand(version)}"
    release = f"https://github.com/{repository}/releases/tag/v{version}"
    added, fixed = news.get("Added", []), news.get("Fixed", [])
    if channel == "reddit":
        lines = [f"# {title}", "",
                 "I make Forever Flip for WoW Forever and Retail. Before you buy, Deals shows estimated "
                 "profit after the cut and deposits, sales per day and the chance of a sale at that price.", "",
                 "Select a lot to check its current price. You confirm every trade. Your own scans work "
                 "without Sync. For the old tab, choose Settings → Interface → Classic 3.5 and reload.", ""]
        for heading, items in (("New in this version", added), ("Fixed", fixed)):
            if items:
                lines += [f"**{heading}**", ""] + [f"- {h}" for h in items[:3]] + [""]
        lines += [f"[Download and full notes]({release})", "",
                  "Which price looks wrong? Where did you get stuck? Did your frame rate change? "
                  "What does your usual auction addon do better? You can copy a report with `/ff bug`."]
    elif channel == "discord":
        lines = [f"**{title}**", "Check the current auction price and estimated profit before you buy."] + [
            f"• {h}" for h in added[:4]]
        if fixed:
            lines.append(f"…and {len(fixed)} fix{'' if len(fixed) == 1 else 'es'}.")
        lines += [release, "For a bug report, type `/ff bug` and include the steps that led to it."]
    elif channel == "telegram":
        lines = [title, "",
                 "В «Угодах» видно очікуваний прибуток після комісії та депозиту. "
                 "Перед купівлею аддон перевіряє ціну на аукціоні. Купівлю підтверджуєте ви.", ""]
        if added:
            lines += ["Що змінилося"] + [f"• {h}" for h in added[:3]] + [""]
        if fixed:
            lines += [f"Виправлень: {len(fixed)}.", ""]
        lines += [release, "Інтерфейс є українською. Щоб повідомити про помилку, введіть /ff bug."]
    else:
        raise ValueError(f"unknown channel {channel}; one of {', '.join(CHANNELS)}")
    lines += ["", "Discord (EN / UA) https://discord.gg/4GCQkCXE2S", ""]
    if channel == "telegram":
        lines.append("Для роботи над кодом, тестами й текстом я використовую ШІ.")
    else:
        lines.append("AI Disclaimer: I use AI tools to help write the code, tests and text.")
    return "\n".join(lines) + "\n"


def downloads(releases: list) -> list:
    """[(tag, downloads)] of the published releases, newest first, counting every asset."""
    return [(r["tag_name"], sum(a.get("download_count", 0) for a in r.get("assets", [])))
            for r in releases if not r.get("draft")]


def houses(status: dict) -> list:
    """[(auction house, players sharing, published scans)] from a data repository status.json."""
    rows = []
    for scope, info in sorted((status.get("markets") or {}).items()):
        rows.append((scope, info.get("uploaders") or 0, info.get("published") or 0))
    return rows


def fetch_json(url: str):
    request = urllib.request.Request(url, headers={"User-Agent": "ForeverFlip-promo",
                                                   "Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def metrics(record=None, step=None, **counts) -> str:
    lines = []
    releases = []
    while True:
        page = fetch_json(f"https://api.github.com/repos/{REPO}/releases?per_page=100&page={len(releases) // 100 + 1}")
        releases.extend(page)
        if len(page) < 100:
            break
    rows = downloads(releases)
    total = sum(n for _, n in rows)
    zips = sum(a.get("download_count", 0) for r in releases if not r.get("draft")
               for a in r.get("assets", []) if a.get("name", "").lower().endswith(".zip"))
    lines.append(f"GitHub asset downloads: {total} in all, including {zips} ZIP downloads")
    lines += [f"  {tag:<16} {n}" for tag, n in rows]
    markets = None
    try:
        status = fetch_json(f"https://raw.githubusercontent.com/{DATA_REPO}/main/shared/status.json")
    except (OSError, ValueError) as error:
        lines.append(f"Community status: not read ({error})")
    else:
        lines.append("Players sharing scans, per auction house:")
        markets = houses(status)
        lines += [f"  {scope:<32} {sharers} players, {scans} published scans"
                  for scope, sharers, scans in markets] or ["  none yet"]
    if record:
        snapshot = dict(at=datetime.datetime.now().astimezone().isoformat(timespec="seconds"),
                        step=step, github_assets=total, github_zips=zips, releases=dict(rows),
                        markets=markets, **{k: v for k, v in counts.items() if v is not None})
        with record.open("a", encoding="utf-8", newline="\n") as log:
            log.write(json.dumps(snapshot, ensure_ascii=False) + "\n")
    return "\n".join(lines) + "\n"


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    draft = commands.add_parser("post", help="draft a release post from CHANGELOG.md")
    draft.add_argument("--version", required=True)
    draft.add_argument("--channel", choices=CHANNELS, default="reddit")
    draft.add_argument("--changelog", type=pathlib.Path, default=ROOT / "CHANGELOG.md")
    stats = commands.add_parser("metrics", help="public download and sharing numbers")
    stats.add_argument("--record", type=pathlib.Path, help="append one snapshot to a local .jsonl file")
    stats.add_argument("--step", help="which change or post this reading follows")
    for source in ("curseforge", "wago", "wowinterface", "discord"):
        stats.add_argument("--" + source, type=int, help="observed total downloads or Discord members")
    args = parser.parse_args(argv)
    if args.command == "post":
        text = post(args.changelog.read_text(encoding="utf-8"), args.version, args.channel)
    else:
        counts = {k: v for k, v in vars(args).items() if k not in ("command", "record", "step") and v is not None}
        if args.record:
            if args.record.suffix.lower() != ".jsonl" or not (args.step or "").strip():
                parser.error("--record needs a .jsonl destination and --step")
            if any(n < 0 for n in counts.values()):
                parser.error("counts must be zero or more")
        elif args.step or counts:
            parser.error("use --record to save a step or site totals")
        text = metrics(args.record, args.step, **counts)
    sys.stdout.buffer.write(text.encode("utf-8"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
