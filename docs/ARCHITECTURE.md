# Architecture

```text
SwiftUI Views  →  TaskStore  →  LaunchdService  →  ~/Library/LaunchAgents/*.plist
                     │                                  ↓
                     │                            launchctl bootstrap / bootout /
                     │                            kickstart / enable / disable
                     ↓
               HistoryStore  ←  runner.sh (conditions, timeout, logging)
```

## Components

| Piece | Role |
|-------|------|
| `TaskStore` | In-memory task list + JSON index at Application Support |
| `LaunchdService` | Build plist, install/uninstall, enable/disable, run now |
| `RunnerGenerator` | Write `runners/<uuid>.sh` that enforces conditions/timeout and appends history |
| `HistoryStore` | Per-task JSON run records + log path references |
| `L10n` + `Localizable.xcstrings` | English source strings with zh-Hans translations |

## Launchd mapping

| App concept | launchd key / behavior |
|-------------|-------------------------|
| Interval | `StartInterval` |
| Calendar schedules | `StartCalendarInterval` |
| At login | `RunAtLoad` |
| Retry on failure | `KeepAlive.SuccessfulExit = false` |
| Actual command | Always via wrapper runner (so history/conditions stay consistent) |

## Label prefix

All managed jobs use:

`dev.ra1no3o.taskscheduler.<task-uuid>`

Uninstall removes that plist and boots the job out of `gui/<uid>`.

## Localization notes

Skip reasons persisted by the runner are English tokens (`network_required`, `timeout:30`, …). `RunRecord.statusText` maps them through `L10n.localizeSkipReason` for display.
