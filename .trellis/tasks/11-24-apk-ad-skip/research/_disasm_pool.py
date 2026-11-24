# -*- coding: utf-8 -*-
"""Disassemble around pool-load sites that might load lzsign-related strings.

Without pp.txt we cannot map pool offset -> string. Instead:
- dump windows around unique-looking string file offsets by scanning LDR from x27
  whose displacement is uncommon (low site-count) near candidate names via dart_disasm.
- also print a few low-refcount pool offsets' sites with capstone.
"""
from __future__ import annotations

import json
import struct
from collections import Counter
from pathlib import Path

import capstone

SO = Path(r"D:/Python/栗子漫画/work/unpack/lib/arm64-v8a/libapp.so")
blob = SO.read_bytes()
TEXT_VA = 0x220000
TEXT_SZ = 0x616850
text = blob[TEXT_VA : TEXT_VA + TEXT_SZ]
refs = {int(k, 16): v for k, v in json.loads(Path(r"D:/Python/栗子漫画/.trellis/tasks/11-24-apk-ad-skip/research/pp_refs.json").read_text(encoding="utf-8")).items()}

md = capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_ARM)
md.detail = False

# pool offsets with few sites are more likely unique business constants
rare = [(off, sites) for off, sites in refs.items() if 1 <= len(sites) <= 4]
rare.sort(key=lambda x: (len(x[1]), x[0]))
print("rare pool offsets (1-4 sites):", len(rare))
print("1-site:", sum(1 for o,s in rare if len(s)==1))
print("2-site:", sum(1 for o,s in rare if len(s)==2))

# object-pool element size is 8 bytes (kWordSize on arm64)
# IndexFromOffset: (offset + 1 - element0) / 8
# element0 typically 16 (header tags+length) so offset 0x10 is index 0?
# Dart uses tagged pointer: OffsetFromIndex = element_offset(index) - 1
# element_offset(0) = sizeof(UntaggedObjectPool header) = 8 (tags) + 8 (length) = 16
# so index 0 offset = 16-1 = 15? but observed refs are 8-aligned like 0x40, 0x4f0.

def disasm_at(addr, before=0x40, after=0x80):
    start = max(TEXT_VA, addr - before)
    end = min(TEXT_VA + TEXT_SZ, addr + after)
    code = blob[start:end]
    print(f"\n--- window @{hex(addr)} ---")
    for insn in md.disasm(code, start):
        mark = " <<<" if insn.address == addr else ""
        print(f"  {insn.address:08x}  {insn.mnemonic:8s} {insn.op_str}{mark}")

# Show a sample of 1-site offsets that look like they load strings
# (ldr xN, [x27, #imm] typically)
shown = 0
for off, sites in rare:
    if len(sites) != 1:
        continue
    addr = sites[0]
    # only if nearby mnemonic is ldr
    start = max(TEXT_VA, addr)
    code = blob[start:start+4]
    insns = list(md.disasm(code, start))
    if not insns:
        continue
    if insns[0].mnemonic != "ldr":
        continue
    if shown < 3:
        disasm_at(addr)
        shown += 1

# Look at callers.json-less: find functions that load BOTH appsign-like rare constants
# Heuristic: cluster rare loads that sit within 0x200 of each other
from collections import defaultdict
clusters = []
pts = [(sites[0], off) for off, sites in rare if len(sites)==1]
pts.sort()
print("\nclose pairs of unique loads (<0x100 apart):")
n=0
for i in range(len(pts)-1):
    a,oa = pts[i]
    b,ob = pts[i+1]
    if 0 < b-a < 0x100:
        print(f"  {hex(a)} pp+{hex(oa)}  <->  {hex(b)} pp+{hex(ob)}  delta={b-a}")
        n += 1
        if n>30:
            print("  ...")
            break

# dump window around a cluster that also uses add/bl nearby (likely interceptor)
print("\n=== dump first close pair window ===")
if pts:
    # find a pair and dump
    for i in range(len(pts)-1):
        a,oa = pts[i]
        b,ob = pts[i+1]
        if 0 < b-a < 0x80:
            disasm_at(a, 0x60, 0x120)
            break
