# MenuPocket

Native macOS (SwiftUI + AppKit) task app: one task window (Today, Later, History, Calendar) plus a menu bar count, backed by local SQLite. The repository directory is `MenuPeek`.

## Where to look

- [`docs/REQUIREMENTS.md`](docs/REQUIREMENTS.md): behavior, scope, acceptance criteria.
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md): state, storage, system boundaries.
- [`docs/WORKFLOW.md`](docs/WORKFLOW.md): build, test, verification, release, cleanup.
- [`docs/index.md`](docs/index.md): handoffs and dated evidence records. Preserve their original results. `plan/` is Git-ignored and may be absent.

## Rules checks cannot catch

- Preserve saved notes, preferences, and launch-at-login state when changing persistence. New migrations are one-way and must not rewrite existing rows.
- Keep the app local and sandboxed. Add services, permissions, or dependencies only when a selected feature requires them.
- English implementation plans are the sole source of truth for execution and handoff; ignore initial-reading copies.
- After every build/test/UI session, including failed runs, stop and remove the temporary app bundles you created (Debug test hosts, renamed fixtures). Never touch the user's main app or saved data. See [test artifact cleanup](docs/WORKFLOW.md#test-artifact-cleanup).

## Verification

- Build and test with the shared `MenuPocket` scheme. `python3 scripts/check-repo-rules.py` must pass (CI runs it).
- A build or unit test does not prove interface behavior. After any change a user can observe (task window, Settings, Quick Add, menu bar count or glance, or what is saved to SQLite/preferences), follow [`.agents/skills/verify-menupocket/SKILL.md`](.agents/skills/verify-menupocket/SKILL.md) and include its evidence. If it cannot run, report the change as unverified and why.
- When you add or change a feature, update `.agents/skills/verify-menupocket/features/` in the same change.
