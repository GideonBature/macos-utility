# ZLT Router Usage — native macOS menu-bar router data-usage tracker

![App icon](Resources/AppIcon.png)

A small SwiftUI menu-bar app for the **ZLT X25 PRO**. It shows the router's
**router-wide** monthly data counter — one aggregate total covering all connected
devices/connections (not per-device usage) — plus locally accumulated
today / this-week / this-year totals.

## Is it generic? Which devices?

- It works for **any ZLT X25 PRO** (firmware 3.5.15 API) — it is not tied to the
  developer's unit. Set URL, username and password in Settings.
- It is **not a universal router monitor**. The login flow (cmd 232 → 100 → 233)
  and JSON command envelope are ZLT-specific; other router brands use different
  APIs and would need a different adapter.
- For limited reach beyond X25 PRO, **Settings → Advanced API adapter** exposes
  the usage command and JSON field names (defaults: cmd `337`,
  `mon_download_flow`, `ul_mon_flow`, `dl_mon_flow`). Another ZLT-style web API
  that speaks the same login envelope may work if you supply its values.
  This is unsupported/unverified on other models.

## Screenshots

![Menu-bar popover](screenshots/popover.png)

![Dashboard](screenshots/dashboard.png)


## What it shows

- **Connected router** — model, IP address, firmware, config version, mobile operator and network type (read via `cmd 43` + `cmd 401`).
- **This month** — the router's own billing-cycle total (`cmd 337`,
  `mon_download_flow`), upload/download split, billing-cycle start day
  and optional quota %.
- **Today / this week / this year** — derived from periodic snapshots the app
  stores locally (see below).
- **Daily usage chart** — last 7 / 30 / 90 days from those snapshots.
- Provider link state, last update, errors, and a Reconnect action.

The router exposes only the *current* monthly counter. The app therefore starts
its daily history at its first sample; it cannot reconstruct days before you
first ran it. If the Mac sleeps or is off, the difference that accumulated in the
meantime is credited to the day the next sample is taken.

## Download & install

1. Get [`dist/ZLTRouterUsage-1.0.zip`](dist/ZLTRouterUsage-1.0.zip) (or the GitHub
   Releases asset) and unzip it.
2. Move **ZLTRouterUsage.app** to `Applications`.
3. First launch: right-click the app → **Open** (it is ad-hoc signed, not
   notarized by Apple).
4. The menu bar shows the current monthly total (e.g. `362.8 GB`); click it for
   details. Open **Settings…** to enter your router URL and web login.

## Build / run

```sh
cd zlt-router-usage
./build_app.sh
open build/ZLTRouterUsage.app
```

Requires macOS 13+ and the Swift toolchain. The build script uses
`/Applications/Xcode.app` when present (needed for the SwiftUI macro plugin),
otherwise the active Command Line Tools installation.

The developer's test copy lives at `~/Applications/ZLTRouterUsage.app`. To start
at login, add the app in System Settings → General → Login Items & Extensions.

## Settings

Defaults: URL `http://192.168.1.1`, username `admin`, password `admin`,
refresh every 60 seconds. Change them via the **Settings…** button.

- Config: `~/Library/Application Support/ZLTRouterUsage/config.json` (mode 600)
- History: `~/Library/Application Support/ZLTRouterUsage/usage.json`
- Diagnostics: `~/Library/Application Support/ZLTRouterUsage/debug.log`

The app uses the router's normal web login flow (API `232` → `100` → `233`)
and sends `cmd 337` for usage. It does **not** need root/telnet and does not
touch the firmware or IMEI Tool files.

### ⚠️ One active router session

The X25 PRO permits only one active web session. While the app is polling it
holds that session. If you log in at `http://192.168.1.1` in a browser, the
app's session ends and the app stops polling (it shows **Reconnect**).

- Before using the router web UI: choose **Pause & release session**.
- When done: choose **Resume**.
- If you forgot: press **Reconnect** (this logs in again and will end the
  browser session).

This is why a simple app-side login is used instead of a new router daemon.

## How the totals are computed

- `mon_download_flow` is the router's total monthly MB. The upload/download
  fields (`ul_mon_flow`, `dl_mon_flow`) sum to it.
- Every successful snapshot compares with the previous one:
  `delta = totalMB - previous.totalMB`. A non-negative delta is added to the
  local day bucket (and the upload/download deltas to their columns).
- A negative delta means the monthly counter reset (new billing cycle); it
  becomes the new baseline without adding a spurious negative day.
- “This week” uses ISO week (Monday start); “this year” sums local daily buckets
  from January.
- Limit: if `limitSwitch=1`, the router's `limitSize` and `flow_limit_unit`
  (MB/GB/TB) are converted to MB and shown as a percentage.

## Files

See [PERFORMANCE.md](PERFORMANCE.md) for measured CPU/memory/energy/network impact.


```
zlt-router-usage/
├── Sources/Models.swift         data types + formatting
├── Sources/RouterClient.swift   login + cmd 337 parsing
├── Sources/UsageStore.swift     polling, session state, daily deltas, JSON store
├── Sources/Views.swift          menu-bar, dashboard, settings UI
├── Sources/ZLTRouterUsageApp.swift scene + AppDelegate
├── Tools/once.swift             CLI smoke test: login/read/logout once
├── Info.plist
├── build_app.sh
├── build/ZLTRouterUsage.app        signed (ad-hoc) bundle (after build)
├── build/x25usage-once          CLI smoke-test binary (after build)
├── Resources/AppIcon.png/.icns   new usage-meter app icon
├── Resources/AppIcon.iconset/
├── Resources/make_icon.swift     CoreGraphics icon generator
├── dist/ZLTRouterUsage-1.0.zip     downloadable app bundle
└── screenshots/
```

## Router-side Usage page

The companion toolkit also installs a read-only **Router Usage** tab directly in
**Device Settings → Advanced Settings** on the router. It reads the router's own
statistical flow files and shows Today / This week / This month / This year plus
a daily chart — so it keeps working even when this Mac app is closed or the Mac
is off.

See [zlt-x25-pro-toolkit](https://github.com/GideonBature/zlt-x25-pro-toolkit)
(`README.md` → Router Usage tab, and `ui/` for the CGI/page sources).

## Notes / future ideas

- The router's firmware also has rolling daily statistics in
  `/data/local/run/sys_*_statistical_flow` (binary doubles, e.g. current-month
  daily values). That is only readable via root; a small read-only router helper
  could backfill the daily chart. Not needed for the aggregate counter above.
- The firmware's `TRAFFIC_STAT` page is unreachable/broken for this admin account
  (`TRAFFIC_INTERFACE_LIST` gives `LIMITED_ACCESS`; `TRAFFIC_DAY_STAT` rejects
  parameters), which is why the app builds its own daily history.
- Changing refresh interval below 10 s is clamped.
- Uninstall: quit the app, delete `~/Applications/ZLTRouterUsage.app` and
  `~/Library/Application Support/ZLTRouterUsage/`.
