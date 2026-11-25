# -*- coding: utf-8 -*-
"""
栗子漫画登录 HTTP 契约探针。

凭据只读环境变量 LIZI_ACCOUNT / LIZI_PASSWORD，不打印密码，不打印完整 JWT。
成功判定：响应 JSON 任意字符串值以 eyJ 开头。
"""
from __future__ import annotations

import json
import os
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Any

HOST = "https://mh.lizimh.net"
UA = "Dart/3.5 (dart:io)"
PATHS = ["/app/api/user/login", "/app/api/user/login/"]
METHODS = ["POST", "GET"]
CONTENT_TYPES = ["application/json", "application/x-www-form-urlencoded"]
FIELD_COMBOS = [
    ("email", "password"),
    ("account", "password"),
    ("username", "password"),
    ("account", "pwd"),
    ("email", "pwd"),
    ("login", "password"),
    ("email", "passwd"),
]
TIMEOUT = 15

CTX = ssl.create_default_context()


def env_creds() -> tuple[str, str]:
    account = os.environ.get("LIZI_ACCOUNT") or ""
    password = os.environ.get("LIZI_PASSWORD") or ""
    if not account or not password:
        print("MISSING_ENV LIZI_ACCOUNT or LIZI_PASSWORD", file=sys.stderr)
        sys.exit(2)
    return account, password


def truncate(val: Any, n: int = 80) -> Any:
    if isinstance(val, str):
        if val.startswith("eyJ"):
            return "eyJ…(len=%d)" % len(val)
        if len(val) > n:
            return val[:n] + "…"
        return val
    if isinstance(val, (int, float, bool)) or val is None:
        return val
    if isinstance(val, list):
        return [truncate(x, n) for x in val[:8]]
    if isinstance(val, dict):
        return {k: truncate(v, n) for k, v in list(val.items())[:24]}
    return str(type(val))


def json_keys(obj: Any, prefix: str = "") -> list[str]:
    out: list[str] = []
    if isinstance(obj, dict):
        for k, v in obj.items():
            path = "%s.%s" % (prefix, k) if prefix else str(k)
            out.append(path)
            out.extend(json_keys(v, path))
    elif isinstance(obj, list) and obj:
        out.extend(json_keys(obj[0], prefix + "[]"))
    return out


def find_jwt(obj: Any, path: str = "") -> str | None:
    if isinstance(obj, str) and obj.startswith("eyJ") and obj.count(".") >= 2:
        return path or "<root-string>"
    if isinstance(obj, dict):
        for k, v in obj.items():
            p = "%s.%s" % (path, k) if path else str(k)
            hit = find_jwt(v, p)
            if hit:
                return hit
    if isinstance(obj, list):
        for i, v in enumerate(obj[:16]):
            p = "%s[%d]" % (path, i)
            hit = find_jwt(v, p)
            if hit:
                return hit
    return None


def decode_jwt_userid(token: str) -> Any:
    try:
        payload = token.split(".")[1]
        payload += "=" * (-len(payload) % 4)
        import base64

        data = json.loads(base64.urlsafe_b64decode(payload.encode("ascii")))
        return data.get("userId")
    except Exception:
        return None


def parse_body(raw: bytes) -> tuple[Any, str]:
    text = raw.decode("utf-8", errors="replace")
    if not text.strip():
        return None, ""
    try:
        return json.loads(text), text
    except Exception:
        return {"_raw": text[:400]}, text


def request_once(
    method: str,
    url: str,
    headers: dict[str, str],
    body: bytes | None,
) -> dict[str, Any]:
    req = urllib.request.Request(url, data=body, method=method, headers=headers)
    t0 = time.time()
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT, context=CTX) as resp:
            raw = resp.read()
            hdrs = {k.lower(): v for k, v in resp.headers.items()}
            parsed, text = parse_body(raw)
            return {
                "http": resp.status,
                "headers": hdrs,
                "parsed": parsed,
                "text": text,
                "ms": int((time.time() - t0) * 1000),
                "error": None,
            }
    except urllib.error.HTTPError as e:
        raw = e.read() if e.fp else b""
        parsed, text = parse_body(raw)
        hdrs = {k.lower(): v for k, v in (e.headers.items() if e.headers else [])}
        return {
            "http": e.code,
            "headers": hdrs,
            "parsed": parsed,
            "text": text,
            "ms": int((time.time() - t0) * 1000),
            "error": "HTTPError",
        }
    except Exception as e:
        return {
            "http": None,
            "headers": {},
            "parsed": None,
            "text": "",
            "ms": int((time.time() - t0) * 1000),
            "error": "%s:%s" % (type(e).__name__, e),
        }


def encode_body(ct: str, fields: dict[str, str]) -> bytes:
    if ct == "application/json":
        return json.dumps(fields, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    return urllib.parse.urlencode(fields).encode("utf-8")


def summarize(parsed: Any, text: str) -> dict[str, Any]:
    jwt_path = find_jwt(parsed) if parsed is not None else None
    if jwt_path is None and isinstance(text, str) and "eyJ" in text:
        jwt_path = "<raw-text>"
    keys = json_keys(parsed) if isinstance(parsed, (dict, list)) else []
    code = None
    msg = None
    if isinstance(parsed, dict):
        code = parsed.get("code", parsed.get("status", parsed.get("errcode")))
        for mk in ("msg", "message", "error", "errmsg", "info"):
            if mk in parsed:
                msg = truncate(parsed[mk], 120)
                break
    return {
        "keys": keys[:40],
        "code": code,
        "msg": msg,
        "jwt_path": jwt_path,
        "preview": truncate(parsed if parsed is not None else text, 100),
    }


def run_matrix(account: str, password: str) -> dict[str, Any]:
    results: list[dict[str, Any]] = []
    groups: dict[str, int] = {}
    winner = None
    least_bad = None
    least_score = 10**9

    for method in METHODS:
        for path in PATHS:
            for ct in CONTENT_TYPES:
                for user_k, pass_k in FIELD_COMBOS:
                    fields = {user_k: account, pass_k: password}
                    body = encode_body(ct, fields)
                    for use_t in (False, True):
                        qs = "t=%d" % int(time.time()) if use_t else ""
                        url = HOST + path + (("?" + qs) if qs else "")
                        for use_auth in (False, True):
                            headers = {
                                "user-agent": UA,
                                "content-type": ct,
                                "accept": "application/json, text/plain, */*",
                            }
                            if use_auth:
                                headers["authorization"] = ""
                            data = body if method == "POST" else None
                            # GET with query fields as extra probe only when no body:
                            # keep GET body-less; fields stay in POST body. GET still
                            # hits the same URL so server can reject method.
                            if method == "GET" and use_t is False and not use_auth:
                                # also try credentials as query for one GET variant
                                pass
                            rec = request_once(method, url, headers, data)
                            summ = summarize(rec["parsed"], rec["text"])
                            row = {
                                "method": method,
                                "path": path,
                                "ct": ct,
                                "fields": "%s+%s" % (user_k, pass_k),
                                "t": use_t,
                                "auth_empty": use_auth,
                                "http": rec["http"],
                                "error": rec["error"],
                                "ms": rec["ms"],
                                **summ,
                            }
                            results.append(row)
                            sig = (
                                str(rec["http"]),
                                str(summ["code"]),
                                ",".join(summ["keys"][:12]),
                                str(summ["msg"]),
                                str(rec["error"]),
                            )
                            groups[repr(sig)] = groups.get(repr(sig), 0) + 1

                            score = 500
                            if rec["http"] is None:
                                score = 900
                            elif rec["http"] >= 500:
                                score = 800
                            elif rec["http"] == 404:
                                score = 700
                            elif rec["http"] in (401, 403):
                                score = 400
                            elif rec["http"] == 405:
                                score = 350
                            elif rec["http"] == 400:
                                score = 200
                            elif rec["http"] == 200:
                                score = 50
                            if summ["jwt_path"]:
                                score = 0
                            if score < least_score:
                                least_score = score
                                least_bad = {
                                    "row": row,
                                    "resp_headers": rec["headers"],
                                }

                            jwt_val = None
                            if summ["jwt_path"] and isinstance(rec["parsed"], (dict, list, str)):
                                # extract token without printing it
                                def _walk(o: Any, path: str) -> str | None:
                                    if isinstance(o, str) and o.startswith("eyJ"):
                                        return o
                                    if isinstance(o, dict):
                                        for k, v in o.items():
                                            hit = _walk(v, k)
                                            if hit:
                                                return hit
                                    if isinstance(o, list):
                                        for v in o:
                                            hit = _walk(v, path)
                                            if hit:
                                                return hit
                                    return None

                                jwt_val = _walk(rec["parsed"], "")
                            if jwt_val:
                                winner = {
                                    "combo": row,
                                    "jwt_path": summ["jwt_path"],
                                    "userId": decode_jwt_userid(jwt_val),
                                    "jwt_len": len(jwt_val),
                                }
                                return {
                                    "winner": winner,
                                    "results": results,
                                    "groups": groups,
                                    "least_bad": least_bad,
                                }

    return {
        "winner": winner,
        "results": results,
        "groups": groups,
        "least_bad": least_bad,
    }


def extra_probes() -> dict[str, Any]:
    extra: dict[str, Any] = {}
    info = request_once(
        "GET",
        HOST + "/app/api/user/info",
        {"user-agent": UA, "accept": "application/json"},
        None,
    )
    extra["user_info_noauth"] = {
        "http": info["http"],
        "error": info["error"],
        "headers": {k: v for k, v in info["headers"].items() if k in (
            "content-type", "server", "www-authenticate", "allow", "access-control-allow-methods"
        )},
        **summarize(info["parsed"], info["text"]),
    }
    opt = request_once(
        "OPTIONS",
        HOST + "/app/api/user/login",
        {
            "user-agent": UA,
            "origin": HOST,
            "access-control-request-method": "POST",
            "access-control-request-headers": "content-type,authorization",
        },
        None,
    )
    extra["options_login"] = {
        "http": opt["http"],
        "error": opt["error"],
        "headers": {k: v for k, v in opt["headers"].items() if k in (
            "allow", "access-control-allow-methods", "access-control-allow-headers",
            "content-type", "server",
        )},
        **summarize(opt["parsed"], opt["text"]),
    }
    # GET login with credentials in query (common Flutter Dio GET-with-query)
    account, password = env_creds()
    qs = urllib.parse.urlencode({"email": account, "password": password, "t": int(time.time())})
    qget = request_once(
        "GET",
        HOST + "/app/api/user/login?" + qs,
        {"user-agent": UA, "accept": "application/json"},
        None,
    )
    extra["get_query_email_password"] = {
        "http": qget["http"],
        "error": qget["error"],
        "headers": {k: v for k, v in qget["headers"].items() if k in (
            "content-type", "server", "allow",
        )},
        **summarize(qget["parsed"], qget["text"]),
        "jwt_userid": None,
    }
    jwt_path = extra["get_query_email_password"]["jwt_path"]
    if jwt_path:
        def _walk(o: Any) -> str | None:
            if isinstance(o, str) and o.startswith("eyJ"):
                return o
            if isinstance(o, dict):
                for v in o.values():
                    hit = _walk(v)
                    if hit:
                        return hit
            if isinstance(o, list):
                for v in o:
                    hit = _walk(v)
                    if hit:
                        return hit
            return None
        tok = _walk(qget["parsed"])
        if tok:
            extra["get_query_email_password"]["jwt_userid"] = decode_jwt_userid(tok)
            extra["get_query_email_password"]["jwt_len"] = len(tok)
    return extra


def print_distinct(results: list[dict[str, Any]]) -> None:
    seen: dict[str, dict[str, Any]] = {}
    counts: dict[str, int] = {}
    for row in results:
        sig = "|".join([
            str(row.get("http")),
            str(row.get("code")),
            ",".join(row.get("keys") or [])[:120],
            str(row.get("msg")),
            str(row.get("error")),
            str(row.get("jwt_path")),
        ])
        counts[sig] = counts.get(sig, 0) + 1
        if sig not in seen:
            seen[sig] = row
    print("=== DISTINCT status+keys ===")
    for sig, row in seen.items():
        print(json.dumps({
            "n": counts[sig],
            "method": row["method"],
            "path": row["path"],
            "ct": row["ct"],
            "fields": row["fields"],
            "t": row["t"],
            "auth_empty": row["auth_empty"],
            "http": row["http"],
            "code": row["code"],
            "keys": row["keys"],
            "msg": row["msg"],
            "jwt_path": row["jwt_path"],
            "error": row["error"],
            "preview": row["preview"],
        }, ensure_ascii=False))


def main() -> None:
    account, password = env_creds()
    print("ACCOUNT_LEN", len(account), "PASSWORD_LEN", len(password), "HOST", HOST)
    out = run_matrix(account, password)
    print_distinct(out["results"])
    print("TRIED", len(out["results"]))
    if out["winner"]:
        print("WINNER", json.dumps(out["winner"], ensure_ascii=False))
        return
    print("NO_JWT_IN_MATRIX")
    extra = extra_probes()
    print("EXTRA", json.dumps(extra, ensure_ascii=False))
    if out["least_bad"]:
        print("LEAST_BAD", json.dumps(out["least_bad"], ensure_ascii=False))


if __name__ == "__main__":
    main()
