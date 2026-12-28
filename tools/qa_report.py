"""Stage a local developer build or check a copied /ff qa export without loading saved Lua."""

import argparse
import hashlib
import json
import re
import shutil
import sys
from pathlib import Path


SOURCE = Path(__file__).resolve().parents[1] / "ForeverFlip"
RUNNER = Path("Core/QA.lua")
MARK = b'local BUILD = "unmarked"'
LIMIT = 256 * 1024
SAFE = frozenset("""
    smoke.startup-errors smoke.modules smoke.window smoke.event.auction-house-show
    smoke.event.auction-house-closed smoke.event.player-logout smoke.event.chat-msg-addon
    contracts.interface contracts.auction-api contracts.auction-frame contracts.inventory contracts.addon-messages
    data.roots data.schema data.offer-expiry data.raw-scan-headers
    regression.scan-state regression.money regression.negative-price regression.stack-cut
    regression.deposit-rounding regression.unsold-loss
    transfer.settings-roundtrip transfer.truncated-settings transfer.history-roundtrip transfer.scan-roundtrip
    transfer.truncated-scan transfer.old-sales transfer.unknown-version transfer.raw-stack transfer.compression
""".split())


def fingerprint(root=SOURCE):
    digest = hashlib.sha256()
    for path in sorted(root.rglob("*"), key=lambda p: p.relative_to(root).as_posix()):
        if path.is_file():
            digest.update(path.relative_to(root).as_posix().encode() + b"\0")
            digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def stage(folder):
    target = folder.resolve() / "ForeverFlip"
    if target.is_relative_to(SOURCE) or any(p.lower() in {"wtf", "addons"} for p in target.parts):
        raise ValueError("Use a new scratch directory outside the addon and game.")
    if any(p.is_symlink() for p in SOURCE.rglob("*")):
        raise ValueError("Unexpected link in the addon tree.")
    shutil.copytree(SOURCE, target)
    build = fingerprint(target)
    runner = target / RUNNER
    code = runner.read_bytes()
    if code.count(MARK) != 1 or build != fingerprint():
        raise ValueError("Source changed during staging or the developer marker is missing.")
    runner.write_bytes(code.replace(MARK, f'local BUILD = "{build}"'.encode()))
    return build


def review(data):
    if not isinstance(data, dict) or data.get("schema") != "foreverflip.qa.1":
        raise ValueError("Expected the complete /ff qa export.")
    origin = data.get("origin")
    if origin not in ("simulated", "client-reported"):
        raise ValueError("Unknown evidence origin.")
    if data.get("manual") != "REQUIRES IN-GAME VALIDATION":
        raise ValueError("A runner cannot verify manual checks.")
    for name in ("events", "transitions", "samples", "errors", "startup"):
        if not isinstance(data.get(name), list):
            raise ValueError(f"Missing array {name}.")
    for name in ("errorCount", "blockedActions", "invariantFailures", "errorsBeforeStart"):
        if type(data.get(name)) is not int or data[name] < 0:
            raise ValueError(f"Invalid counter {name}.")
    if len(data["errors"]) != min(data["errorCount"], 12) or data.get("monitor") not in ("active", "FAIL"):
        raise ValueError("Inconsistent error or monitor state.")
    run = data.get("run", {})
    if not isinstance(run, dict) or not isinstance(run.get("tests", []), list):
        raise ValueError("Invalid run.")
    if run and (not re.fullmatch(r"/ff qa run [a-z][a-z0-9.\-]{0,80}", str(run.get("command", "")))
                or run.get("state") not in ("running", "cancelled", "interrupted", "complete")):
        raise ValueError("Invalid command or state.")
    results = {}
    for test in run.get("tests", []):
        if not isinstance(test, dict) or not re.fullmatch(r"[a-z][a-z0-9.\-]{1,80}", str(test.get("id", ""))):
            raise ValueError("Invalid test identifier.")
        key, status = test["id"], test.get("status")
        if key in results or status not in ("PASS", "FAIL", "BLOCKED", "NOT RUN"):
            raise ValueError("Duplicate test or invalid status.")
        if "expected" not in test or (status != "NOT RUN" and "actual" not in test):
            raise ValueError("Missing assertion evidence.")
        if status == "PASS" and (type(test["expected"]) is not type(test["actual"]) or
                                 test["expected"] != test["actual"]):
            raise ValueError("A passing assertion has different values.")
        results[key] = status
    done = sum(value != "NOT RUN" for value in results.values())
    if run and (not results or done != run.get("done") or
                (run.get("state") == "complete") != (done == len(results))):
        raise ValueError("Incomplete or inconsistent results.")
    status = "NOT RUN"
    if results and done == len(results):
        status = "BLOCKED" if "BLOCKED" in results.values() or data["blockedActions"] else "PASS"
    if (data.get("errorCount") or data.get("invariantFailures") or data.get("monitor") == "FAIL"
            or "FAIL" in results.values()):
        status = "FAIL"
    if data.get("automated") != status:
        raise ValueError("Summary disagrees with the observations.")
    metadata = (SOURCE / "ForeverFlip.toc").read_text(encoding="utf-8")
    interfaces = re.search(r"^## Interface: (.+)$", metadata, re.M)[1].split(",")
    version = re.search(r"^## Version: (.+)$", metadata, re.M)[1].strip()
    return {
        "origin": origin, "automated": status, "manual": data["manual"],
        "command": run.get("command"), "state": run.get("state"),
        "allSafe": run.get("command") == "/ff qa run all" and results.keys() == SAFE,
        "sameSource": data.get("sourceBuild") == fingerprint() and data.get("addon") == version,
        "clientIdentified": bool(data.get("client") and data.get("clientBuild")
                                 and data.get("interface") in {int(value) for value in interfaces}),
        "checks": len(results), "attention": {k: v for k, v in results.items() if v != "PASS"},
        "errors": len(data["errors"]), "blockedActions": data.get("blockedActions"),
        "growthObserved": data.get("growthObserved", False),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    sub.add_parser("stage").add_argument("folder", type=Path)
    sub.add_parser("review").add_argument("report", type=Path)
    args = parser.parse_args()
    if args.action == "stage":
        print(stage(args.folder))
        return 0
    with args.report.open("rb") as stream:
        raw = stream.read(LIMIT + 1)
    if len(raw) > LIMIT:
        raise ValueError("Report exceeds 256 KiB.")
    result = review(json.loads(raw))
    print(json.dumps(result, indent=2))
    if result["automated"] == "FAIL":
        return 1
    if (result["automated"] != "PASS" or result["origin"] != "client-reported"
            or not result["sameSource"] or not result["clientIdentified"] or not result["allSafe"]):
        return 2
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, TypeError, RecursionError) as error:
        sys.exit(f"qa_report: {error}")
