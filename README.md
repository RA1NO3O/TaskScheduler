# Task Scheduler

A macOS scheduled-task manager with a **SwiftUI** interface that follows Apple’s Human Interface Guidelines, backed by per-user **launchd LaunchAgents**.

It covers the everyday capabilities of Windows Task Scheduler (create / edit / enable / disable / run now / history) without copying the Windows look.

中文说明见 [README.zh-Hans.md](README.zh-Hans.md)。

## Requirements

- macOS 14+
- Xcode 16+ (or newer)

## Features

- **Triggers**: once, daily, weekly, monthly, interval, at login
- **Actions**: run a program/script (arguments, working directory, environment)
- **Conditions**: AC power, network available (enforced by a wrapper runner)
- **Settings**: on-demand start, retry on failure (`KeepAlive`), timeout
- **History**: exit code, skip reason, stdout/stderr paths
- **Localization**: English + Simplified Chinese (`Localizable.xcstrings`)

Only agents with the label prefix `dev.ra1no3o.taskscheduler.` are managed. System or third-party LaunchAgents are left alone.

## Build & run

```bash
open TaskScheduler.xcodeproj
# or
xcodebuild -scheme TaskScheduler -configuration Debug build
```

App Sandbox is **off** so the app can write `~/Library/LaunchAgents` and call `launchctl`.

## Data locations

| Data | Path |
|------|------|
| Task index | `~/Library/Application Support/TaskScheduler/tasks.json` |
| LaunchAgent | `~/Library/LaunchAgents/dev.ra1no3o.taskscheduler.<uuid>.plist` |
| Runner / logs / history | `~/Library/Application Support/TaskScheduler/` |

## Documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Contributing](CONTRIBUTING.md)
- [Security](SECURITY.md)
- [License](LICENSE) (MIT)

## Publish to GitHub

```bash
gh repo create TaskScheduler --public --source=. --remote=origin --push
```

## Limitations (v1)

- User LaunchAgents only (no system daemons)
- No Windows-style event-subscription triggers
- Failure retries rely on launchd `KeepAlive`; the “max retries” setting is stored for a stronger future policy
