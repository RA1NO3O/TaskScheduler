# Task Scheduler User Guide

Task Scheduler manages **user LaunchAgents** on macOS. Each task becomes a plist in `~/Library/LaunchAgents` plus a wrapper runner script under Application Support.

## Concepts

| UI term | Meaning |
|---------|---------|
| Label Domain | Reverse-DNS prefix, e.g. `com.example.jobs` |
| Label | Full launchd job name: `<domain>.<task-uuid>` |
| Trigger | When launchd should start the job (once uses a completion marker so it does not repeat yearly) |
| Action | Program/script the runner executes |
| Conditions | Extra checks (AC power / network) before running |
| Restart limit | After KeepAlive retries, the runner stops when consecutive failures reach the configured max |
| History | Exit codes and log paths recorded by the runner |

## Create a task

1. Click **New** (⌘N) or use **File → New Task**.
2. Set a name, optional notes, and a **Label Domain**.
3. Choose a trigger and an absolute executable path.
4. Save. The app writes the plist and calls `launchctl bootstrap`.

Double-click a row in the task list to edit it.

## Finder shortcuts

| Menu | Shortcut | Action |
|------|----------|--------|
| Reveal LaunchAgents in Finder | ⌘⇧L | Open `~/Library/LaunchAgents` |
| Reveal Task Plist in Finder | ⌘⇧P | Select the selected task’s plist |
| Reveal Application Support | — | Open app data (runners, logs, history) |

## Destructive actions

- **Delete** and **Disable** ask for confirmation.
- Purging expired history from Settings also asks for confirmation.
- Changing a task’s label domain uninstalls the previous LaunchAgent label before installing the new one.

## Technical references

From the app **Help** menu (or Terminal):

```bash
man 5 launchd.plist
man 1 launchctl
```

On macOS these also open via the `x-man-page://` URL scheme (Terminal).

- [Creating Launch Daemons and Agents (Apple archive)](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html)
- Project architecture: [ARCHITECTURE.md](ARCHITECTURE.md)

## Safety notes

The app is not sandboxed. Tasks run as your user account. Only schedule programs you trust, and prefer absolute paths.
