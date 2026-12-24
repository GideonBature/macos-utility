# macOS Utility

Small, native utilities for macOS, each in its own folder with source, an icon generator, a build script, and detailed notes.

## Android Emulator

Self-contained Apple-silicon app for the Google Android Emulator. It opens a fresh **Android 17 Google Play** phone without Android Studio, uses the Mac's built-in webcam, and keeps the phone's data between launches.

<img src="android-emulator/previews/icon.png" width="112" alt="Android Emulator app icon">

[Download the Android Emulator v1.2.1 release](https://github.com/GideonBature/macos-utility/releases/tag/android-emulator-v1.2.1) · [Full README](android-emulator/README.md)

- Includes Android Emulator 37.3.10.0, the Android 17 Google Play arm64 system image, and adb 37.0.3
- Built-in **MacBook Pro Camera** support with a macOS camera permission prompt
- Google sign-in fixed: automatic Apple GPU + ANGLE; 8 vCPUs / 6 GB RAM on capable Macs; Quick Boot snapshots
- New emerald-glass app icon; name and app bundle are **Android Emulator**
- Ad-hoc signed, macOS 13+, Apple silicon. First launch: right-click → **Open** if macOS warns.

See the [Android Emulator README](android-emulator/README.md) for installation, the webcam details, measured performance, and build steps.

## Network Speed

A native macOS menu-bar network meter for **macOS 13 or newer**, ad-hoc signed, with no Dock icon. It shows live download/upload throughput and keeps a local **Usage History**.

![Network Speed](network-speed/network-speed-preview.webp)

### What it does

- Live combined download/upload speed in the menu bar, or separate readings
- Optional bits-per-second display and configurable update interval
- **Usage History** window: Today / This week / This month / This year cards and a 7 / 30 / 90 / 180 / 365-day daily traffic chart
- Menu rows for Today and This month
- Counts all non-loopback physical interfaces on this Mac using `sysctl` network counters — any Mac, any network, no router dependency
- Runs locally: no network connections, accounts, analytics, or telemetry

Detailed notes, limitations and build steps are in [`network-speed/README.md`](network-speed/README.md).

### Download & install

Get [`network-speed/dist/NetworkSpeed-1.0.zip`](network-speed/dist/NetworkSpeed-1.0.zip) (also attached to the GitHub Release), unzip it and drag **Network Speed.app** to Applications.

This build is **ad-hoc signed** (not notarized by Apple). On first launch macOS may say the app can't be opened: right-click the app → **Open** → **Open**. Only download it from this repository.

- Usage history is stored locally at `~/Library/Application Support/NetworkSpeed/usage-history.json`.
- A history day starts on the first sample; hourly history is not part of Network Speed. See the [app README](network-speed/README.md) for the details.

## Repository layout

```
macos-utility/
├── android-emulator/
│   ├── README.md
│   ├── Sources/Launcher.swift
│   ├── Resources/            # icon, Info.plist, AVD template, notices
│   ├── scripts/              # icon generator, DMG packager
│   ├── previews/
│   └── build.sh
└── network-speed/
    ├── README.md
    ├── Sources/
    ├── Resources/            # icon + Info.plist
    ├── scripts/make_icon.py
    ├── build.sh
    ├── dist/NetworkSpeed-1.0.zip
    └── network-speed-*.webp
```

## Build from source

Requires macOS 13+ and Swift. Network Speed's build script prefers Xcode's SwiftUI toolchain; Android Emulator additionally needs the Android 17 Google Play arm64 system image, Android Emulator, and platform-tools from Android Studio's SDK Manager.

```sh
cd network-speed && ./build.sh
cd ../android-emulator && ./build.sh
```

See each app's README for packaging and release steps.

## License

MIT — see [LICENSE](LICENSE). Bundled Google Android software is covered by its own licenses and notices in `android-emulator/Resources/`.
