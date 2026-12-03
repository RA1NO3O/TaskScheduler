import Foundation

enum RunnerGenerator {
    /// Writes an executable shell runner that enforces conditions/timeout and appends history JSON.
    static func writeRunner(
        for task: ScheduledTask,
        networkProbeHost: String = "1.1.1.1"
    ) throws -> URL {
        let url = AppPaths.runnerURL(for: task.id)
        let historyURL = AppPaths.historyURL(for: task.id)
        let onceDoneURL = AppPaths.onceDoneURL(for: task.id)
        let logsDir = AppPaths.logsDirectory.path
        let taskID = task.id.uuidString.lowercased()
        let probeHost = TaskValidation.sanitizeNetworkProbeHost(networkProbeHost) ?? "1.1.1.1"

        let executable = shellEscape(task.action.executablePath)
        let args = task.action.argumentList.map(shellEscape).joined(separator: " ")
        let workdir = task.action.workingDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
        let timeout = max(0, task.settings.timeoutSeconds)
        let requireAC = task.conditions.requireACPower
        let requireNet = task.conditions.requireNetwork
        let isOnce = task.trigger.kind == .once
        let restartOnFailure = task.settings.restartOnFailure
        let maxRestarts = max(1, task.settings.maxRestarts)
        // When KeepAlive retries are enabled, condition misses exit non-zero so launchd retries.
        // Otherwise exit 0 (skip) and wait for the next natural trigger / Run Now.
        let conditionExit = restartOnFailure ? "75" : "0"
        let conditionExitValue = restartOnFailure ? "75" : ""
        let pingHost = shellEscape(probeHost)

        var envExports = ""
        for (key, value) in task.action.environment.sorted(by: { $0.key < $1.key }) {
            envExports += "export \(shellEscape(key))=\(shellEscape(value))\n"
        }

        let workdirBlock: String
        if workdir.isEmpty {
            workdirBlock = ""
        } else {
            workdirBlock = """
            cd \(shellEscape(workdir)) || {
              TS_SKIPPED='invalid_working_directory' TS_EXIT='1' append_history
              exit 1
            }

            """
        }

        // Timeout runs the command in its own process group and SIGTERM/SIGKILL the whole group.
        let runBlock: String
        if timeout > 0 {
            runBlock = """
            /usr/bin/perl -e 'my $t=shift; my $pid=fork(); die "fork: $!\\n" unless defined $pid; if (!$pid) { setpgrp(0, 0); exec @ARGV; exit 127 } $SIG{ALRM}=sub { kill "TERM", -$pid; select(undef, undef, undef, 1); kill "KILL", -$pid; waitpid($pid, 0); exit 142 }; alarm $t; waitpid($pid, 0); exit($? == -1 ? 1 : (($? & 127) ? 128 + ($? & 127) : ($? >> 8)))' \(timeout) \(executable) \(args) </dev/null >"$STDOUT_FILE" 2>"$STDERR_FILE"
            EXIT_CODE=$?
            if [[ $EXIT_CODE -eq 142 || $EXIT_CODE -eq 14 ]]; then
              TS_SKIPPED='timeout:\(timeout)' TS_EXIT="$EXIT_CODE" append_history
              mark_once_done
              exit $EXIT_CODE
            fi
            """
        } else {
            runBlock = """
            \(executable) \(args) </dev/null >"$STDOUT_FILE" 2>"$STDERR_FILE"
            EXIT_CODE=$?
            """
        }

        let onceGuard: String
        if isOnce {
            onceGuard = """
            if [[ -f "$ONCE_DONE_FILE" ]]; then
              TS_SKIPPED='once_already_ran' TS_EXIT='' append_history
              exit 0
            fi

            """
        } else {
            onceGuard = ""
        }

        let maxRestartGuard: String
        if restartOnFailure {
            maxRestartGuard = """
            if /usr/bin/python3 - "$HISTORY_FILE" \(maxRestarts) <<'PY'
            import json, sys
            path, limit = sys.argv[1], int(sys.argv[2])
            try:
                with open(path, "r", encoding="utf-8") as f:
                    records = json.load(f)
            except Exception:
                sys.exit(1)
            if not isinstance(records, list):
                sys.exit(1)
            failures = 0
            for record in records:
                skipped = record.get("skippedReason") or ""
                if skipped in ("once_already_ran", "max_restarts"):
                    break
                code = record.get("exitCode")
                if skipped:
                    failures += 1
                elif code is None:
                    break
                elif int(code) == 0:
                    break
                else:
                    failures += 1
                if failures >= limit:
                    sys.exit(0)
            sys.exit(1)
            PY
            then
              TS_SKIPPED='max_restarts' TS_EXIT='' append_history
              exit 0
            fi

            """
        } else {
            maxRestartGuard = ""
        }

        let script = """
        #!/bin/zsh
        set -u
        TASK_ID=\(shellEscape(taskID))
        HISTORY_FILE=\(shellEscape(historyURL.path))
        ONCE_DONE_FILE=\(shellEscape(onceDoneURL.path))
        LOGS_DIR=\(shellEscape(logsDir))
        RUN_ID="$(/usr/bin/uuidgen | /usr/bin/tr '[:upper:]' '[:lower:]')"
        STARTED_AT="$(/bin/date -u +"%Y-%m-%dT%H:%M:%SZ")"
        STDOUT_FILE="$LOGS_DIR/${TASK_ID}_${RUN_ID}.out"
        STDERR_FILE="$LOGS_DIR/${TASK_ID}_${RUN_ID}.err"
        EXIT_CODE=0

        append_history() {
          export TS_HISTORY_FILE="$HISTORY_FILE"
          export TS_TASK_ID="$TASK_ID"
          export TS_RUN_ID="$RUN_ID"
          export TS_STARTED_AT="$STARTED_AT"
          export TS_ENDED_AT="$(/bin/date -u +"%Y-%m-%dT%H:%M:%SZ")"
          export TS_SKIPPED="${TS_SKIPPED:-}"
          export TS_EXIT="${TS_EXIT:-}"
          export TS_STDOUT="$STDOUT_FILE"
          export TS_STDERR="$STDERR_FILE"
          /usr/bin/python3 - <<'PY'
        import json, os
        path = os.environ["TS_HISTORY_FILE"]
        records = []
        if os.path.exists(path):
            try:
                with open(path, "r", encoding="utf-8") as f:
                    records = json.load(f)
                if not isinstance(records, list):
                    records = []
            except Exception:
                records = []
        exit_code = os.environ.get("TS_EXIT") or ""
        skipped = os.environ.get("TS_SKIPPED") or ""
        record = {
            "id": os.environ["TS_RUN_ID"],
            "taskID": os.environ["TS_TASK_ID"],
            "startedAt": os.environ["TS_STARTED_AT"],
            "endedAt": os.environ["TS_ENDED_AT"],
            "exitCode": None if exit_code == "" else int(exit_code),
            "skippedReason": skipped or None,
            "stdoutPath": os.environ.get("TS_STDOUT"),
            "stderrPath": os.environ.get("TS_STDERR"),
        }
        records.insert(0, record)
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(records, f, indent=2, ensure_ascii=False)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
        PY
        }

        mark_once_done() {
          if [[ "\(isOnce ? "1" : "0")" == "1" ]]; then
            /usr/bin/touch "$ONCE_DONE_FILE" 2>/dev/null || true
          fi
        }

        \(onceGuard)\(maxRestartGuard)if [[ "\(requireAC ? "1" : "0")" == "1" ]]; then
          if /usr/bin/pmset -g batt 2>/dev/null | /usr/bin/grep -qi "Battery"; then
            if ! /usr/bin/pmset -g batt 2>/dev/null | /usr/bin/grep -qi "AC Power"; then
              TS_SKIPPED='ac_power_required' TS_EXIT='\(conditionExitValue)' append_history
              exit \(conditionExit)
            fi
          fi
        fi

        if [[ "\(requireNet ? "1" : "0")" == "1" ]]; then
          if ! /sbin/ping -c 1 -W 1000 \(pingHost) >/dev/null 2>&1; then
            TS_SKIPPED='network_required' TS_EXIT='\(conditionExitValue)' append_history
            exit \(conditionExit)
          fi
        fi

        \(envExports)\(workdirBlock)\(runBlock)

        TS_SKIPPED='' TS_EXIT="$EXIT_CODE" append_history
        mark_once_done
        exit $EXIT_CODE
        """

        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    private static func shellEscape(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
