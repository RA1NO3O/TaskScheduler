import Foundation

enum RunnerGenerator {
    /// Writes an executable shell runner that enforces conditions/timeout and appends history JSON.
    static func writeRunner(for task: ScheduledTask) throws -> URL {
        let url = AppPaths.runnerURL(for: task.id)
        let historyURL = AppPaths.historyURL(for: task.id)
        let logsDir = AppPaths.logsDirectory.path
        let taskID = task.id.uuidString.lowercased()

        let executable = shellEscape(task.action.executablePath)
        let args = task.action.argumentList.map(shellEscape).joined(separator: " ")
        let workdir = task.action.workingDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
        let timeout = max(0, task.settings.timeoutSeconds)
        let requireAC = task.conditions.requireACPower
        let requireNet = task.conditions.requireNetwork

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

        let runBlock: String
        if timeout > 0 {
            runBlock = """
            /usr/bin/perl -e 'alarm shift; exec @ARGV' \(timeout) \(executable) \(args) >"$STDOUT_FILE" 2>"$STDERR_FILE"
            EXIT_CODE=$?
            if [[ $EXIT_CODE -eq 142 || $EXIT_CODE -eq 14 ]]; then
              TS_SKIPPED='timeout:\(timeout)' TS_EXIT="$EXIT_CODE" append_history
              exit $EXIT_CODE
            fi
            """
        } else {
            runBlock = """
            \(executable) \(args) >"$STDOUT_FILE" 2>"$STDERR_FILE"
            EXIT_CODE=$?
            """
        }

        let script = """
        #!/bin/zsh
        set -u
        TASK_ID=\(shellEscape(taskID))
        HISTORY_FILE=\(shellEscape(historyURL.path))
        LOGS_DIR=\(shellEscape(logsDir))
        RUN_ID="$(uuidgen | tr '[:upper:]' '[:lower:]')"
        STARTED_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
        STDOUT_FILE="$LOGS_DIR/${TASK_ID}_${RUN_ID}.out"
        STDERR_FILE="$LOGS_DIR/${TASK_ID}_${RUN_ID}.err"
        EXIT_CODE=0

        append_history() {
          export TS_HISTORY_FILE="$HISTORY_FILE"
          export TS_TASK_ID="$TASK_ID"
          export TS_RUN_ID="$RUN_ID"
          export TS_STARTED_AT="$STARTED_AT"
          export TS_ENDED_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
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
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            json.dump(records, f, indent=2, ensure_ascii=False)
        PY
        }

        if [[ "\(requireAC ? "1" : "0")" == "1" ]]; then
          if pmset -g batt 2>/dev/null | grep -qi "Battery"; then
            if ! pmset -g batt 2>/dev/null | grep -qi "AC Power"; then
              TS_SKIPPED='ac_power_required' TS_EXIT='' append_history
              exit 0
            fi
          fi
        fi

        if [[ "\(requireNet ? "1" : "0")" == "1" ]]; then
          if ! /sbin/ping -c 1 -W 1000 1.1.1.1 >/dev/null 2>&1; then
            TS_SKIPPED='network_required' TS_EXIT='' append_history
            exit 0
          fi
        fi

        \(envExports)\(workdirBlock)\(runBlock)

        TS_SKIPPED='' TS_EXIT="$EXIT_CODE" append_history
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
