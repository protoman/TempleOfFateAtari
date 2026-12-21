#!/usr/bin/env python3
"""Headless tests of the game, in tools/emu.py: make test. Each file in tools/tests/ prints ok / FAIL lines; they run
in parallel. One of them alone: .venv/bin/python tools/tests/snakes.py (after make)."""
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TESTS = ["rooms", "village", "forest", "snakes", "dinner", "temple", "dungeon", "insect", "mine", "bridge", "progress", "lift", "pause", "pal"]
TIMEOUT = 2400


def run(name):
    t0 = time.time()
    try:
        p = subprocess.run([sys.executable, str(ROOT / "tools/tests" / f"{name}.py")], cwd=ROOT, text=True,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=TIMEOUT)
        out, code = p.stdout, p.returncode
    except subprocess.TimeoutExpired as x:
        out, code = (x.output.decode() if isinstance(x.output, bytes) else x.output or ""), f"timed out after {TIMEOUT} s"
    return name, out, code, time.time() - t0


passed, failed = 0, 0
with ThreadPoolExecutor(len(TESTS)) as pool:
    for name, out, code, secs in pool.map(run, TESTS):
        lines = out.splitlines()
        ok = sum(l.startswith("ok") for l in lines)
        bad = sum(l.startswith("FAIL") for l in lines)
        print(f"---- {name} ({secs:.0f} s)")
        print(out, end="")
        if code != 0 or not ok + bad:
            print(f"FAIL {name}.py did not finish ({code})")
            bad += 1
        passed += ok
        failed += bad

print(f"\n{failed} failed, {passed} passed" if failed else f"\nall {passed} passed")
sys.exit(1 if failed else 0)
