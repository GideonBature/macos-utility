# Network Speed

A small native macOS menu-bar meter for live network throughput — now with a
persistent **Usage History** (Today / This week / This month / This year).

![Network Speed's speedometer icon and a combined 6.2 MB/s reading in the menu bar](network-speed-preview.webp)

![Network Speed — Usage History window](usage-history-preview.png)

## Download & install

- Get [`dist/NetworkSpeed-1.0.zip`](dist/NetworkSpeed-1.0.zip) (or the GitHub
  Releases asset), unzip it and drag **Network Speed.app** to `Applications`.
- First launch of the downloaded app: right-click → **Open** (it is ad-hoc
  signed, not notarized by Apple).
- Menu-bar only (no Dock icon). Click the readout to open its menu.

## Scope / requirements

**Any Mac running macOS 13+** can use this. It measures this Mac's own network
throughput across all non-loopback physical interfaces — it is not tied to a
particular router, carrier, or network type.

The menu-bar readout is a speedometer icon followed by one combined number: the
current download plus upload throughput for this Mac.

Open the menu to see the individual directions: **↓** receive (download) and
**↑** send (upload).

## Icon

The app icon is a violet gauge with a cyan-to-lavender dial, evenly spaced
ticks, and balanced down/up arrows. Its 1024 px master is
`Resources/AppIcon.png`; the macOS icon set is `Resources/AppIcon.icns`. The
menu bar uses the system speedometer symbol as a template image, so it
automatically adapts to the light or dark menu bar.

To regenerate the artwork (requires Pillow and numpy):

```sh
python3 scripts/make_icon.py
```

## Usage History

Open the menu → **Usage History…** to see:

- **Today / This week / This month / This year** cards
- a 7 / 30 / 90 / 180 / 365-day daily traffic chart
- how many days are tracked and the total tracked data

The menu itself now also shows **Today: …** and **This month: …**.

Recorded from the same per-interval byte deltas Network Speed already computes;
stored locally at `~/Library/Application Support/NetworkSpeed/usage-history.json`.
All non-loopback physical interfaces are included (the same set as the live
meter). The bytes count is decimal (1 KB = 1,000 bytes), matching Network Speed.

Limits: history starts at the first sample, only runs while Network Speed is
running (enable **Launch at Login** to make that automatic), and interface
counters reset on reboot (the recorder already handles per-interval counter
wraps). It is this Mac's usage, not the router's total.

## How it measures

- Reads the kernel network-interface counters with `sysctl(NET_RT_IFLIST2)` once per second and converts the difference into bytes per second.
- **Combined Total** is download + upload — the total amount of network data moving in both directions.
- Sums non-loopback physical interfaces (Wi‑Fi, Ethernet, cellular). Tunnel interfaces such as `utun*` and low-latency `awdl*` are excluded, so VPN traffic is counted once at the physical interface instead of twice.
- Counts all traffic on the Mac, including background sync from other apps.
- Uses decimal network units: 1 KB = 1,000 bytes. Turn on **Use Bits per Second (Mbps)** for Kbps/Mbps/Gbps.
- Handles the 32-bit counter rollover and resets its baseline after wake from sleep.

## Menu

| Item | What it does |
| --- | --- |
| Download / Upload / Total | Current readings; also shows the primary interface (for example, `en0`) |
| Today / This month | Tracker totals from the local Usage History |
| Usage History… | Open the Today / Week / Month / Year window and chart |
| Menu Bar Display | Choose **Combined Total (↓ + ↑)** (default), **Separate Speeds (↓ and ↑)**, or **Download Only (↓)** |
| Use Bits per Second (Mbps) | Switch the readout and details from KB/s / MB/s to Kbps / Mbps / Gbps |
| Update Every | Refresh interval: 1, 2, or 5 seconds (default: 1 second) |
| Launch at Login | Toggle starting Network Speed when you log in (currently on) |
| Quit Network Speed | Stop the menu-bar meter until the next launch or login |

## Rebuild

The source is in `Sources/main.swift`, with version and bundle metadata in
`Resources/Info.plist`.

```sh
cd network-speed
./build.sh
```

This builds `.build/Network Speed.app` using Xcode's Swift toolchain (macOS 13+
deployment target, current Mac architecture). The build folder is hidden so
Spotlight doesn't show a second, non-installed copy. To replace the installed
copy:

```sh
pkill -x NetworkSpeed || true
ditto ".build/Network Speed.app" "$HOME/Applications/Network Speed.app"
open "$HOME/Applications/Network Speed.app"
```

Replacing the binary can make macOS's login-item registration stale; reopen the
app's menu and toggle **Launch at Login** off and back on if it no longer starts
after login.

If Finder or Spotlight keeps showing the old icon after replacing the bundle,
refresh its caches:

```sh
LSREG='/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister'
touch "$HOME/Applications/Network Speed.app"
"$LSREG" -f "$HOME/Applications/Network Speed.app"
mdimport "$HOME/Applications/Network Speed.app"
```

## Diagnostics

```sh
APP="$HOME/Applications/Network Speed.app/Contents/MacOS/NetworkSpeed"

"$APP" --probe              # take a one-second sample and print both directions
"$APP" --format-check       # check speed formatting and fixed-width fields
"$APP" --login-item-status  # read SMAppService login-item state
"$APP" --show-menu          # diagnostics: open the menu for ~4 seconds
```

`--probe` is what the live meter uses, just printed as text. For example:

```
download_bytes_per_second=3300000
upload_bytes_per_second=6240
formatted=3.3 MB/s | 6.2 KB/s
```

## Uninstall

1. Click the readout and untick **Launch at Login**.
2. Choose **Quit Network Speed**.
3. Delete `~/Applications/Network Speed.app`.

The app makes no network connections of its own. It stores its three menu
preferences (`displayMode`, `useBits`, `refreshInterval`) in standard macOS
UserDefaults and the local daily usage history in
`~/Library/Application Support/NetworkSpeed/usage-history.json`.
