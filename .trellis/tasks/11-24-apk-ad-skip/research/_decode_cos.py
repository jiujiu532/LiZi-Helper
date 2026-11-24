# -*- coding: utf-8 -*-
"""Decode COS remote-config blob and try AES candidates against it."""
from __future__ import annotations

import base64
import hashlib
import hmac
from pathlib import Path

try:
    from Crypto.Cipher import AES
    from Crypto.Util.Padding import unpad

    HAVE_CRYPTO = True
except Exception:
    HAVE_CRYPTO = False
    print("pycryptodome missing")

COS = "KyEY5wGMG1HqhfUArrt0BuzLKNPYZYMkbVMouaKMxP1DcW76rOiP+qnJNDXsN+3D"
raw = base64.b64decode(COS)
print("cos b64 len", len(COS), "decoded", len(raw), raw.hex())

keys_hex = [
    "d51d01c8bcda16ff7157ceffb06277ec",
    "e87579c11079f43dd824993c2cee5ed3",
    "5eeefca380d02919dc2c6558bb6d8a5d",
    "f8d992c74b29491d8a3e3fd5f07389d8",
    "db7c2abf62e35e668076bead208b",
]
# MinghuaQU cores
cores = [
    "b99b99b099b323e02709a1",
    "000e0d0cc03a4473d03679",
    "1053cde42c133bf3f83345",
    "00f50b028e290472783fb1",
    "002757a1115316c05e0bd4",
    "0012d8f03431fce63b88f4",
    "00f50b028e4d696e676875615175290472783fb1",
]

def try_aes(key: bytes, data: bytes, label: str) -> None:
    if not HAVE_CRYPTO:
        return
    if len(key) not in (16, 24, 32):
        if len(key) < 16:
            key = key.ljust(16, b"\x00")
        elif len(key) < 24:
            key = key.ljust(24, b"\x00")
        elif len(key) < 32:
            key = key.ljust(32, b"\x00")
        else:
            key = key[:32]
    for mode_name, ctor, needs_iv in [
        ("ECB", lambda k, iv: AES.new(k, AES.MODE_ECB), False),
        ("CBC", lambda k, iv: AES.new(k, AES.MODE_CBC, iv), True),
        ("CTR", lambda k, iv: AES.new(k, AES.MODE_CTR, nonce=iv[:8]), True),
    ]:
        try:
            iv = data[:16] if needs_iv else b""
            body = data[16:] if needs_iv else data
            if needs_iv and len(body) == 0:
                continue
            if mode_name == "CTR":
                cipher = AES.new(key, AES.MODE_CTR, nonce=data[:8])
                pt = cipher.decrypt(data[8:])
            else:
                cipher = ctor(key, iv)
                pt = cipher.decrypt(body if needs_iv else data)
            txt = pt.decode("utf-8", "replace")
            if any(c.isprintable() or c in "\n\r\t" for c in txt) and sum(32 <= b < 127 for b in pt) > len(pt) * 0.7:
                print(f"  HIT {label} {mode_name} keylen={len(key)} {pt[:120]!r}")
                try:
                    print("    unpad", unpad(pt, 16))
                except Exception:
                    pass
        except Exception as e:
            pass


if HAVE_CRYPTO:
    print("\n--- AES trials ---")
    for hx in keys_hex:
        try:
            k = bytes.fromhex(hx)
        except Exception:
            continue
        print("key", hx, "len", len(k))
        try_aes(k, raw, hx[:8])
        try_aes(hashlib.md5(k).digest(), raw, hx[:8] + "-md5")
        try_aes(hashlib.sha256(k).digest(), raw, hx[:8] + "-sha256")
        try_aes(hashlib.sha256(k).digest()[:16], raw, hx[:8] + "-sha256-16")
    for hx in cores:
        k = bytes.fromhex(hx)
        print("core", hx, "len", len(k))
        try_aes(k, raw, "core-" + hx[:8])
        try_aes(hashlib.md5(k).digest(), raw, "coremd5-" + hx[:8])
        try_aes(hashlib.sha256(k).digest()[:16], raw, "coresha-" + hx[:8])

    # also try utf-8 keys
    for s in [b"appsign256", b"lzsign", b"MinghuaQU", b"4d696e676875615175"]:
        try_aes(hashlib.md5(s).digest(), raw, s.decode("latin1") + "-md5")
        try_aes(hashlib.sha256(s).digest()[:16], raw, s.decode("latin1") + "-sha16")

print("\n--- HMAC-SHA256 demo with cores (not verifying) ---")
msg = b"/app/api/health"
for hx in cores[:3]:
    k = bytes.fromhex(hx)
    print(hx, hmac.new(k, msg, hashlib.sha256).hexdigest())

# inspect thisVal neighborhood
blob = Path(r"D:/Python/栗子漫画/work/unpack/lib/arm64-v8a/libapp.so").read_bytes()
off = 0x57B8D
print("\nthisVal dump", blob[off - 40 : off + 80])

# crypto-js: search HmacSHA256 presence
js = Path(r"D:/Python/栗子漫画/work/unpack/assets/flutter_assets/assets/js/crypto-js.min.js").read_text(encoding="utf-8", errors="replace")
print("crypto-js size", len(js))
for term in ["HmacSHA256", "SHA256", "AES", "enc.Hex", "enc.Utf8", "mode.ECB", "mode.CBC", "pad.Pkcs7"]:
    print(term, js.find(term))
