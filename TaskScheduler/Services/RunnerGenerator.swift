import Foundation

enum RunnerGenerator {
    /// Writes an executable shell runner that enforces conditions/timeout and appends history JSON via companion tool logic in-shell.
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

        let script = """
        #!/bin/zsh
        set -u
        TASK_ID="\(taskID)"
        HISTORY_FILE="\(historyURL.path)"
        LOGS_DIR="\(logsDir)"
        RUN_ID="$(uuidgen | tr '[:upper:]' '[:lower:]')"
        STARTED_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
        STDOUT_FILE="$LOGS_DIR/${TASK_ID}_${RUN_ID}.out"
        STDERR_FILE="$LOGS_DIR/${TASK_ID}_${RUN_ID}.err"
        SKIPPED=""
        EXIT_CODE=0

        append_history() {
          local ended_at skipped exit_code
          ended_at="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
          skipped="${1:-}"
          exit_code="${2:-}"
          /usr/bin/python3 - <<'PY' "$HISTORY_FILE" "$TASK_ID" "$RUN_ID" "$STARTED_AT" "$ended_at" "$skipped" "$exit_code" "$STDOUT_FILE" "$STDERR_FILE"
        import json, sys, os
        path, task_id, run_id, started, ended, skipped, exit_code, stdout_p, stderr_p = sys.argv[1:]
        records = []
        if os.path.exists(path):
            try:
                with open(path, "r", encoding="utf-8") as f:
                    records = json.load(f)
            except Exception:
                records = []
        record = {
            "id": run_id,
            "taskID": task_id,
            "startedAt": started,
            "endedAt": ended,
            "exitCode": None if exit_code == "" else int(exit_code),
            "skippedReason": skipped or None,
            "stdoutPath": stdout_p,
            "stderrPath": stderr_p,
        }
        records.insert(0, record)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            json.dump(records, f, indent=2, ensure_ascii=False)
        PY
        }

        # Conditions
        if [[ "\(requireAC ? "1" : "0")" == "1" ]]; then
          if ! pmset -g batt 2>/dev/null | grep -qi "AC Power"; then
            # Desktop Macs without battery still report AC via ps.
            if pmset -g batt 2>/dev/null | grep -qi "Battery"; then
              append_history "需要接通电源" ""
              exit 0
            fi
          fi
        fi

        if [[ "\(requireNet ? "1" : "0")" == "1" ]]; then
          if ! /sbin/ping -c 1 -W 1000 1.1.1.1 >/dev/null 2>&1; then
            append_history "需要网络连接" ""
            exit 0
          fi
        fi

        \(envExports)
        \(workdir.isEmpty ? "" : "cd \(shellEscape(workdir)) || { append_history \"工作目录无效\" \"1\"; exit 1; }")

        if [[ \(timeout) -gt 0 ]]; then
          /usr/bin/perl -e 'alarm shift; exec @ARGV' \(timeout) \(executable) \(args) >"$STDOUT_FILE" 2>"$STDERR_FILE"
          EXIT_CODE=$?
          if [[ $EXIT_CODE -eq 142 || $EXIT_CODE -eq 14 ]]; then
            append_history "超时 (\(timeout)s)" "$EXIT_CODE"
            exit $EXIT_CODE
          fi
        else
          \(executable) \(args) >"$STDOUT_FILE" 2>"$STDERR_FILE"
          EXIT_CODE=$?
        fi

        append_history "" "$EXIT_CODE"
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
