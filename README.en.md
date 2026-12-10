<p align="center">
  <img alt="LiZi-Helper" src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" width="128" />
</p>

<p align="center">
  <strong>LiZi-Helper — Daily-task assistant for LiZi Manga</strong>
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
> This project is for **technical research and learning purposes only**. Comply with applicable laws; you are solely responsible for any misuse.

---

## Overview

LiZi-Helper is a daily ad-task assistant app for LiZi Manga: automatic login, concurrent reward claiming, background scheduling, and history statistics.

Key design: **no HTTP from the Dart side** — all network operations run on the Java side so that the UA and request shape match the real client; each account gets an isolated credential space, so concurrent claims never cross accounts.

## Features

- **Multi-account management** — add/search/group/batch operations, credentials auto-exchanged for JWT
- **Concurrent claim pool** — 1–20 configurable threads, per-account cooldowns never block each other
- **Background multi-account scheduling** — `AlarmManager` exact alarms + `WakeLock` + the foreground service `RewardService` read `lizi_store.json` directly and sweep every account concurrently, skipping accounts already full for the day, with separate progress/complete notification channels; alarms are rebuilt automatically after boot, package replacement, time or timezone changes, and exact-alarm permission changes
- **History & statistics** — every claim session records success/failure and return codes, aggregated per day and shown as a heatmap
- **Backup & restore** — JSON export/import + WebDAV sync
- **Appearance & Monet theming** — 12 preset theme colors, plus Monet seed extraction from a custom home cover image; light/dark modes, paper-craft styling with milk-glass (`milk_glass`) and a low-performance switch, haptic feedback, and page-wide animations
- **Custom fonts** — 4 bundled open-source Chinese fonts (LXGW WenKai Lite, ChillRoundM, Zhuque Fangsong, LXGW Marker Gothic; SIL OFL 1.1) loaded on demand, plus import of local `.ttf`/`.otf` fonts
- **Performance & high refresh rate** — native 120Hz control (tuned for HyperOS / MIUI / ColorOS), `onTrimMemory` memory reclaim when backgrounded, and a 2000-session retention cap

## Architecture

```
├── lib/
│   ├── data/       # Account storage (JSON persistence), Monet palette (cover_palette.dart), font manager (font_manager.dart), WebDAV client
│   ├── native/     # MethodChannel bridge: login/claim/scheduling/refresh all on the Java side
│   └── ui/         # 8 pages (incl. appearance_page.dart) + widgets/ (paper components, milk glass, animations, heatmap)
├── assets/fonts/   # 4 bundled open-source Chinese fonts + NOTICE.txt
└── android/app/src/main/java/com/lizi/helper/
    ├── LoginClient.java               # Credentials → JWT (UA fingerprint emulation)
    ├── RewardService.java             # Foreground service: background multi-account sweep
    ├── HelperPlugin.java              # Channel dispatch + concurrent thread pool + alarm scheduling
    ├── HighRefreshRateController.java # Native 120Hz refresh-rate control
    ├── MainActivity.java              # High-refresh entry point and memory reclaim
    └── BootReceiver.java              # Rebuild alarms on boot / package replace / timezone change
```

## Quick start

Grab a per-ABI installer from [Releases](https://github.com/jiujiu532/LiZi-Helper/releases) (split by architecture since v1.1.0):

- Most modern phones: `lizi-helper-1.1.0-arm64-v8a.apk` (recommended)
- Legacy 32-bit devices: `lizi-helper-1.1.0-armeabi-v7a.apk`
- Emulators / x86_64 devices: `lizi-helper-1.1.0-x86_64.apk`

Requires Android 7.0+ (minSdk 24).

## Build from source

```bash
flutter build apk --release
# Output: build/app/outputs/apk/release/app-release.apk

flutter build apk --release --split-per-abi
# R8 minification and resource shrinking are enabled (isMinifyEnabled / isShrinkResources); outputs slim per-ABI packages

flutter test
# Run unit tests
```

Requires Flutter 3.50+ / Dart 3.14+. Signing: `android/app/build.gradle.kts` reads a local keystore (not committed) — replace it with your own signing config.

## Security note

This repository contains no passwords, complete JWTs, keystores, or real account information; test accounts are anonymized, and local tool directories are excluded via `.gitignore`. If you reproduce this project, be careful not to commit keys or capture files to a public repository.

## License

[MIT](./LICENSE). Bundled open-source fonts are licensed under SIL OFL 1.1 — see [`assets/fonts/NOTICE.txt`](./assets/fonts/NOTICE.txt).
