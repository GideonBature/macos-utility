# Performance check — ZLT Router Usage

Measured on 2026-12-17 between 07:44 and 08:00 WAT on the test Mac
(macOS 27.3 build 26C62, arm64). The app had all UI windows closed for the idle
sample and was polling the X25 PRO every 60 seconds.

## Summary

| Check | Result |
|---|---|
| Average CPU (60 s, 31 × 2 s samples) | **0.077 %** |
| Max CPU sample | **2.3 %** for one 2-second sample at the scheduled poll |
| CPU after dashboard was opened | one 9.6 % sample, then back to ~0 % |
| CPU-time accumulated | 0.51 s over 13 min 22 s process lifetime (~0.06 %) |
| Idle memory (phys_footprint) | **19 MB** (20 MB peak) |
| Idle RSS (ps) | ~73–77 MB; `top MEM` 19–20 MB |
| Memory after opening the dashboard | RSS ≈ 112 MB, transient top sample 162 MB; stays ~112 MB after close, resets on relaunch |
| Threads | 4–8 steady; 13–14 transient during startup/dashboard load |
| Kernel-reported energy (60 s sample incl. a poll) | **7.29 mJ → 0.1215 mW average** |
| CPU time in that 60 s | 0.0017 s (0.003 %) |
| Instructions / cycles (60 s) | 132.9 M instructions / 115.8 M cycles |
| Disk I/O (60 s) | 20 KB written; 0 bytes read; 0 page-ins |
| Network (steady) | ~1 HTTP request per 60 s (`cmd 337`); login adds 232/100/233 plus identity 43/401 on launch only |
| Crash reports | none |
| Child processes | none |

`ri_energy_nj` from `proc_pid_rusage(RUSAGE_INFO_V6)` was used for the energy
estimate. On AC power (`pmset -g batt`: 80 %, AC attached, not charging), so a
battery-discharge delta could not be measured; the 0.12 mW figure corresponds
to about 2.9 mWh per day, i.e. negligible for a Mac battery.

## Method

- CPU/memory/threads: `top -l 31 -s 2 -pid <pid> -stats pid,cpu,mem,threads,time,ports`
  after a fresh launch, no window opened.
- Memory detail: `footprint <pid>` (phys_footprint 19 MB, peak 20 MB) and
  `vmmap --summary <pid>`.
- Energy/CPU/instructions/disk: a small `proc_pid_rusage(RUSAGE_INFO_V6)` sampler run for 60 s.
- Network cadence: the app's `debug.log` timestamps (`fetched ...` lines ~60 s apart).

## What can cause a hiccup

- **Opening the Dashboard** is the largest memory cost (RSS 73 → 112 MB; a 162 MB
  transient sample) and gave the only large CPU sample (9.6 % for one 2 s window).
  It does not return to 19 MB after closing until the app is relaunched. Not a
  crash or leak, just SwiftUI/Charts caches. If memory is tight, quit and reopen
  after using the dashboard, or leave it closed (the menu-bar popover is cheap).
- **Refresh interval**: default 60 s; the UI clamps to 10–3600 s. 10 s means 6×
  the already tiny request volume.
- **Sleep/wake**: the Mac paused polling for a 10-minute sleep during the test.
  After wake the app fetches again and credits the whole delta to that day; it
  cannot split it over days. This is a data accuracy caveat, not a performance issue.
- **Router single-session limit**: if another web login replaces the session,
  the app switches to `authRequired` and **stops polling** (no busy retry loop)
  until you press Reconnect.
- **GPU**: per-process GPU counters need root (`powermetrics` refuses non-root).
  The app has no continuous animation or custom GPU workload; SwiftUI only
  renders when a window or the menu popup is visible. No measurable GPU concern.
- No busy loops, no child processes, no open sockets between polls, and no
  background network connection other than the 60 s read.
