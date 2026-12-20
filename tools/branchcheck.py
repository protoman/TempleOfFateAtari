#!/usr/bin/env python3
"""A taken branch that crosses a page edge reads (old page, new low byte) on its way. In the last page ($FFxx) that can be
$FFF4-$FFFB, the F4 bank switches: the cartridge changes bank in the middle of the code. No emulator of ours does that read,
real Stella and the console do. This lists every branch of the three builds that could.   usage: tools/branchcheck.py"""
import os, re, subprocess, sys
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BR = {0x10, 0x30, 0x50, 0x70, 0x90, 0xB0, 0xD0, 0xF0}
bad = 0
for ms in (0, 1, 2):
    lst = f"/tmp/branchcheck_{os.getpid()}_{ms}.lst"
    r = subprocess.run(["dasm", "main.asm", "-f3", "-DSTART_ROOM=0", f"-DMAPSET={ms}", f"-o{lst}.bin", f"-l{lst}"], cwd=root + "/src", capture_output=True, text=True)
    n = 0
    for ln in open(lst, errors="replace"):
        m = re.match(r"\s*\d+\s+([0-9a-f]{4})\s+([0-9a-f]{2}) ([0-9a-f]{2})\s", ln)
        if not m: continue
        a, op, off = int(m[1], 16), int(m[2], 16), int(m[3], 16)
        if op not in BR: continue
        n += 1
        nxt = a + 2
        tgt = nxt + (off - 256 if off > 127 else off)
        if (nxt >> 8) != (tgt >> 8) and (nxt & 0xFF00) & 0xF00 == 0xF00 and 0xF4 <= (tgt & 0xFF) <= 0xFB:
            print(f"mapset {ms}: branch at ${a:04x} to ${tgt:04x} reads ${(nxt & 0xFF00) | (tgt & 0xFF):04x} on the way: {ln.strip()[:90]}")
            bad += 1
    os.remove(lst); os.remove(lst + ".bin") if os.path.exists(lst + ".bin") else None
print(f"{bad} branches that touch a bank hotspot")
sys.exit(1 if bad else 0)
