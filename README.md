# macOS Utility

Two small, native macOS menu-bar utilities. Both are native Swift apps for
**macOS 13 or newer**, ad-hoc signed, and work without a Dock icon.

| Utility | What it does | Scope |
|---|---|---|
| [Network Speed](network-speed/) | live download/upload throughput + local Daily/Weekly/Monthly/Yearly usage history | **any Mac** — interface-agnostic `sysctl` counters |
| [ZLT Router Usage](zlt-router-usage/) | router-wide monthly data usage for a ZLT X25 PRO | **ZLT X25 PRO** API (configurable adapter for similar ZLT models) |

## Router-side Usage page (ZLT X25 PRO)

The [ZLT toolkit](https://github.com/GideonBature/zlt-x25-pro-toolkit) also
installs a read-only **Router Usage** tab inside Device Settings → Advanced
Settings on the router. It shows the same router-wide Today / This week /
This month / This year numbers from the router's own flow records, so it keeps
counting while this Mac app is closed or the Mac is off.

## Download & install

Each app ships as a ZIP in its own folder:

```sh
# from this repository's root
unzip network-speed/dist/NetworkSpeed-1.0.zip -d ~/Downloads
unzip zlt-router-usage/dist/ZLTRouterUsage-1.0.zip -d ~/Downloads
# move the .app files to /Applications
```

`find . -name '*.zip'` will show the paths. Both apps are also attached to the
repository's GitHub Release.

These builds are **ad-hoc signed** (not notarized by Apple). On first launch
macOS may say the app can't be opened: right-click the app → **Open** → **Open**.
Only download them from this repository.

- **Network Speed** runs locally and makes no network connections of its own.
- **ZLT Router Usage** must be configured with your own router URL and web login;
  it never ships with nor needs your credentials.

## Repository layout

```
macos-utility/
├── network-speed/
│   ├── README.md
│   ├── Sources/main.swift
│   ├── Resources/              # icon + Info.plist
│   ├── scripts/make_icon.py
│   ├── build.sh
│   ├── dist/NetworkSpeed-1.0.zip
│   └── network-speed-*.webp    # screenshots
└── zlt-router-usage/
    ├── README.md
    ├── Sources/                 # SwiftUI app, router client, store/views
    ├── Tools/once.swift         # CLI smoke test
    ├── Resources/               # AppIcon.icns/.png + icon generator
    ├── screenshots/
    ├── Info.plist
    ├── build_app.sh
    └── dist/ZLTRouterUsage-1.0.zip
```

## Build from source

Requires macOS 13+ and Swift (Xcode's toolchain is needed for the SwiftUI
macro plugin; the build scripts prefer `/Applications/Xcode.app`).

```sh
cd network-speed && ./build.sh && cd ..
cd zlt-router-usage && ./build_app.sh && cd ..
```

## License

MIT — see [LICENSE](LICENSE).
