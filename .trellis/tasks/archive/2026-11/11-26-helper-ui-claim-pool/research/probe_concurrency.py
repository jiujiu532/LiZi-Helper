# -*- coding: utf-8 -*-
"""
同 IP 多账号并发上限探针（用户自己的号）。

目的：验证「同时打 N 路 query」服务端是否放行，给 claim-pool 的 W 上限提供实测。

凭据从 accounts.txt 逐行读（email----password 或 email password / email:password）。
不打印密码，不打印完整 JWT，只打印 userId / jwt 长度 / code / msg。

探测阶梯：登录 → 各号 progress → 2 路 query 并发 → 3 路 → 5 路（若号够）。
每一步都记录 HTTP / 顶层 code / msg / completed_count。
"""
from __future__ import annotations

import json
import ssl
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

HOST = "https://mh.lizimh.net"
UA = "Dart/3.5 (dart:io)"
TIMEOUT = 15
CTX = ssl.create_default_context()


def parse_accounts(path: str) -> list[tuple[str, str]]:
    out: list[tuple[str, str]] = []
    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            for sep in ("----", "----", "\t"):
                if sep in line:
                    email, pwd = line.split(sep, 1)
                    out.append((email.strip(), pwd.strip()))
                    break
            else:
                parts = line.replace(":", " ").split()
                if len(parts) >= 2:
                    out.append((parts[0], parts[1]))
    return out


def http(method: str, url: str, headers: dict, body: bytes | None) -> dict:
    req = urllib.request.Request(url, data=body, method=method, headers=headers)
    t0 = time.time()
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT, context=CTX) as resp:
            raw = resp.read()
            status, hdrs = resp.status, {k.lower(): v for k, v in resp.headers.items()}
    except urllib.error.HTTPError as e:
        raw = e.read() if e.fp else b""
        status, hdrs = e.code, {}
    except Exception as e:
        return {"http": None, "code": None, "msg": f"{type(e).__name__}: {e}",
                "ms": int((time.time() - t0) * 1000), "raw": ""}
    text = raw.decode("utf-8", errors="replace")
    code = msg = None
    data = {}
    try:
        obj = json.loads(text)
        code = obj.get("code")
        msg = obj.get("msg")
        if isinstance(obj.get("data"), dict):
            data = obj["data"]
    except Exception:
        pass
    return {
        "http": status,
        "code": code,
        "msg": (msg or "")[:60],
        "completed": data.get("completed_count"),
        "limit": data.get("daily_limit"),
        "cooldown_until": data.get("cooldown_until"),
        "ms": int((time.time() - t0) * 1000),
        "raw": text[:200],
    }


def login(email: str, pwd: str) -> dict:
    body = json.dumps({"email": email, "pwd": pwd}, ensure_ascii=False).encode()
    headers = {"user-agent": UA, "content-type": "application/json",
               "accept": "application/json"}
    r = http("POST", HOST + "/app/api/user/login", headers, body)
    r["email"] = email
    if r["http"] == 200:
        try:
            obj = json.loads(r.pop("raw", "") or "{}")
            tok = (obj.get("data") or {}).get("token", "")
            r["jwt_len"] = len(tok) if tok.startswith("eyJ") else 0
            r["userId"] = (obj.get("data") or {}).get("id")
            r["_jwt"] = tok
        except Exception:
            r["jwt_len"] = 0
    else:
        r["_jwt"] = ""
    return r


def query(jwt: str, tag: str) -> dict:
    url = HOST + "/app/api/ad/reward/query?transId=%s_%d&t=%d" % (
        tag, int(time.time() * 1000), int(time.time()))
    headers = {"user-agent": UA, "authorization": jwt,
               "accept": "application/json"}
    return http("GET", url, headers, None)


def progress(jwt: str) -> dict:
    url = HOST + "/app/api/ad/reward/progress?t=%d" % int(time.time())
    headers = {"user-agent": UA, "authorization": jwt,
               "accept": "application/json"}
    return http("GET", url, headers, None)


def main() -> None:
    if len(sys.argv) < 2:
        print("usage: probe_concurrency.py accounts.txt")
        sys.exit(2)
    accounts = parse_accounts(sys.argv[1])
    print("ACCOUNTS", len(accounts))
    if not accounts:
        sys.exit(2)

    # 第 1 步：登录全部
    print("\n=== LOGIN（逐个） ===")
    ok_accounts: list[tuple[str, str, str]] = []  # (email, jwt, userId)
    for email, pwd in accounts:
        r = login(email, pwd)
        if r.get("_jwt"):
            ok_accounts.append((email, r["_jwt"], str(r.get("userId") or "")))
        print(json.dumps({"email": email, "http": r["http"], "code": r["code"],
                          "msg": r["msg"], "jwt_len": r.get("jwt_len", 0),
                          "userId": r.get("userId")}, ensure_ascii=False))
    print("LOGIN_OK", len(ok_accounts))
    if len(ok_accounts) < 2:
        print("NEED_AT_LEAST_2")
        return

    # 第 2 步：先看各号今日进度（不动计数）
    print("\n=== PROGRESS（并发全部） ===")
    with ThreadPoolExecutor(max_workers=len(ok_accounts)) as ex:
        for (email, jwt, uid), r in zip(
                ok_accounts,
                ex.map(lambda t: progress(t[1]), ok_accounts)):
            print(json.dumps({"email": email, "http": r["http"], "code": r["code"],
                              "msg": r["msg"], "completed": r["completed"],
                              "limit": r["limit"],
                              "cooldown_until": r["cooldown_until"],
                              "ms": r["ms"]}, ensure_ascii=False))

    # 第 3 步：并发 query 阶梯 2 → 3 → 5（若号够）
    for n in (2, 3, 5):
        if len(ok_accounts) < n:
            print("\nSKIP n=%d (only %d accounts)" % (n, len(ok_accounts)))
            continue
        batch = ok_accounts[:n]
        print("\n=== QUERY x%d（并发） ===" % n)
        t0 = time.time()
        with ThreadPoolExecutor(max_workers=n) as ex:
            results = list(ex.map(
                lambda t: (t[0], query(t[1], t[2] or t[0][:8])),
                batch))
        wall = int((time.time() - t0) * 1000)
        for email, r in results:
            print(json.dumps({"email": email, "http": r["http"],
                              "code": r["code"], "msg": r["msg"],
                              "completed": r["completed"], "limit": r["limit"],
                              "ms": r["ms"]}, ensure_ascii=False))
        codes = [str(r["code"]) for _, r in results]
        print("WALL_MS", wall, "CODES", codes)
        if any(c in ("429", "403") for c in codes):
            print("RATE_LIMITED_AT_n=%d" % n)
            return
        time.sleep(2)

    print("\nDONE")


if __name__ == "__main__":
    main()
