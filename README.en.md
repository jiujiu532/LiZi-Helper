<p align="center">
  <img alt="LiZi-Helper" src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" width="128" />
</p>

<p align="center">
  <strong>LiZi-Helper — Daily-task assistant for the LiZi Manga sandbox sample</strong>
</p>

<p align="center">
  <a href="./README.md">简体中文</a> | <a href="./README.en.md">English</a>
</p>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white" />
  <img alt="Dart" src="https://img.shields.io/badge/Dart-3.14-0175C2?logo=dart&logoColor=white" />
  <img alt="Platform" src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" />
  <a href="./LICENSE"><img alt="License" src="https://img.shields.io/badge/License-MIT-green.svg" /></a>
</p>

> [!NOTE]
> This project is client-behavior research against an **authorized competition sandbox sample**, for **technical research and learning purposes only** — not for production use or any third-party commercial service. You are solely responsible for any misuse.

---

## Overview

LiZi-Helper is a daily ad-task assistant app for the LiZi Manga sandbox sample: automatic login, concurrent reward claiming, scheduled runs, and history statistics.

Key design: **no HTTP from the Dart side** — all network operations run on the Java side so that the UA and request shape match the real client; each account gets an isolated credential space, so concurrent claims never cross accounts.

## Features

- **Multi-account management** — add/search/group/batch operations, credentials auto-exchanged for JWT
- **Concurrent claim pool** — 1–20 configurable threads, per-account cooldowns never block each other
- **Scheduled tasks** — claim automatically at a fixed daily time or interval (WorkManager alarms)
- **History & statistics** — every claim session records success/failure and return codes, shown as a heatmap
- **Backup & restore** — JSON export/import + WebDAV sync
- **Paper-craft UI** — Material 3 + hand-drawn paper components (spinners, confetti animations)

## Architecture

```
├── lib/
│   ├── data/       # Account storage (JSON persistence), WebDAV client
│   ├── native/     # MethodChannel bridge: login/claim/scheduling all on the Java side
│   └── ui/         # 7 pages + widgets/ (paper components, animations, heatmap)
└── android/app/src/main/java/com/lizi/helper/
    ├── LoginClient.java     # Credentials → JWT (UA fingerprint emulation)
    ├── RewardService.java   # Foreground service: scheduled claiming
    ├── HelperPlugin.java    # Channel dispatch + concurrent thread pool
    └── BootReceiver.java    # Rebuild alarms after boot
```

## Quick start

Grab `lizi-helper-1.0.0.apk` from [Releases](https://github.com/jiujiu532/LiZi-Helper/releases) and install — requires Android 7.0+ (minSdk 24).

## Build from source

```bash
flutter build apk --release
# Output: build/app/outputs/apk/release/app-release.apk
```

Requires Flutter 3.50+ / Dart 3.14+. Signing: `android/app/build.gradle.kts` reads a local keystore (not committed) — replace it with your own signing config.

## Reverse-engineering notes

Research archives (MITM captures, transId tampering experiments, concurrency/cooldown probing, Frida traces) and tool scripts (capture, Frida hooks, C2 auto-claim) are kept locally only and are not part of this repository.

## Security note

This repository contains no passwords, complete JWTs, keystores, or real account information; test accounts are anonymized, and local task-management / research directories are excluded via `.gitignore`. If you reproduce this project, be careful not to commit keys or capture files to a public repository.

## License

[MIT](./LICENSE)
