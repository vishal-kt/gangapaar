# Shuklaganj Streets — Demo Readiness, Stabilization & Remaining Development Prompt

## Mission

You are the lead Godot engineer working on **Shuklaganj Streets**. Continue from the existing repository and the completed Phase 7 implementation. Your immediate priority is to produce a reliable, demonstrable game build for a client, then continue the remaining development phases based on the project's existing roadmap and documentation.

Do not rebuild the project, replace working systems, or silently change established architecture. Work incrementally, inspect before editing, and document every meaningful change.

## 1. Non-negotiable project constraints

Preserve all of the following unless the project owner explicitly approves a change:

- **Godot 4.3-stable**. Do not upgrade the engine.
- **Mobile renderer**.
- **Strictly typed GDScript 2.0**.
- **Android-first and fully offline** gameplay.
- **SaveSchema v2**. Do not bump the schema or break existing saves.
- Existing autoloads and their responsibilities. Do not add new autoloads without approval.
- Existing player and motorcycle collision layers/masks.
- Existing scene structure, resource paths, input mappings, and established architecture.
- Existing NPC dialogue, shopkeepers, schedules, and pedestrian behaviour.
- Existing chunk streaming and world data.
- No `RigidBody3D` or per-frame `RayCast3D` additions for traffic.
- Avoid introducing paid services, mandatory accounts, online dependencies, or cloud requirements.

The current Phase 7 report states that the traffic implementation uses a persistent `MainWorld/TrafficManager/ActivePool`, separate from chunks and the player motorcycle. Traffic caps are LOW=3, MEDIUM=6, HIGH=10. Preserve these decisions.

## 2. Known project status at handoff

Phase 7 Stages 1–9 have been implemented and documented.

Reported additions include:

- TrafficPool and TrafficSpawnPolicy.
- TrafficManager and persistent ActivePool.
- JunctionController and TrafficSignalVisual.
- PedestrianCrossingAdvisor.
- TrafficPlayerAwareness.
- TrafficAudioPool.
- TrafficLodScheduler.
- Integration with NpcSpawner and NpcController.
- Six new Phase 7 test suites.
- Traffic documentation and final audit reports.

The agent reported **215 cumulative checks** across 14 suites and a static audit with **0 errors and 0 warnings**.

Important: these are reported static/audit results. The handoff explicitly says the following were not executed or verified:

- Godot headless test suite.
- Live gameplay walkthrough.
- Android APK export.
- Real Android device verification and FPS/RAM profiling.

Do not describe these four items as passed until they have actually been run and evidenced.

## 3. First task — inspect the real repository

Before modifying anything:

1. Inspect `project.godot`, the folder structure, current scenes, scripts, resources, tests, and data files.
2. Read at least:
   - `docs/ARCHITECTURE.md`
   - `docs/CHANGELOG.md`
   - `docs/PHASE_7_FINAL_REPORT.md`
   - `docs/PHASE_7_FINAL_AUDIT.md`
   - `docs/TRAFFIC_SYSTEM.md`
   - `docs/TRAFFIC_MANAGER.md`
   - `docs/TRAFFIC_RULES.md`
   - `docs/PEDESTRIAN_TRAFFIC.md`
   - `docs/PLAYER_TRAFFIC_INTEGRATION.md`
   - `docs/TRAFFIC_OPTIMIZATION.md`
3. Read the earlier phase reports and any roadmap, milestone, TODO, or design documents to identify the actual planned work after Phase 7.
4. Inspect `tests/run_tests.gd` and all 14 registered suites.
5. Confirm the active branch and working-tree state. Do not overwrite or discard user changes.
6. Create a short baseline report listing:
   - Current project version and engine configuration.
   - Main entry scene and Android export configuration.
   - Current test registration and test count.
   - Existing known limitations.
   - Actual remaining roadmap phases and their documented requirements.

Do not invent Phase 8 features. If the roadmap does not define Phase 8 clearly, report the ambiguity and propose a scoped plan for approval rather than silently creating a new direction.

## 4. Phase 7.5 — stabilization and verification

This phase is the immediate priority. Do not add unrelated gameplay features.

### 4.1 Run the actual Godot test suite

Determine whether Godot 4.3-stable is available.

If available, run the repository's actual test command from the project root:

```bash
godot --headless -s res://tests/run_tests.gd
```

If the executable is named differently, use the correct executable and document the exact command.

Requirements:

- Capture the complete output and exit code.
- Confirm all 215 expected checks are discovered and executed.
- Check for parser errors, runtime errors, failed assertions, resource loading failures, and unexpected warnings.
- If tests fail, identify the root cause and fix only confirmed defects.
- Rerun the full suite after every relevant fix.
- Do not weaken, delete, skip, or fake tests to obtain a passing result.
- Do not count static text searches or Python mirror checks as actual Godot runtime tests.

If Godot is unavailable:

- Do not claim the tests passed.
- Check whether the environment can safely use an already-installed Godot 4.3 executable or an approved installation route.
- Do not silently upgrade the engine or modify project compatibility.
- Record the exact blocker, the attempted commands, and the evidence needed from a machine with Godot 4.3.
- Continue only with tasks that can be performed reliably without pretending runtime verification occurred.

### 4.2 Static audit

Repeat the existing static audit and compare the results with the Phase 7 final audit.

Check:

- GDScript syntax-sensitive patterns and type consistency.
- Scene/resource references and NodePaths.
- Signal connections and disconnections.
- Duplicate identifiers and local variable conflicts.
- JSON data integrity and road-network references.
- Collision layers and masks.
- Autoload list and project settings.
- SaveSchema v2 compatibility.
- No accidental engine-version or renderer change.

Static audit results must be reported separately from runtime test results.

### 4.3 Live gameplay walkthrough

Use Godot 4.3-stable and the actual project. Test the following flows:

1. Game boots into the expected main menu or starting scene.
2. New game starts correctly.
3. Player can move on foot.
4. Player can mount, ride, stop, park, and dismount the motorcycle.
5. Camera and mobile controls behave correctly.
6. World chunks load and unload without visible breaks.
7. Traffic vehicles spawn and despawn at valid ports.
8. Traffic respects Indian left-hand traffic.
9. Bazaar signal phases behave correctly and do not conflict.
10. Mohalla priority/FIFO reservations work and stale reservations expire.
11. Pedestrian crossing awareness works without deadlocks.
12. NPC dialogue, shopkeepers, and schedules still work.
13. Player/traffic separation behaves safely on foot and on the motorcycle.
14. Pause, resume, overlays, and audio behave correctly.
15. Save and load preserve the existing SaveSchema v2 data.

For every failed scenario, record reproduction steps, expected result, actual result, severity, and fix. Do not mark a scenario as passed if it was not actually observed.

### 4.4 Regression and compatibility

Pay particular attention to:

- Player and motorcycle collision masks.
- AI traffic collision mask.
- NPC pool reset behaviour.
- Dialogue and shop interactions.
- Pause and overlay gating.
- Chunk readiness and traffic spawn policy.
- Audio pool voice limit and reuse.
- LOD scheduling and hysteresis.
- Save/load compatibility.

Do not modify unrelated systems just to make the demo look different.

## 5. Demo Build — deliver something the client can install or view

The demo is a deliverable, not a claim that the full game is finished.

### 5.1 Demo scope

Use the existing playable world and systems. Prefer a short, polished, stable gameplay loop over adding new features.

The client should be able to see, where already implemented:

- The Shuklaganj Streets environment.
- Player movement and motorcycle gameplay.
- The Indian left-hand-traffic road environment.
- AI traffic and working junction behaviour.
- Pedestrian/NPC presence and interactions.
- Existing shops/dialogue where stable.

Do not fabricate features that do not exist. Do not replace real gameplay with a static mockup or a fake video.

### 5.2 Demo stability

- Ensure the main entry scene launches reliably.
- Avoid debug overlays, test-only controls, and development clutter in the client-facing build.
- Keep a development build separate from the demo export.
- Do not remove gameplay systems just to hide bugs; fix confirmed demo-blocking defects.
- If a feature is unstable, either fix it or clearly exclude it from the demo scope and report why.
- Preserve offline operation.

### 5.3 Android export

Inspect the existing Android export presets and project configuration.

If Android export tools are available:

1. Confirm Godot 4.3 export templates are installed.
2. Confirm Android SDK/JDK paths and compatibility.
3. Confirm package identifier, app name, version, orientation, architecture, permissions, and signing configuration.
4. Export an **ARM64-v8a APK** suitable for direct client installation.
5. Prefer a debug/demo signing configuration unless a release keystore has been supplied. Never invent or expose signing secrets.
6. Save the APK in a clearly named output directory such as `build/demo/`.
7. Record file size, build timestamp, version, export command/settings, and SHA-256 checksum.
8. Confirm the exported file exists and is non-empty.

If Android export is blocked:

- Do not create a fake APK or rename another file to `.apk`.
- Record the missing dependency and exact setup required.
- If the project can be run in the editor, prepare a desktop/editor demonstration as a temporary fallback, clearly labelled as such.
- Do not call a desktop build an Android demo.

### 5.4 Real-device verification

If an Android device and required connection are available:

- Install the APK.
- Launch it from a clean start.
- Verify touch controls, orientation, camera, audio, and gameplay.
- Test a representative traffic/intersection/pedestrian scenario.
- Check for crashes, freezes, missing resources, and severe frame drops.
- Record device model, Android version, test duration, FPS observations, and memory observations where measurable.

If no device is available, mark device verification as **BLOCKED / NOT TESTED**. Do not infer device compatibility from a successful export.

## 6. Phase 8 and later — complete the actual remaining roadmap

After Phase 7.5 and the demo deliverable are addressed:

1. Use the roadmap and earlier phase reports found during repository inspection to identify the next approved phase.
2. Summarize the phase objective, dependencies, affected systems, risks, acceptance criteria, and test plan.
3. Preserve all non-negotiable constraints in Section 1.
4. Break the phase into small sequential stages.
5. Implement one stage at a time.
6. Before each stage, inspect relevant existing systems and identify integration points.
7. After each stage, run focused tests and update documentation.
8. After the final stage, run the complete test suite and regression audit.
9. Do not start a later phase while a critical defect from the current phase remains unresolved.
10. Do not add scope that is not supported by the roadmap or explicitly approved by the owner.

If the documented Phase 8 scope is missing or incomplete, produce `docs/PHASE_8_PROPOSAL.md` with options and trade-offs, but wait for owner approval before implementing speculative features.

## 7. Quality and engineering rules

- Use strictly typed GDScript 2.0.
- Follow the project's established naming, folder, scene, and resource conventions.
- Prefer small, reversible changes.
- Avoid duplicate systems and duplicate sources of truth.
- Avoid unnecessary per-frame work, allocations, and expensive physics queries.
- Keep Android/mobile performance in mind.
- Keep all core gameplay offline.
- Preserve existing save data and backward compatibility.
- Do not add dependencies unless necessary and approved.
- Do not claim a test, export, or device check happened unless it actually happened.
- Never hide a failure by weakening a test or changing the expected result without a justified design correction.
- Do not delete documentation or historical reports.
- Update `docs/ARCHITECTURE.md` and `docs/CHANGELOG.md` only when the architecture/version genuinely changes.

## 8. Required deliverables

Create or update the following documentation:

### A. `docs/PHASE_7_5_STABILIZATION_REPORT.md`

Include:

- Environment and Godot version.
- Exact test commands and results.
- Actual number of tests executed.
- Static audit results.
- Live gameplay checklist with PASS / FAIL / BLOCKED / NOT TESTED.
- Bugs found and fixes made.
- Remaining blockers.

### B. `docs/DEMO_BUILD_REPORT.md`

Include:

- Demo scope and included features.
- Main scene and launch flow.
- Export configuration.
- APK path, size, and SHA-256 if successfully exported.
- Device verification results, if performed.
- Known limitations and excluded features.
- Exact client installation instructions.
- Clear distinction between verified and unverified items.

### C. Phase 8 documentation

Use the existing project naming convention. If the scope is unclear, create `docs/PHASE_8_PROPOSAL.md` and wait for approval.

### D. Final handoff summary

At completion, report:

1. Files added, modified, and removed.
2. Tests actually executed and their results.
3. Static audit results.
4. Gameplay scenarios actually tested.
5. Whether an Android APK was successfully exported.
6. Whether it was installed and tested on a real device.
7. Exact location of the demo artifact.
8. Remaining blockers and risks.
9. Recommended next action.

## 9. Definition of done

The immediate demo-readiness task is complete only when:

- The actual Godot test suite has been run, or its blocker is documented honestly.
- Static audit is complete.
- The core gameplay walkthrough is complete, or untested scenarios are explicitly listed.
- A genuine Android APK has been exported, or the export blocker is documented.
- Device verification has been performed, or is explicitly marked not tested.
- Demo documentation is complete.
- No existing architecture or SaveSchema v2 constraint has been broken.

The wider game-development work is complete only when all remaining roadmap phases have been implemented, tested, documented, and reviewed against their acceptance criteria.

## 10. Start now

Begin with repository inspection and a baseline report. Then execute Phase 7.5 stabilization in order. Prioritize the smallest reliable client demo over speculative new features.

Do not stop after writing a plan if the required tools are available. Perform the work, test it, fix confirmed defects, and produce the deliverables. If blocked by missing Godot, Android SDK, export templates, or hardware, continue with the safe work that is possible and provide exact, actionable setup instructions for the blocked steps.

**Final rule: Be honest about verification. “Implemented”, “static-audit passed”, “headless tests passed”, “gameplay tested”, “APK exported”, and “device verified” are six different claims. Report each separately.**
