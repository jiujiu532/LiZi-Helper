# -*- coding: utf-8 -*-
"""
栗子漫画每日广告任务自动完成（C2）
原理：/app/api/ad/reward/query 端点仅校验 Authorization JWT 与 transId 第二段=userId，
不校验 transId 与真实广告的对应关系（见 .trellis/tasks/11-24-apk-ad-skip/research/dynamic-experiments.md 实验5）。
用法：
  python auto_reward.py                # 自动从设备读 JWT，刷满当日任务
  python auto_reward.py --status       # 只查进度不刷
  python auto_reward.py --jwt <JWT>    # 指定 JWT（不依赖 adb）
"""
import argparse
import base64
import json
import random
import subprocess
import sys
import time
import urllib.request

BASE = "https://mh.lizimh.net"
ADB = ["adb", "-s", "127.0.0.1:7555"]
UA = "Dart/3.5 (dart:io)"


def get_jwt_from_device() -> str:
    """从设备 SP 里读 flutter.auth JWT（root）。"""
    out = subprocess.run(
        ADB + ["shell", "su -c \"grep -o 'flutter.auth[^<]*' /data/data/com.hbsclj.uth/shared_prefs/FlutterSharedPreferences.xml\""],
        capture_output=True, text=True, timeout=15,
    ).stdout
    start = out.find(">eyJ")
    if start < 0:
        raise SystemExit("设备上未找到 flutter.auth，请先登录或用 --jwt 指定")
    jwt = out[start + 1:].split('"')[0].strip()
    return jwt


def jwt_user_id(jwt: str) -> str:
    payload = jwt.split(".")[1]
    payload += "=" * (-len(payload) % 4)
    return str(json.loads(base64.urlsafe_b64decode(payload))["userId"])


def api_get(jwt: str, path: str, params: str) -> dict:
    url = f"{BASE}{path}?{params}"
    req = urllib.request.Request(url, headers={"authorization": jwt, "user-agent": UA})
    with urllib.request.urlopen(req, timeout=15) as r:
        return json.loads(r.read().decode("utf-8"))


def progress(jwt: str) -> dict:
    return api_get(jwt, "/app/api/ad/reward/progress", f"t={int(time.time())}")


def forge_query(jwt: str, user_id: str) -> str:
    """伪造一次完成上报。返回响应码。"""
    rnd = "".join(random.choice("0123456789abcdef") for _ in range(32))
    ms = int(time.time() * 1000)
    resp = api_get(jwt, "/app/api/ad/reward/query",
                   f"transId={rnd}_{user_id}_{ms}&t={int(time.time())}")
    return str(resp.get("code"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--jwt")
    ap.add_argument("--status", action="store_true")
    args = ap.parse_args()

    jwt = args.jwt or get_jwt_from_device()
    uid = jwt_user_id(jwt)
    print(f"userId={uid}")

    p = progress(jwt)
    if p.get("code") not in (200, 201):
        raise SystemExit(f"progress 异常: {p}")
    d = p["data"]
    today = time.strftime("%Y-%m-%d")
    if d.get("reward_date") != today:
        raise SystemExit(f"reward_date={d['reward_date']} 非今日，服务端数据可能未刷新，稍后再试")
    done, limit = d["completed_count"], d["daily_limit"]
    print(f"进度: {done}/{limit}, remaining={d['remaining_count']}, cooldown_until={d['cooldown_until']}")
    if args.status:
        return

    if done >= limit:
        print("今日任务已满，无需操作")
        return

    # 冷却等待
    now = int(time.time())
    if d.get("cooldown_until", 0) > now:
        wait = d["cooldown_until"] - now + 2
        print(f"冷却中，等待 {wait}s …")
        time.sleep(wait)

    while True:
        code = forge_query(jwt, uid)
        time.sleep(3)
        d = progress(jwt)["data"]
        print(f"query code={code} -> {d['completed_count']}/{d['daily_limit']} "
              f"(remaining={d['remaining_count']})")
        if d["completed_count"] >= d["daily_limit"]:
            print("✅ 当日任务已刷满（第3次=全天解锁）")
            break
        if code != "200":
            print("⚠ 上报返回异常码，停止以免风控")
            break
        # 客户端真实行为两次间隔几分钟；这里等 cooldown_until
        cu = d.get("cooldown_until", 0)
        if cu > int(time.time()):
            w = cu - int(time.time()) + 2
            print(f"冷却 {w}s …")
            time.sleep(w)
        else:
            time.sleep(random.randint(30, 60))


if __name__ == "__main__":
    main()
