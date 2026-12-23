"""Long simulated play with new random seeds: python tools/soak.py [--minutes 5] [--seed N]

The test suite plays the same few sessions every time. This one takes a new seed for each session, which
also sets the size of the market and which disturbances happen (the player browsing, the auction house
closed and opened, another addon's scan). It stops at the first broken session and prints the seed that
repeats it. The scheduled workflow .github/workflows/soak.yml runs it once a week.
"""

import argparse
import os
import pathlib
import random
import sys
import time
from concurrent.futures import FIRST_COMPLETED, ProcessPoolExecutor, wait

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "tests"))

KINDS = ("browse", "reopen", "otherScan")


def settings(seed: int) -> dict:
    r = random.Random(seed)
    return {
        "ticks": r.randint(4, 14), "commodities": r.randint(3, 25), "items": r.randint(0, 12),
        "gear": r.randint(0, 10), "start": r.randint(50, 900), "per_tick": r.randint(10, 200),
        "buyers": r.randint(5, 180), "chaos": r.choice([0, 0.02, 0.05, 0.1]),
        "kinds": tuple(k for k in KINDS if r.random() < 0.6),
    }


def play(seed: int) -> str:
    """What broke, or an empty text."""
    from test_simulation import session
    try:
        problems, reported, _, _ = session(seed, **settings(seed))
    except Exception as error:
        return f"{type(error).__name__}: {error}"
    return "\n".join(list(reported) + list(problems))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--minutes", type=float, default=5)
    parser.add_argument("--seed", type=int, help="play this one session")
    args = parser.parse_args()
    if args.seed is not None:
        print(settings(args.seed))
        broken = play(args.seed)
        print(broken or "nothing broke")
        return bool(broken)
    end, played = time.monotonic() + args.minutes * 60, 0
    fresh = random.SystemRandom()
    with ProcessPoolExecutor(max_workers=max(1, min(4, os.cpu_count() or 1))) as pool:
        running = {}
        while running or time.monotonic() < end:
            while len(running) < 4 and time.monotonic() < end:
                seed = fresh.randrange(1, 2**31)
                running[pool.submit(play, seed)] = seed
            done, _ = wait(running, return_when=FIRST_COMPLETED)
            for job in done:
                seed, broken = running.pop(job), job.result()
                played += 1
                if broken:
                    print(f"session {seed} broke after {played} sessions:\n{broken[:4000]}\n")
                    print(f"repeat it with: python tools/soak.py --seed {seed}")
                    pool.shutdown(wait=False, cancel_futures=True)
                    return 1
    print(f"{played} sessions, nothing broke")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
