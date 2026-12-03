import Foundation
import Testing
@testable import TaskScheduler

struct TaskValidationTests {
    @Test func sanitizeNetworkProbeHost() {
        #expect(TaskValidation.sanitizeNetworkProbeHost("1.1.1.1") == "1.1.1.1")
        #expect(TaskValidation.sanitizeNetworkProbeHost(" dns.google ") == "dns.google")
        #expect(TaskValidation.sanitizeNetworkProbeHost("2001:db8::1") == "2001:db8::1")
        #expect(TaskValidation.sanitizeNetworkProbeHost("evil;rm -rf /") == nil)
        #expect(TaskValidation.sanitizeNetworkProbeHost("") == nil)
        #expect(TaskValidation.sanitizeNetworkProbeHost("host with spaces") == nil)
    }

    @Test func onceInPastDetected() throws {
        let trigger = TaskTrigger(kind: .once, startDate: Date().addingTimeInterval(-120))
        #expect(throws: TaskValidationError.self) {
            try TaskValidation.validateOnceSchedule(trigger, enabled: true)
        }
        try TaskValidation.validateOnceSchedule(trigger, enabled: false)
    }

    @Test func onceInFutureAllowed() throws {
        let trigger = TaskTrigger(kind: .once, startDate: Date().addingTimeInterval(3600))
        try TaskValidation.validateOnceSchedule(trigger, enabled: true)
    }

    @Test func executableMustExistAndBeExecutable() throws {
        #expect(throws: TaskValidationError.self) {
            try TaskValidation.validateExecutable("/nonexistent/task-scheduler-bin")
        }
        #expect(throws: TaskValidationError.self) {
            try TaskValidation.validateExecutable("/tmp")
        }
        try TaskValidation.validateExecutable("/bin/echo")
    }

    @Test func workingDirectoryOptionalButMustBeDirectory() throws {
        try TaskValidation.validateWorkingDirectory("")
        try TaskValidation.validateWorkingDirectory("/tmp")
        #expect(throws: TaskValidationError.self) {
            try TaskValidation.validateWorkingDirectory("/bin/echo")
        }
    }
}
