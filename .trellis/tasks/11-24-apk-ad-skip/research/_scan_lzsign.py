# -*- coding: utf-8 -*-
"""One-shot static scan of libapp.so for lzsign / MinghuaQU / host strings."""
from __future__ import annotations

import collections
import re
import struct
from pathlib import Path

SO = Path(r"D:/Python/栗子漫画/work/unpack/lib/arm64-v8a/libapp.so")
blob = SO.read_bytes()
TEXT_OFF = TEXT_VA = 0x220000
TEXT_SZ = 0x616850
text = blob[TEXT_OFF : TEXT_OFF + TEXT_SZ]


def cid_of(tag: int) -> int:
    return (tag >> 12) & 0xFFFFF


internal = (
    "Class PatchClass Function TypeParameters ClosureData FfiTrampolineData "
    "Field Script Library Namespace KernelProgramInfo WeakSerializationReference "
    "WeakArray Code Instructions InstructionsSection InstructionsTable ObjectPool "
    "PcDescriptors CodeSourceMap CompressedStackMaps LocalVarDescriptors "
    "ExceptionHandlers Context ContextScope Sentinel SingleTargetCache UnlinkedCall "
    "MonomorphicSmiableCall CallSiteData ICData MegamorphicCache SubtypeTestCache "
    "LoadingUnit Error ApiError LanguageError UnhandledException UnwindError"
).split()
inst = (
    "Instance LibraryPrefix TypeArguments AbstractType Type FunctionType RecordType "
    "TypeParameter FinalizerBase Finalizer NativeFinalizer FinalizerEntry Closure "
    "Number Integer Smi Mint Double Bool Float32x4 Int32x4 Float64x2 Record "
    "TypedDataBase TypedData ExternalTypedData TypedDataView Pointer DynamicLibrary "
    "Capability ReceivePort SendPort StackTrace SuspendState RegExp WeakProperty "
    "WeakReference MirrorReference FutureOr UserTag TransferableTypedData"
).split()
maps = "Map ConstMap".split()
sets = "Set ConstSet".split()
arr = "Array ImmutableArray GrowableObjectArray".split()
strs = "String OneByteString TwoByteString".split()
alln = ["Object"] + internal + inst + maps + sets + arr + strs
cids = {n: i for i, n in enumerate(["Illegal", "NativePointer", "FreeListElement", "ForwardingCorpse"] + alln)}
inv = {v: k for k, v in cids.items()}
print("kObjectCid", cids["Object"])
print("kObjectPoolCid", cids["ObjectPool"])
print("kOneByteStringCid", cids["OneByteString"])
print("kTwoByteStringCid", cids["TwoByteString"])
print("kArrayCid", cids["Array"])
print("kStringCid", cids["String"])

needles = [
    ("?lzsign=", 0x63855),
    ("lzsign", 0x66987),
    ("appsign256", 0x57B9C),
    ("minghua_near_lzsign", 0x63893),
    ("current_timestamp", 0x5E3CE),
    ("appid", 0x68750),
    ("=====", 0x37F43),
    ("SHA-256", 0x4B826),
    ("/HMAC", blob.find(b"/HMAC")),
    ("configv2", 0x5A5AB),
    ("d51d hex", 0x41A1B),
    ("https://", 0x427D2),
    ("Authorization", blob.find(b"Authorization")),
    ("token", blob.find(b"token")),
]
print("\n--- headers before payloads ---")
for name, off in needles:
    if off < 0:
        print(name, "NOT FOUND")
        continue
    hdr = blob[off - 16 : off]
    print(f"{name:22s} @{hex(off)} prev16={hdr.hex()} ascii={hdr!r}")
    if off >= 8:
        tag = struct.unpack_from("<Q", blob, off - 8)[0]
        print(f"    tag@-8={hex(tag)} cid={cid_of(tag)}={inv.get(cid_of(tag), '?')} size_tag={(tag >> 8) & 0xF}")
    if off >= 12:
        tag = struct.unpack_from("<Q", blob, off - 12)[0]
        ln = struct.unpack_from("<I", blob, off - 4)[0]
        print(
            f"    tag@-12={hex(tag)} cid={cid_of(tag)}={inv.get(cid_of(tag), '?')} "
            f"len_field={ln} smi={ln >> 1 if (ln & 1) == 0 else 'not-smi'}"
        )

print("\n--- 32-bit immediate hits in .text ---")
for name, va in [
    ("lzsign_q", 0x63855),
    ("lzsign_q_tag", 0x63856),
    ("lzsign", 0x66987),
    ("lzsign_tag", 0x66988),
    ("appsign", 0x57B9C),
    ("appsign_tag", 0x57B9D),
    ("minghua", 0x63893),
    ("ts", 0x5E3CE),
    ("appid", 0x68750),
    ("eq", 0x37F43),
    ("cfg", 0x5A5AB),
    ("d51", 0x41A1B),
]:
    pat = struct.pack("<I", va & 0xFFFFFFFF)
    pat2 = struct.pack("<I", (va + 1) & 0xFFFFFFFF)
    hits = []
    start = 0
    while True:
        i = text.find(pat, start)
        if i < 0:
            break
        hits.append(TEXT_VA + i)
        start = i + 1
    hits2 = []
    start = 0
    while True:
        i = text.find(pat2, start)
        if i < 0:
            break
        hits2.append(TEXT_VA + i)
        start = i + 1
    print(f"  {name:16s} va={hex(va)} raw={len(hits)} tagged={len(hits2)} first={hits[:5]} {hits2[:5]}")

print("\n--- scan ADRP whose page equals string pages ---")
pages = {
    name: (va & ~0xFFF)
    for name, va in [
        ("lzsign_q", 0x63855),
        ("lzsign", 0x66987),
        ("appsign", 0x57B9C),
        ("minghua", 0x63893),
        ("ts", 0x5E3CE),
        ("appid", 0x68750),
        ("cfg", 0x5A5AB),
        ("rodata", 0x200),
    ]
}
words = struct.unpack_from("<%dI" % (len(text) // 4), text, 0)
adrp_hits: dict[str, list] = collections.defaultdict(list)
for i, w in enumerate(words):
    if (w & 0x9F000000) != 0x90000000:
        continue
    pc = TEXT_VA + i * 4
    immlo = (w >> 29) & 3
    immhi = (w >> 5) & 0x7FFFF
    imm = (immhi << 2) | immlo
    if imm & (1 << 20):
        imm -= 1 << 21
    page = (pc & ~0xFFF) + (imm << 12)
    for name, pg in pages.items():
        if page == pg:
            adrp_hits[name].append((hex(pc), hex(w), hex(page), w & 0x1F))
if adrp_hits:
    for k, v in adrp_hits.items():
        extra = f" count={len(v)}"
        print(k, v[:8], extra)
else:
    print("none")

print("\n--- host-like / url-like strings ---")
pats = [
    rb"https?://[A-Za-z0-9._~:/?#\[\]@!$&'()*+,;=%-]{5,120}",
    rb"[a-z0-9.-]+\.(lat|com|net|cc|io|app|dev|cn|hk|tw)",
]
seen = set()
skip = ("flutter.dev", "mozilla", "stackoverflow", "promisesaplus", "google", "gstatic", "schema.org")
for pat in pats:
    for m in re.finditer(pat, blob):
        s = m.group().decode("ascii", "replace")
        if s in seen:
            continue
        seen.add(s)
        if any(x in s.lower() for x in skip):
            continue
        print(f"  {hex(m.start())} {s[:140]}")

print("\n===== neighborhood =====")
off = 0x37F43
print(blob[off - 64 : off + 80])
print(blob[off - 64 : off + 80].hex())

print("\n/HMAC neighborhood")
off = blob.find(b"/HMAC")
print(hex(off), blob[off - 80 : off + 40])

print("\nAuthorization neighborhood")
off = blob.find(b"Authorization")
print(hex(off), blob[off - 40 : off + 60])

print("\nappsign256 nearby printable")
off = 0x57B9C
chunk = blob[off - 200 : off + 200]
run = b""
for b in chunk:
    if 32 <= b < 127:
        run += bytes([b])
    else:
        if len(run) >= 4:
            print(" ", run.decode())
        run = b""

print("\n?lzsign= nearby printable")
off = 0x63855
chunk = blob[off - 120 : off + 180]
run = b""
for b in chunk:
    if 32 <= b < 127:
        run += bytes([b])
    else:
        if len(run) >= 4:
            print(" ", run.decode())
        run = b""
