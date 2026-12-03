# Architecture

```text
SwiftUI Views  →  TaskStore  →  LaunchdService (LaunchdClient)
                     │                │
                     │                ├─ LaunchdPlistBuilder → ~/Library/LaunchAgents/*.plist
                     │                ├─ RunnerGenerator     → runners/<uuid>.sh
                     │                └─ launchctl bootstrap / bootout / kickstart / enable / disable
                     ↓
               HistoryStore  ←  runner.sh (conditions, timeout, once-done, max-restarts, logging)
```

## Components

| Piece | Role |
|-------|------|
| `TaskStore` | In-memory task list + JSON index at Application Support |
| `LaunchdClient` / `LaunchdService` | Install/uninstall, enable/disable via one install path, run now |
| `LaunchdPlistBuilder` | Map app triggers/settings to launchd plist keys |
| `RunnerGenerator` | Write `runners/<uuid>.sh` that enforces conditions/timeout/history |
| `HistoryStore` | Per-task JSON run records + log path references |
| `LabelDomain` | Normalize/validate reverse-DNS label prefixes |
| `AppPaths` / `AppPreferences` | On-disk layout and user defaults |
| `L10n` + `Localizable.xcstrings` | English source strings with zh-Hans translations |

## Launchd mapping

| App concept | launchd key / behavior |
|-------------|------------------------|
| Interval | `StartInterval` |
| Calendar schedules | `StartCalendarInterval` |
| Weekly weekdays | Calendar Sunday=1…Saturday=7 → launchd Sunday=0…Saturday=6 |
| Once | `Month`/`Day`/`Hour`/`Minute` + runner once-done marker (no `Year` key) |
| At login | `RunAtLoad` (suppressed during Run Now to avoid double start) |
| Retry on failure | `KeepAlive.SuccessfulExit = false` + runner max-restarts cap |
| Actual command | Always via wrapper runner (so history/conditions stay consistent) |

## Label domain

Each task stores a reverse-DNS `labelDomain` (default `dev.ra1no3o.taskscheduler`). The LaunchAgent label is:

`<labelDomain>.<task-uuid>`

Changing the domain uninstalls the previous label before installing the new plist. Uninstall removes that plist and boots the job out of `gui/<uid>`.

## Launchd reconciliation

On launch and when the window becomes active, `TaskStore.reconcileLaunchdState` compares each task’s `enabled` flag with `launchctl print`. Mismatches are repaired via the same `install` path; any that remain are listed in `launchdMismatches` (warning icon in the task list).

`launchctl` and plist/runner writes run off the main actor (`Task.detached`); the UI shows a busy overlay via `TaskStore.isBusy`.

## Validation

`TaskValidation` enforces executable (+x, not a directory), optional working directory, valid label domain, future once-schedules (minute precision), and a sanitized network probe host from Settings.

## Runner behavior

- Conditions: with restart-on-failure, unmet conditions exit `75` so KeepAlive can retry; otherwise exit `0` (skip) and wait for the next trigger.
- Timeout: command runs in its own process group; SIGTERM then SIGKILL the group.
- History: atomic `os.replace` write; stdin is `/dev/null`.

## Localization notes

Skip reasons persisted by the runner are English tokens (`network_required`, `timeout:30`, `once_already_ran`, `max_restarts`, …). `RunRecord.statusText` maps them through `L10n.localizeSkipReason` for display.
