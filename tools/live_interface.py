"""Prints an issue text when a live client has moved past the interface the TOC declares, else nothing.

The build of each client comes from the copy of Blizzard's interface files that
https://github.com/Gethe/wow-ui-source updates within hours of a patch (version.txt, "12.1.7.71586").
"""

import re
import sys
import urllib.request

from build import interfaces

SOURCE = "https://raw.githubusercontent.com/Gethe/wow-ui-source/{}/version.txt"
CLIENTS = {"forever": "WoW Forever", "live": "Retail"}


def interface(version: str) -> int:
    """12.1.7.71586 -> 120107, 1.60.1.71542 -> 16001: the number `select(4, GetBuildInfo())` gives."""
    match = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)\.\d+", version.strip())
    if not match:
        raise ValueError(f"unknown version text {version!r}")
    major, minor, patch = map(int, match.groups())
    return major * 10000 + minor * 100 + patch


def behind(declared: list[int], live: dict[str, str]) -> str:
    lines = []
    for branch, version in live.items():
        number = interface(version)
        if number not in declared:
            lines.append(f"- {CLIENTS[branch]} is {version.strip()}, interface {number}.")
    if not lines:
        return ""
    return "\n".join(["The game has moved past the declared interface", "",
        f"`ForeverFlip.toc` declares {', '.join(map(str, declared))}. Players see the addon as out of date.", "",
        *lines, "", "Check it in the game with `/dump select(4, GetBuildInfo())`, look at what changed "
        "(`tools/client_api.py`) and add the number to the TOC."])


def main() -> int:
    live = {}
    for branch in CLIENTS:
        with urllib.request.urlopen(SOURCE.format(branch), timeout=30) as reply:
            live[branch] = reply.read(100).decode("ascii")
    text = behind(interfaces(), live)
    if text:
        print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
