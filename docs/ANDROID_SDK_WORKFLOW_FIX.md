# Android SDK & ARM64 Build Workflow Fix — Shuklaganj Streets

**Repository:** `https://github.com/vishal-kt/gangapaar`  
**Branch:** `fix/phase7-traffic-and-optimization-tests`  
**Engine:** Godot `4.3-stable` (Mobile renderer, Android ARM64)  
**Workflow:** `.github/workflows/godot-android-ci.yml`

---

## 1. Original Failure & Root Cause

In GitHub Actions run `52573852055` (`https://github.com/vishal-kt/gangapaar/actions/runs/52573852055`):
- **Job 1 (`Static Audit & Headless Tests`)** passed completely (`success`), including static validation, Godot `4.3-stable` import, GDScript compilation, and all 215 tests.
- **Job 2 (`Export Android ARM64 Debug APK`)** failed at Step 9 (`Set up Android SDK` using `android-actions/setup-android@v3`).

**Root Cause:**
`android-actions/setup-android@v3` is deprecated/incompatible with current `ubuntu-22.04` runner Android SDK layouts and `cmdline-tools` resolution. Meanwhile, `ubuntu-22.04` already preinstalls the Android SDK at `/usr/local/lib/android/sdk` (including `cmdline-tools/latest/bin/sdkmanager`), or can install the official Google `commandlinetools-linux-11076708_latest.zip` directly without relying on the broken `setup-android@v3` action.

---

## 2. Files Changed

- `.github/workflows/godot-android-ci.yml`
  - Added `Validate Android export preset & project config` step (`export_presets.cfg` check for `name="Android"`, `platform="Android"`, `architectures/arm64-v8a=true`).
  - Replaced `android-actions/setup-android@v3` with `Configure Android SDK & Command Line Tools` (uses preinstalled `ANDROID_HOME`/`ANDROID_SDK_ROOT` `/usr/local/lib/android/sdk` with official `commandlinetools-linux-11076708_latest.zip` fallback) and `Install & verify required Android SDK packages`.
  - Verified `adb`, `apksigner`, and `aapt2` are on `PATH` before export.
  - Enhanced `Verify exported ARM64 APK` to check:
    - File exists and size >= 1 MB
    - Valid ZIP archive (`unzip -t`)
    - `AndroidManifest.xml` present
    - `lib/arm64-v8a/libgodot_android.so` present
    - No unexpected non-ARM64 (`x86`, `x86_64`, `armeabi-v7a`) or desktop (`.dll`, `.exe`, `libgodot.linuxbsd`) binaries
    - `aapt2 dump badging` confirms package `com.shuklaganjstreets.prototype` and `native-code: 'arm64-v8a'`
    - `apksigner verify` passes
- `docs/ANDROID_SDK_WORKFLOW_FIX.md` — this document.

---

## 3. SDK & JDK Versions

| Component | Version | Reason |
|---|---|---|
| Godot | `4.3-stable` | Pinned project engine version |
| JDK | `17` (`temurin` via `actions/setup-java@v4`) | Required by Android `cmdline-tools` / `sdkmanager` / `apksigner` |
| Android Platform | `platforms;android-34` | Matches `ANDROID_API_LEVEL: "34"` for Godot 4.3 |
| Android Build Tools | `build-tools;34.0.0` | Matches `ANDROID_BUILD_TOOLS: "34.0.0"` (`aapt2`, `apksigner`) |
| Android Platform Tools | `platform-tools` | Provides `adb` and standard SDK tools |
| Command Line Tools | Runner preinstalled `cmdline-tools/latest` (fallback `11076708_latest`) | Provides `sdkmanager` without `setup-android@v3` |

---

## 4. Required GitHub Secrets

**None.** The CI demo APK uses an ephemeral debug keystore generated per run at `/tmp/ci_debug.keystore` with standard Android debug credentials (`androiddebugkey` / `android`). No signing keys or secrets are committed to the repository.

---

## 5. How to Run Android Export Locally

1. Install Godot `4.3-stable` and Godot `4.3.stable` export templates.
2. Install JDK 17 and Android SDK (`platform-tools`, `platforms;android-34`, `build-tools;34.0.0`).
3. Configure Android SDK path and debug keystore in Godot Editor Settings (`Export -> Android`).
4. Run:
   ```bash
   godot --headless --import --quit
   godot --headless --export-debug "Android" build/demo/shuklaganj_streets_demo_arm64.apk
   ```

## 6. How to Download the APK from GitHub Actions

1. Open the successful workflow run in **Actions → Godot 4.3 CI & Android ARM64 Build**.
2. Scroll to **Artifacts** at the bottom of the run summary.
3. Download **`Shuklaganj-Streets-Android-ARM64`** (contains `shuklaganj_streets_demo_arm64.apk`, `apk_info.txt`, and `android_export.log`).

---

## 7. Validation Results & Remaining Limitations

- **Workflow Bash syntax (`bash -n`):** All `run:` blocks in `.github/workflows/godot-android-ci.yml` passed `bash -n` locally.
- **Live CI Export & APK Inspection:** Pending GitHub Actions run after pushing this fix (Godot `4.3-stable`, Android SDK, and Python 3 are not installed in the local Windows environment).
