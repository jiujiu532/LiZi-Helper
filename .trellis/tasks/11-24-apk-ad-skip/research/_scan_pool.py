# -*- coding: utf-8 -*-
"""Parse isolate snapshot objects, ObjectPool, MinghuaQU keys, and host fragments."""
from __future__ import annotations

import collections
import struct
from pathlib import Path

SO = Path(r"D:/Python/栗子漫画/work/unpack/lib/arm64-v8a/libapp.so")
blob = SO.read_bytes()

ISOLATE_DATA_VA = 0x40C0
ISOLATE_DATA_SZ = 0x2163C0
iso = blob[ISOLATE_DATA_VA : ISOLATE_DATA_VA + ISOLATE_DATA_SZ]

TEXT_VA = 0x220000
TEXT_SZ = 0x616850
text = blob[TEXT_VA : TEXT_VA + TEXT_SZ]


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
alln = (
    ["Object"]
    + internal
    + inst
    + "Map ConstMap Set ConstSet Array ImmutableArray GrowableObjectArray "
    "String OneByteString TwoByteString".split()
)
cids = {n: i for i, n in enumerate(["Illegal", "NativePointer", "FreeListElement", "ForwardingCorpse"] + alln)}
inv = {v: k for k, v in cids.items()}
print("ObjectPool", cids["ObjectPool"], "OneByteString", cids["OneByteString"])

# snapshot header
print("iso magic", iso[:16].hex(), iso[:16])

cid_counts: dict[int, int] = collections.Counter()
pools = []
onebyte_hits = []
# scan 8-byte aligned tags in isolate data
for off in range(0, len(iso) - 16, 8):
    tag = struct.unpack_from("<Q", iso, off)[0]
    cid = cid_of(tag)
    if cid == cids["ObjectPool"]:
        ln = struct.unpack_from("<q", iso, off + 8)[0]
        pools.append((off, tag, ln))
    if 0 < cid < 200:
        cid_counts[cid] += 1
    if cid == cids["OneByteString"]:
        ln_field = struct.unpack_from("<I", iso, off + 8)[0]
        if ln_field & 1 == 0:
            n = ln_field >> 1
            if 1 <= n <= 80:
                payload = iso[off + 12 : off + 12 + n]
                if all(32 <= b < 127 for b in payload):
                    onebyte_hits.append((ISOLATE_DATA_VA + off, n, payload.decode("ascii")))

print("cid histogram (top):")
for cid, cnt in cid_counts.most_common(20):
    print(f"  cid {cid:4d} {inv.get(cid, '?'):24s} {cnt}")

print("\nObjectPool candidates:", len(pools))
for off, tag, ln in pools[:20]:
    print(f"  file={hex(ISOLATE_DATA_VA+off)} tag={hex(tag)} length={ln}")

print("\nOneByteString heap objects with printable payload:", len(onebyte_hits))
keys = (
    "lzsign",
    "appsign",
    "https://",
    "app/api",
    "lizi",
    "timestamp",
    "HMAC",
    "SHA",
    "appid",
    "=====",
    "Minghua",
    "configv2",
    "Authorization",
)
for va, n, s in onebyte_hits:
    if any(k.lower() in s.lower() for k in keys):
        print(f"  {hex(va)} len={n} {s!r}")

# Also scan 16-aligned only for ObjectPool (old-space alignment)
print("\n16-aligned ObjectPool:")
for off in range(0, len(iso) - 16, 16):
    tag = struct.unpack_from("<Q", iso, off)[0]
    if cid_of(tag) == cids["ObjectPool"]:
        ln = struct.unpack_from("<q", iso, off + 8)[0]
        print(f"  {hex(ISOLATE_DATA_VA+off)} tag={hex(tag)} len={ln}")

# Try cid in low 16 bits other layouts? Unlikely.
# Search isolate data for exact payload preceded by compressed smi length
print("\n--- payload with preceding compressed-smi length ---")
for name, s in [
    ("?lzsign=", b"?lzsign="),
    ("lzsign", b"lzsign"),
    ("appsign256", b"appsign256"),
    ("current_timestamp", b"current_timestamp"),
    ("=====", b"====="),
    ("app/api/configv2", b"app/api/configv2"),
    ("https://", b"https://"),
]:
    start = 0
    while True:
        i = iso.find(s, start)
        if i < 0:
            break
        # check 4 bytes before as smi length
        if i >= 4:
            ln = struct.unpack_from("<I", iso, i - 4)[0]
            tag = struct.unpack_from("<Q", iso, i - 12)[0] if i >= 12 else 0
            print(
                f"  {name:20s} iso+{hex(i)} file={hex(ISOLATE_DATA_VA+i)} "
                f"len_smi={ln} n={ln>>1 if ln&1==0 else 'ns'} "
                f"tag={hex(tag)} cid={cid_of(tag)}={inv.get(cid_of(tag),'?')}"
            )
        start = i + 1
        if start > i + 100000:
            break

# MinghuaQU reconstruct variants
print("\n--- MinghuaQU reconstruct ---")
marker = "4d696e676875615175"
hexes = []
idx = 0
while True:
    j = blob.find(b"4d696e676875615175", idx)
    if j < 0:
        break
    a = j
    while a > 0 and chr(blob[a - 1]) in "0123456789abcdef":
        a -= 1
    b = j + 18
    while b < len(blob) and chr(blob[b]) in "0123456789abcdef":
        b += 1
    hx = blob[a:b].decode()
    hexes.append((a, hx))
    idx = j + 1

for a, hx in hexes:
    print(f"\n{hx} @ {hex(a)}")
    # insert-remove
    core = hx.replace(marker, "")
    print("  remove marker:", core, "bytes", bytes.fromhex(core).hex() if len(core) % 2 == 0 else "odd")
    # xor with repeating marker?
    raw = bytes.fromhex(hx)
    mk = bytes.fromhex(marker)
    xored = bytes(raw[i] ^ mk[i % len(mk)] for i in range(len(raw)))
    print("  xor marker-cycled:", xored.hex(), xored)
    # as utf-8
    try:
        print("  utf8:", raw.decode("utf-8"))
    except Exception:
        pass
    print("  ascii-filter:", "".join(chr(c) if 32 <= c < 127 else "." for c in raw))

# host fragments around https://
print("\n--- nearby https:// occurrences dump ---")
start = 0
n = 0
while n < 12:
    i = blob.find(b"https://", start)
    if i < 0:
        break
    ctx = blob[i : i + 80]
    printable = "".join(chr(c) if 32 <= c < 127 else "." for c in ctx)
    print(hex(i), printable)
    start = i + 1
    n += 1

# search split host pieces
print("\n--- lizi / api host fragments ---")
for s in [
    b"lizi",
    b"lizimh",
    b".lat",
    b"api.",
    b"app.lizi",
    b"www.lizi",
    b"comic",
    b"baseUrl",
    b"api_host",
    b"apiHost",
    b"host_url",
    b"server",
    b"domain",
]:
    c = blob.count(s)
    if c:
        print(s, "count", c)
        i = 0
        shown = 0
        while shown < 5:
            j = blob.find(s, i)
            if j < 0:
                break
            ctx = blob[max(0, j - 20) : j + 40]
            pr = "".join(chr(c) if 32 <= c < 127 else "." for c in ctx)
            print("   ", hex(j), pr)
            i = j + 1
            shown += 1
