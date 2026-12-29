# GitHub Actions CI/CD Setup — Shuklaganj Streets (Godot 4.3-stable)

This pipeline lets you develop **Shuklaganj Streets** on a low-spec laptop (Intel i3-5005U, 4 GB RAM, Intel HD Graphics 5500) without opening Godot locally. GitHub's cloud Ubuntu runners handle static validation, resource importing, all headless automated tests, and Android ARM64 APK export.

---

## 1. What the Workflow Does

Workflow file: `.github/workflows/godot-android-ci.yml`  
Static validator: `tools/validate_project.py` (Python 3 stdlib only, zero pip packages)

It runs **two sequential jobs** on `ubuntu-22.04`:

1. **`validate-and-test`** *(runs first; blocks APK export on any failure)*
   - Runs `python3 tools/validate_project.py --report build/ci/static_validation_report.md` (checks `project.godot`, `4.3`/`Mobile` renderer, 7 autoloads + acyclic DAG, `export_presets.cfg`, `SaveSchema` v2, collision masks, JSON, `res://` paths, `.tscn` `load_steps` & `NodePath`s, GDScript hygiene & static cross-refs, zero-autoload test isolation, `EventBus` signals, offline policy, traffic physics rules, and road network cross-refs).
   - Downloads & caches official **Godot `4.3-stable`** Linux binary and asserts `godot --version` contains `4.3.stable`.
   - Imports project resources headlessly (`godot --headless --import --quit`) so `.godot/global_script_class_cache.cfg` is generated cleanly.
   - Runs `godot --headless -s res://tests/run_tests.gd`, captures logs and exit code, parses `Result: <passed> passed, <failed> failed`, and fails if any test fails or if no summary line is emitted.
   - Publishes a summary in the run page and uploads artifact **`Shuklaganj-Streets-Test-Reports`** (retained 14 days).

2. **`export-android-arm64`** *(runs only after `validate-and-test` succeeds)*
   - Reuses cached Godot `4.3-stable` binary and caches **only the Android export templates** (`android_debug.apk`, `android_release.apk`, `version.txt`) to keep cache size small and fast.
   - Configures Java 17 (Temurin) and Android SDK (`platform-tools`, `platforms;android-34`, `build-tools;34.0.0`).
   - Generates a **throwaway debug keystore** inside `/tmp/ci_debug.keystore` at build time (no secrets committed or required) and configures `$HOME/.config/godot/editor_settings-4.tres` plus Godot 4.3 `GODOT_ANDROID_KEYSTORE_DEBUG_*` env vars.
   - Exports `build/demo/shuklaganj_streets_demo_arm64.apk` using the project's existing `"Android"` preset (`arm64-v8a`, `permissions/internet=false`, `version/code=4`, `0.7.5-demo`).
   - Verifies the APK exists, is `> 1 MB`, passes `unzip -t`, and contains `lib/arm64-v8a/libgodot_android.so`.
   - Logs file size + SHA-256 checksum to the run summary and uploads artifact **`Shuklaganj-Streets-Android-ARM64`** (retained 14 days). On failure, uploads `Shuklaganj-Streets-Android-Export-Log`.

---

## 2. One-Time GitHub Setup (No Local Godot Needed)

This workspace currently has no `.git` directory, so push it to your GitHub repository once:

1. Create a GitHub repository (e.g., `shuklaganj-streets`). **Public** repos get unlimited free GitHub Actions minutes for standard runners; **Private** repos include 2,000 free Linux minutes/month.
2. Push this project (including `.github/workflows/godot-android-ci.yml`, `tools/validate_project.py`, `project.godot`, `export_presets.cfg`, `scenes/`, `scripts/`, `data/`, `assets/`, `tests/`, `docs/`).
   - `.gitignore` already excludes `.godot/`, `/build`, `debug.keystore`, and `.env`.
   - **Never commit** `.keystore` files, passwords, or `.env` files.
3. On GitHub, verify **Settings → Actions → General → Workflow permissions** allows GitHub Actions to run (read permission is sufficient — the workflow already declares `permissions: contents: read`).

---

## 3. Recommended Simple Day-to-Day Workflow

1. Ask your coding agent to make a change or fix a bug.
2. Push the changes to your `main` (or `master`) branch on GitHub.
3. Open **GitHub → Repository → Actions**.
4. Wait for the workflow run (`Godot 4.3 CI & Android ARM64 Build`) to turn green.
   - Tip: To verify tests first without building an APK, click **Run workflow**, uncheck **`export_android`**, and run once. Once green, run again with **`export_android`** checked.
5. Open the successful run → scroll to **Artifacts** → download **`Shuklaganj-Streets-Android-ARM64`**.
6. Unzip the downloaded file on your laptop or phone, copy `shuklaganj_streets_demo_arm64.apk` to your ARM64 Android phone, and install it (enable "Install unknown apps" when prompted).

---

## 4. How to Trigger Manually

- Automatic: every `push` and `pull_request` targeting `main` or `master`.
- Manual: **GitHub → Actions → Godot 4.3 CI & Android ARM64 Build → Run workflow**.
  - Toggle `export_android = false` for fast headless tests only.
  - Toggle `export_android = true` (default) for tests + ARM64 APK export.

---

## 5. How to Read Test Results

Open any run in **GitHub → Actions**:
- **Summary tab:** Shows the full Markdown table from `static_validation_report.md`, the `Result: X passed, Y failed` line from `tests/run_tests.gd`, and (if exported) the APK size & SHA-256 checksum.
- **Artifacts tab:** Download `Shuklaganj-Streets-Test-Reports` for:
  - `static_validation_report.md`
  - `godot_import.log`
  - `test_results.log`

---

## 6. Secrets & Release Signing

- **Demo debug APK builds (current default):** Require **zero GitHub Secrets**. An ephemeral debug keystore is generated inside `/tmp` during each job and discarded when the runner shuts down.
- **Future Play Store / Release APK signing (optional, not enabled yet):** If you later want permanently signed release APKs, generate a keystore locally and store these **4 repository secrets** under **Settings → Secrets and variables → Actions** (never commit them):
  - `ANDROID_RELEASE_KEYSTORE_BASE64`
  - `ANDROID_RELEASE_KEYSTORE_PASSWORD`
  - `ANDROID_KEY_ALIAS`
  - `ANDROID_KEY_PASSWORD`

---

## 7. Free-Tier Limits & Optimization

GitHub-hosted `ubuntu-22.04` runners are **not unlimited on private repos**:
- **Public repository:** Free unlimited standard runner minutes.
- **Private repository (GitHub Free plan):** **2,000 minutes/month** and **500 MB** artifact storage.
- **Optimizations already configured:**
  - `concurrency` cancels outdated runs if you push twice quickly.
  - Godot `4.3-stable` binary, slimmed Android templates (`~220 MB` vs `~1.1 GB`), and `.godot` import cache are all cached with `actions/cache@v4`.
  - Artifact retention is capped at **14 days** so old APKs do not eat your 500 MB quota.
  - Delete old APK artifacts manually from the Actions UI if your private repo approaches storage limits.

---

## 8. Common Errors & Fixes

| Symptom | Likely Cause | Fix |
|---|---|---|
| `Test runner did not emit a 'Result:' summary line.` | GDScript parse error or crash during `run_tests.gd` | Open `Shuklaganj-Streets-Test-Reports` → `test_results.log` and `godot_import.log` for the exact line number. |
| `Expected Godot 4.3.stable, got: ...` | Wrong cached binary or release URL | Bump the cache key suffix (`-v2`) in `.github/workflows/godot-android-ci.yml`. |
| `apksigner` / `zipalign` missing in `android_export.log` | Android SDK `build-tools;34.0.0` did not install | Re-run job or check `Install required Android SDK packages` step log. |
| `APK is missing lib/arm64-v8a/libgodot_android.so` | Preset architecture changed | Ensure `architectures/arm64-v8a=true` in `export_presets.cfg`. |
| Android says `"App not installed"` | Older build signed with a different ephemeral CI keystore, or non-ARM64 phone | Uninstall the previous Shuklaganj Streets demo APK before installing the new CI debug APK, and verify the phone is `arm64-v8a`. |

---

## 9. Running the Same Checks Locally (Optional)

If you later use a stronger machine with Python 3 and Godot `4.3-stable`:

```bash
# Static validation (works even on your i3 laptop — takes ~1 second, no Godot needed!)
python3 tools/validate_project.py --report build/ci/static_validation_report.md

# Headless import & 215-check test suite (requires Godot 4.3-stable)
godot --headless --import --quit
godot --headless -s res://tests/run_tests.gd

# Debug APK export (requires Godot 4.3-stable + 4.3 Android templates + Java 17 + Android SDK)
mkdir -p build/demo
godot --headless --export-debug "Android" build/demo/shuklaganj_streets_demo_arm64.apk
```
