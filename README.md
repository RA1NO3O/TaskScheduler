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
- **Custom label domains**: per-task reverse-DNS identity (default `dev.ra1no3o.taskscheduler`)
- **Finder menus**: reveal LaunchAgents / task plist / Application Support

Tasks are identified as `<label-domain>.<task-uuid>`. The app only creates/updates/deletes labels it manages for those tasks; unrelated LaunchAgents are left alone.

## Build & run

```bash
open TaskScheduler.xcodeproj
# or
xcodebuild -scheme TaskScheduler -configuration Debug build
xcodebuild test -scheme TaskScheduler -destination 'platform=macOS'
```

App Sandbox is **off** so the app can write `~/Library/LaunchAgents` and call `launchctl`.

## Data locations

| Data | Path |
|------|------|
| Task index | `~/Library/Application Support/TaskScheduler/tasks.json` |
| LaunchAgent | `~/Library/LaunchAgents/<label-domain>.<uuid>.plist` |
| Runner / logs / history | `~/Library/Application Support/TaskScheduler/` |

## Documentation

- [User Guide](docs/USER_GUIDE.md)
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
- Once triggers use calendar month/day/time plus an on-disk “already ran” marker (launchd has no Year key)
- Failure retries use launchd `KeepAlive`; the runner stops after the configured max restart count
