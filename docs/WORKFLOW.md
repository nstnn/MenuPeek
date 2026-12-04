# Development workflow

Use Xcode and the shared `MenuPocket` scheme on macOS 14 or later. The checkout directory is `MenuPeek`; build outputs belong under ignored `build/DerivedData`. [`run.sh`](../run.sh) builds and launches this checkout's Debug app. It is a local launcher, not a packaging or deployment script.

## Build and test

From the repository directory:

```bash
xcodebuild -project MenuPocket.xcodeproj -scheme MenuPocket \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData build

xcodebuild -project MenuPocket.xcodeproj -scheme MenuPocket \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData test
```

`python3 scripts/check-repo-rules.py` runs first in CI and enforces the test-isolation rules: every test defaults suite uses a prefix from `TestDefaultsSweeper.suitePrefixes`, and tests never construct the real login-item or Carbon hotkey service. The Debug test host also traps any real login-item or hotkey registration. Tests that start a delegate must clean up its windows, Quick Add panel, and status item and restore native menus and the application appearance.

For a user-facing change, run the relevant tests and inspect the running app. In particular, exercise task-window opening, task writes and relaunch, empty and long lists, Command-N/W/Q/comma, native text editing, Settings reuse, and both appearances as applicable. For a theme change, check each Theme choice against the macOS appearance, including the menu bar count and a relaunch. For a Quick Add change, press Control-Option-N with another app frontmost, with the Today window or Settings key, and over a full-screen app. Check that MenuPocket does not become active, that Return saves and updates the menu bar count, that Escape, Command-W, clicking outside, and a second press discard the text, that native editing works and Command-Q/N/comma do nothing, and that a half-typed Today draft survives a capture. To check conflict reporting, register the same key from a throwaway process kept outside the repository and the app, once shared and once exclusive, and quit it between cases. For a menu bar glance change, right-click and Control-click the count and check the header on one line with its bar, the rows' order and truncation, the overflow and `Later · N remaining` lines, each action (Add Task… from an idle Later tab lands on Today; it is disabled during an edit, deletion confirmation, the category manager, or unavailable data), the Empty, All done, and Unavailable/Retry states, that Escape changes nothing and raises no window, that a primary click and a VoiceOver press still open Today after a glance (including right after a right-click), legibility with macOS in Light and in Dark (the glance follows the macOS appearance, not the Theme setting), and the VoiceOver header and "Show quick look" custom action. Check explicit launch versus quiet login startup separately, without changing real login registration to seed an automated test. Record unavailable UI or hardware checks as untested. Compilation and XCTest do not prove menu bar, Settings, or global hotkey interaction.

## Test artifact cleanup

Cleanup is part of completing every build/test/UI verification session, whether checks pass or fail. Identify the user's main app by its exact bundle and running path before testing; a `MenuPocket.app` name or bundle ID alone cannot distinguish it from a test host. Reuse `build/DerivedData` for routine checks when doing so will not overwrite the main app. Create separate outputs only when isolation requires them, and track every temporary Debug/Release host, baseline app, and renamed fixture you create.

Before reporting completion:

1. Finish any relaunch/persistence checks, save the required logs, `.xcresult` files, screenshots, and artifact identity, then quit each temporary app and confirm its process has exited. Do not move an app while a build or test is using it.
2. Unregister each temporary app's exact path from LaunchServices and move the `.app` bundle to macOS Trash using `FileManager.trashItem`. Preserve source, evidence, the main app, saved databases, preferences, and login-item state. Remove your own test bundles; do not sweep another active session's artifacts unless the user explicitly requests a wider cleanup.
3. Run `scripts/unregister-trashed-apps.sh`; macOS re-registers trashed copies, and the script exits non-zero while any remain registered. Verify the temporary original paths are gone. Verify the main app remains intact; report any cleanup blocker instead of silently leaving test apps behind.

Do not keep test apps for possible future use or leave them installed in `/Applications`. A user-requested final app is the retained product; disposable verification copies must be cleaned up without emptying Trash or deleting saved user data.

## Feature verification

Native steps for each area live in the [verify-menupocket skill](../.agents/skills/verify-menupocket/SKILL.md) and its [feature recipes](../.agents/skills/verify-menupocket/features/README.md). Run the focused test classes for the area first, then the full shared-scheme suite once on the final source.

Pointer drags (task and category reordering, Calendar drawing) need a physical mouse or trackpad. A synthetic drag split across tool calls can leave AppKit's drag loop waiting, and a sub-second drag shows no insertion line, so record such attempts as inconclusive, not as passes or failures.

Record results with the area's evidence: [Category handoff](TASK_CATEGORIES_HANDOFF.md), [Category reordering handoff](CATEGORY_REORDERING_HANDOFF.md), [Later regression](LATER_TASKS_REGRESSION.md) and [acceptance](LATER_TASKS_ACCEPTANCE.md), [Continuation handoff](TASK_CONTINUATION_HANDOFF.md), [Calendar handoff](CALENDAR_HANDOFF.md), and otherwise [Desktop regression](DESKTOP_TASK_REGRESSION.md) and [acceptance](DESKTOP_TASK_ACCEPTANCE.md). Keep user-operated and agent-operated observations apart.

## Schema upgrades

Each schema version is one-way: an older binary refuses a newer database, and a build refuses any version newer than it supports (`testNewerSchemaIsRejectedWithoutChangingDatabase`). `./install.sh` backs up `notes.sqlite` and preferences before replacing the app and refuses a newer saved schema. Without the installer, before the first real-data launch of a new schema, quit every MenuPocket copy, then `sqlite3 notes.sqlite ".backup <path>"` and run `PRAGMA integrity_check` on the copy; if a `-journal` file remains beside the database, do not copy files by hand. Never downgrade, reset, or hand-edit the version; restoring a backup is a separate deliberate decision that loses later changes. Fixture verification does not authorize opening the user's database or installing a release.

## GitHub CI

[`ci.yml`](../.github/workflows/ci.yml) runs the rule checks, the Debug hosted suite, the native-Undo test in its own process, and a Release build on pull requests and pushes to `main`. It does not cover interface, login-item, or system checks.

## Local Release and login-item checks

For a local install, run `./install.sh` (`--help` for options). It builds Release from the working tree, backs up data and preferences, replaces `/Applications/MenuPocket.app` recoverably, and preserves login registration. It does not run tests or establish native/system acceptance. If an installer is killed before its exit trap runs, verify it is no longer active before removing `/Applications/.MenuPocket-install.lock`.

Build a local Release app with the same scheme:

```bash
xcodebuild -project MenuPocket.xcodeproj -scheme MenuPocket \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData build
```

The expected product path is `build/DerivedData/Build/Products/Release/MenuPocket.app`. This is a personal local build, not a Developer ID, notarized, App Store, or public distribution artifact. Inspect the built bundle's metadata, signature, and entitlements before a release claim. For login-item checks, use a stable installed copy and enable launch at login only when that change is intended. Approval status and registration are distinct from observing launch after a real login.

Keep source, build/test result, app identity, and hands-on UI observations together when making an acceptance claim. A rebuild after source changes makes earlier artifact and UI evidence stale.

Record automated results in [Desktop regression](DESKTOP_TASK_REGRESSION.md) and actual-interface results in [Desktop acceptance](DESKTOP_TASK_ACCEPTANCE.md), or in the Later records for Today/Later work. Identify the source revision and dirty inputs, configuration, toolchain, version/build, app path, executable/bundle hashes, timestamp, and running path/PID as applicable. Distinguish an installed production-identity app from fixtures using another bundle ID, database, defaults suite, or sandbox arrangement. Keep screenshots/observations tied to the artifact; a process snapshot alone does not identify which UI action succeeded.

Use Pass, Fail, Not tested, or Blocked for checks with recorded outcomes. A dependency completion assumption is not an observed result. A genuine login, day transition, display configuration, or VoiceOver check needs its own evidence; injected contexts and registration status remain supporting automated facts. Retain the essential identity and results in tracked documents even when raw logs, app bundles, or screenshots remain under ignored `build/`.

## Documentation changes

Update [Requirements](REQUIREMENTS.md) when product behavior or scope changes, [Architecture](ARCHITECTURE.md) when component or data boundaries change, and this workflow when verification or release steps change. Keep [README](../README.md) concise and update [AGENTS.md](../AGENTS.md) only when its project-wide rules or document map changes.

For documentation-only changes, review links, commands, behavior descriptions, and evidence provenance, and run `git diff --check`. Do not turn copied historical results into new test or acceptance claims. Preserve the dated Notes MVP records as history. Maintain local plan status separately from tracked requirements/evidence, without changing the ignored-plan policy.
