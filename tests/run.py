"""Runs the tests side by side, each in a process of its own: python3 tests/run.py [word in the name ...]"""

import os
import subprocess
import sys
import time
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent


def names(suite):
    for t in suite:
        yield from names(t) if isinstance(t, unittest.TestSuite) else [t.id()]


def run(name):
    start = time.time()
    done = subprocess.run([sys.executable, "-W", "ignore", "-m", "unittest", name], cwd=HERE, capture_output=True, text=True)
    word = "FAIL" if done.returncode else "skip" if "skipped=" in done.stderr else "ok"
    print(f"  {word:5} {name.split('.', 1)[1]} ({time.time() - start:.0f} s)" + ("\n" + done.stdout + done.stderr if done.returncode else ""), flush=True)
    return done.returncode == 0


every = [n for n in names(unittest.defaultTestLoader.discover(str(HERE))) if not sys.argv[1:] or any(word in n for word in sys.argv[1:])]
# They mostly wait, so a few more than there are processors; not many, or a busy machine makes them late
with ThreadPoolExecutor(min(8, (os.cpu_count() or 2) + 1)) as pool:
    good = list(pool.map(run, every))
print(f"{sum(good)} of {len(good)} passed")
sys.exit(not good or not all(good))
