# Downloads

The complete Android Emulator app contains the Google emulator runtime, Android
17 Google Play image, and adb (about 4 GB installed), so it is distributed as a
GitHub Release asset rather than in Git history.

Download all seven `AndroidEmulator-1.2.0-macOS-arm64.tar.xz.part-01` … `.part-07`
assets from the [Android Emulator v1.2.0 release](https://github.com/GideonBature/macos-utility/releases/tag/android-emulator-v1.2.0).
They are 300 MB pieces of one compressed archive, split for reliable upload to
GitHub Releases. Its SHA-256 is in the repository's [checksums](../../SHA256SUMS.txt).

```sh
cat AndroidEmulator-1.2.0-macOS-arm64.tar.xz.part-* > AndroidEmulator-1.2.0-macOS-arm64.tar.xz
tar -xJf AndroidEmulator-1.2.0-macOS-arm64.tar.xz
```
