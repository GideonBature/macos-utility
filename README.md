# macOS Utility — Network Speed

A native macOS menu-bar network meter for **macOS 13 or newer**, ad-hoc signed,
with no Dock icon. It shows live download/upload throughput and keeps a local
**Usage History**.

![Network Speed](network-speed/network-speed-preview.webp)

## What it does

- Live combined download/upload speed in the menu bar, or separate readings
- Optional bits-per-second display and configurable update interval
- **Usage History** window: Today / This week / This month / This year cards
  and a 7 / 30 / 90 / 180 / 365-day daily traffic chart
- Menu rows for Today and This month
- Counts all non-loopback physical interfaces on this Mac using `sysctl`
  network counters — any Mac, any network, no router dependency
- Runs locally: no network connections, accounts, analytics, or telemetry

Detailed notes, limitations and build steps are in
[`network-speed/README.md`](network-speed/README.md).

## Download & install

Get [`network-speed/dist/NetworkSpeed-1.0.zip`](network-speed/dist/NetworkSpeed-1.0.zip)
(also attached to the GitHub Release), unzip it and drag **Network Speed.app**
to Applications.

This build is **ad-hoc signed** (not notarized by Apple). On first launch
macOS may say the app can't be opened: right-click the app → **Open** → **Open**.
Only download it from this repository.

- Usage history is stored locally at
  `~/Library/Application Support/NetworkSpeed/usage-history.json`.
- A history day starts on the first sample; hourly history is not part of
  Network Speed. See the [app README](network-speed/README.md) for the details.

## Repository layout

```
macos-utility/
└── network-speed/
    ├── README.md
    ├── Sources/
    │   ├── main.swift
    │   ├── NetworkUsageHistory.swift
    │   └── NetworkUsageHistoryView.swift
    ├── Resources/              # icon + Info.plist
    ├── scripts/make_icon.py
    ├── build.sh
    ├── dist/NetworkSpeed-1.0.zip
    └── network-speed-*.webp    # screenshots
```

## Build from source

Requires macOS 13+ and Swift (Xcode's toolchain is needed for the SwiftUI
macro plugin; the build script prefers `/Applications/Xcode.app`).

```sh
cd network-speed && ./build.sh
```

## License

MIT — see [LICENSE](LICENSE).
