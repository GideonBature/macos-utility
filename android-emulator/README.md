# Android Emulator

<img src="previews/icon.png" width="152" alt="Android Emulator app icon">

A self-contained Apple-silicon macOS app for the **Android Emulator**. It opens a
fresh Android 17 Google Play phone without opening Android Studio and keeps the
virtual device's data between launches.

![Fresh Android 17 phone home screen](previews/android-emulator-home.webp)

## Download & install

1. Download all seven files named
   `AndroidEmulator-1.2.1-macOS-arm64.tar.xz.part-01` through `.part-07` from
   the [Android Emulator v1.2.1 release](https://github.com/GideonBature/macos-utility/releases/tag/android-emulator-v1.2.1).
   They are pieces of one compressed archive, split for reliable upload to
   GitHub Releases.
2. Put them in one folder, reassemble and extract (Terminal):

   ```sh
   cat AndroidEmulator-1.2.1-macOS-arm64.tar.xz.part-* > AndroidEmulator-1.2.1-macOS-arm64.tar.xz
   shasum -a 256 AndroidEmulator-1.2.1-macOS-arm64.tar.xz
   tar -xJf AndroidEmulator-1.2.1-macOS-arm64.tar.xz
   ```

   The SHA-256 should be
   `244026be5b6c5618798e14d37db7adebde0beb6e6f7c77f6781628873cc3d2e7`.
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

## Performance and compatibility

The GPU renderer is deliberately left on **`auto`** in v1.2.1. On this macOS
27.3.1 / Android 17 combination, forcing `-gpu host` exposed only GLES 3.0 to
Android. Chromium WebView needs GLES 3.1 and aborted with `EGL_BAD_CONFIG: no ES
3.1 support`, which made Play Store sign-in bounce back to the sign-in screen.
`auto` uses Apple's host Vulkan with ANGLE for GLES 3.1, and the fixed app
reached Google's real account sign-in page.

The rest of the tuning stays:

- **8 vCPUs + 6,144 MB RAM** on Macs with at least 8 cores and 16 GB RAM;
  smaller Macs use 4 vCPUs + 4,096 MB (3,072 MB below 8 GB).
- `-no-metrics`, `-no-boot-anim`, a crisp 1080 × 2400 display, and Quick Boot
  snapshots.
- In a small test on the 12-core M4 Pro / 24 GB Mac, Android Settings launch
  median improved from **1.78 s** at 4 vCPU/4 GB to **1.43 s** at 8 vCPU/6 GB
  with the compatible `auto` renderer. A 720 × 1600 test gave no boot
  improvement, so 1080 × 2400 was kept.
- Fresh cold boot is roughly **34–37 s** with the automatic renderer; later
  Quick Boot resumes are much faster. The faster host-GPU boot number from the
  withdrawn v1.2.0 experiment is not used because that renderer broke sign-in.

The chosen CPU/RAM and `-gpu auto` arguments are passed at every launch and
written into the standalone AVD's `config.ini`.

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

The v1.2.1 icon is an emerald glass tile, polished phone hardware, an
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
