# Security Policy

## Scope

Task Scheduler intentionally runs **outside App Sandbox** so it can:

- write LaunchAgent plists under `~/Library/LaunchAgents`
- invoke `launchctl`
- execute user-specified programs via a generated runner script

That power means a malicious or mistaken task definition can run arbitrary code **as the current user**.

## Recommendations

- Only create tasks for programs and scripts you trust.
- Review `ProgramArguments` / runner scripts under `~/Library/Application Support/TaskScheduler/runners/` if something unexpected runs.
- Prefer absolute paths for executables.
- Do not grant the app extra privileges beyond what you need; v1 does not manage system LaunchDaemons.

## Reporting issues

If you find a security-sensitive bug (for example path traversal when writing agents, unexpected privilege escalation, or unsafe shell interpolation), please open a private advisory or contact the maintainer before filing a public issue when practical.

Please include:

- macOS version
- app version / commit
- reproduction steps
- impact assessment
