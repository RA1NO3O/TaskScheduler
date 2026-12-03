import Foundation
import Testing
@testable import TaskScheduler

struct LabelDomainTests {
    @Test func normalizeTrimsAndLowercases() {
        #expect(LabelDomain.normalize("  Com.Example.Jobs. ") == "com.example.jobs")
    }

    @Test func normalizeStripsIllegalCharactersAndSpaces() {
        #expect(LabelDomain.normalize("Com Example!Jobs") == "comexample-jobs")
    }

    @Test func emptyFallsBack() {
        #expect(LabelDomain.normalize("   ") == LabelDomain.fallback)
        #expect(LabelDomain.normalize("@@@") == LabelDomain.fallback)
    }

    @Test func validityRequiresTwoSegmentsStartingWithLetter() {
        #expect(LabelDomain.isValid("com.example"))
        #expect(LabelDomain.isValid("dev.ra1no3o.taskscheduler"))
        #expect(!LabelDomain.isValid("example"))
        #expect(!LabelDomain.isValid("1com.example"))
    }

    @Test func makeLabelAppendsLowercasedUUID() {
        let id = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let label = LabelDomain.makeLabel(domain: "Com.Example", taskID: id)
        #expect(label == "com.example.aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")
    }
}
