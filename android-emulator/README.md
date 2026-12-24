# Android Emulator

<img src="previews/icon.png" width="152" alt="Android Emulator app icon">

A self-contained Apple-silicon macOS app for the **Android Emulator**. It opens a
fresh Android 17 Google Play phone without opening Android Studio and keeps the
virtual device's data between launches.

![Fresh Android 17 phone home screen](previews/android-emulator-home.webp)

## Download & install

1. Download all seven files named
   `AndroidEmulator-1.2.0-macOS-arm64.tar.xz.part-01` through `.part-07` from
   the [Android Emulator v1.2.0 release](https://github.com/GideonBature/macos-utility/releases/tag/android-emulator-v1.2.0).
   They are 300 MB pieces of one compressed archive, split for reliable upload
   to GitHub Releases.
2. Put them in one folder, reassemble and extract (Terminal):

   ```sh
   cat AndroidEmulator-1.2.0-macOS-arm64.tar.xz.part-* > AndroidEmulator-1.2.0-macOS-arm64.tar.xz
   shasum -a 256 AndroidEmulator-1.2.0-macOS-arm64.tar.xz
   tar -xJf AndroidEmulator-1.2.0-macOS-arm64.tar.xz
   ```

   The SHA-256 should be
   `4256002b554ae65e50a6d418635e8aff2db362bf727f6f6dc342a0f3eae33cbb`.
3. Drag **Android Emulator.app** to `/Applications`.
4. Open Android Emulator. On first launch, click **Allow** when macOS asks for
   camera access.

The SHA-256 is also in the repository's [`SHA256SUMS.txt`](../SHA256SUMS.txt).

The app is **ad-hoc signed** (not notarized by Apple). If macOS blocks a
downloaded copy: right-click the app → **Open** → **Open**. Only download it
from this repository.

- **Requirements:** Apple silicon, macOS 13 or newer, a built-in camera. 8 GB
  RAM is the minimum; 16 GB or more gets the 8-vCPU / 6 GB profile.
- **Size:** about 4 GB installed. The phone data plus Quick Boot snapshot adds
  roughly 7 GB after the first run, so allow around 12 GB free.
- **Included runtime:** Android Emulator 37.3.10.0, Android 17 / API 37
  Google Play `arm64-v8a` system image, and adb 37.0.3. Android Studio, Java,
  and a separate SDK are **not** needed to run the app.

## Camera

The launcher selects the Mac's built-in wide-angle camera with AVFoundation,
matches it to the emulator's current `webcamN` label, and forces both camera
slots to that label on every launch. On the test Mac that is **MacBook Pro
Camera — `webcam1`**. Android Studio or AVD camera settings cannot override it.

If camera access was previously denied: **System Settings → Privacy & Security →
Camera**, enable **Android Emulator**, then relaunch.

Both camera slots point to the same built-in webcam. macOS allows that physical
camera to be opened only once, so Android exposes it as a single back-facing
camera; there is no separate front-facing camera. The launcher asks macOS for
camera permission on a new install and refuses to start with the wrong camera
if no built-in camera is available.

## Performance

v1.2.0 focuses on the path that actually changed the numbers on this Mac
(12-core M4 Pro, 24 GB, macOS 27.3.1):

| Setting | Result in the small controlled test |
| --- | --- |
| Default ANGLE GLES path (4 vCPU / 4 GB) | 34.14 s and 34.20 s cold boot |
| Forced native host GPU (`-gpu host`, same resources) | 19.41 s and 19.82 s cold boot |
| Settings launch, host GPU, 4 vCPU / 4 GB | median 0.93 s across six launches |
| Settings launch, host GPU, 8 vCPU / 6 GB | median 0.53 s across six launches |
| 720 × 1600 display test | no boot improvement, so the crisp 1080 × 2400 display was kept |

The launcher therefore always passes `-gpu host`, `-cores`, and `-memory`. It
selects **8 vCPUs + 6,144 MB** on Macs with at least 8 cores and 16 GB RAM;
smaller Macs use **4 vCPUs + 4,096 MB** (or 3,072 MB below 8 GB). It also adds
`-no-metrics`, keeps `-no-boot-anim`, and retains Quick Boot snapshots. The
settings are written into the standalone AVD's `config.ini` as well.

The final app logged an **18.3 s** first cold boot and a **6.6 s** snapshot
resume on the test Mac. These are single-machine measurements, not a promise
for every workload.

## Virtual phone data

- Device: `~/Library/Application Support/Android Emulator/avd/Android_Emulator.avd`
- Log: `~/Library/Logs/Android Emulator/emulator.log`
- Bundled adb: `/Applications/Android Emulator.app/Contents/Resources/sdk/platform-tools/adb`
- Display: 1080 × 2400 at 420 dpi; 8 vCPUs and 6 GB RAM on the test Mac

The app creates a fresh, separate phone. It does **not** copy, connect to, or
change your existing Android Studio AVDs.

To reset the phone (quit the emulator first):

```sh
rm -rf "$HOME/Library/Application Support/Android Emulator"
```

To uninstall, drag Android Emulator to the Trash and remove that folder and
`~/Library/Logs/Android Emulator`. The macOS camera permission is separate.

## Icon

The v1.2.0 icon is an emerald glass tile, polished phone hardware, an
immersive screen, and a luminous Android bugdroid. Its 1024 px master is
[`Resources/AppIcon.png`](Resources/AppIcon.png); the macOS icon set is
[`Resources/AppIcon.icns`](Resources/AppIcon.icns).

Regenerate the PNG, all iconset sizes, and the ICNS (requires Pillow and numpy):

```sh
python3 scripts/make_icon.py
```

## Build from source

Requires macOS 13+, Xcode's Swift toolchain, and the following installed in
Android Studio's SDK Manager:

- Android SDK Platform-Tools
- Android Emulator
- Android 17.0 (API 37) Google Play ARM 64 system image

```sh
cd android-emulator
./build.sh
```

`build.sh` finds the SDK at `~/Library/Android/sdk` by default (or
`ANDROID_SDK_ROOT`), compiles the Swift launcher, copies in the emulator,
system image, and adb, removes disk-image-incompatible AppleDouble metadata,
and ad-hoc signs the app. It writes `.build/Android Emulator.app`.

Create a drag-to-install disk image from that build with:

```sh
./scripts/package_dmg.sh
```

This writes `.build/Android Emulator.dmg` containing the app, a `Read Me.txt`,
and an Applications shortcut. The downloadable release archive is just the
built `Android Emulator.app` plus its license notices.

## Files

- `Sources/Launcher.swift` — native Swift launcher, webcam selection, AVD
  setup, performance profile, and emulator hand-off
- `Resources/` — icon, Info.plist, clean AVD template, Google license/notices
- `scripts/` — icon generator and DMG packager
- `previews/` — app icon and clean phone screenshot

## License and notices

The launcher source is MIT-licensed under this repository's [`LICENSE`](../LICENSE).
The bundled Android Emulator, Android system image, and adb are Google software
under their own terms; the emulator license and notice files are included in
the app and in [`Resources/`](Resources/). Android is a trademark of Google LLC.
This project is not affiliated with or endorsed by Google.
