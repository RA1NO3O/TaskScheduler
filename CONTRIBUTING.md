# Contributing

Thanks for helping improve Task Scheduler.

## Development setup

1. Install Xcode 16+ on macOS 14+.
2. Open `TaskScheduler.xcodeproj` and run the **TaskScheduler** scheme.
3. Prefer editing strings in `TaskScheduler/Localizable.xcstrings` (and `InfoPlist.xcstrings`) instead of hard-coding UI copy.

## Localization

- Source language: **English (`en`)**
- Currently shipped: **Simplified Chinese (`zh-Hans`)**
- UI / model / error copy goes through `L10n` + String Catalog keys
- Runner skip reasons are **stable English tokens** (for example `ac_power_required`); the UI localizes them when displaying history

When you add a visible string:

1. Add a key to `Localizable.xcstrings` with `en` and `zh-Hans` values.
2. Call `L10n.string("your.key")` (or the format overload) from Swift.
3. Do not embed Chinese or English literals in views except for technical identifiers (paths, labels, log field names).

## Code style

- Keep macOS HIG patterns (`NavigationSplitView`, standard toolbars, `Form` sheets).
- Only manage LaunchAgents whose label starts with `dev.ra1no3o.taskscheduler.`.
- Avoid touching system LaunchDaemons in v1.

## Tests

```bash
xcodebuild test -scheme TaskScheduler -destination 'platform=macOS'
```

`TaskSchedulerTests` covers label domains, plist mapping, and TaskStore enable/disable behavior with a mock `LaunchdClient`. When changing install/disable ordering, extend `TaskStoreDisableTests`.

## Pull requests

- Describe the user-facing change and how you tested it (`xcodebuild test` + at least one create/run/delete cycle with `launchctl`).
- Keep commits focused; do not commit `DerivedData/`, `xcuserdata/`, or personal signing secrets beyond the shared project settings already in the repo.

## License

By contributing, you agree that your contributions are licensed under the MIT License.
