import XCTest
@testable import LicenseMark

final class RevisionPlanTests: XCTestCase {
    private let noon = Date(timeIntervalSince1970: 1_798_200_000)

    private func result(_ bank: StudyBank, correct: Bool = true, id: Int = 1) throws -> Round {
        var r = Round(mode: .practice, queue: [id])
        let answer = try XCTUnwrap(bank.byID[id]).answer
        r.answers[id] = correct ? answer : (answer + 1) % 4
        r.complete = true
        return r
    }

    func testSchedulesAndCapsDailyGoalAtUniqueAnswers() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var plan = RevisionPlan()
        let r = try result(bank)
        let today = RevisionPlan.day(noon)
        plan.record(r, in: bank, at: noon)
        plan.record(r, in: bank, at: noon)
        XCTAssertEqual(plan.attempts.count, 1)
        XCTAssertEqual(plan.due(today, in: bank), [])
        XCTAssertEqual(plan.due(today + 1, in: bank), [1])
        plan.record(try result(bank), in: bank, at: noon)
        XCTAssertEqual(plan.today(today), 1)
        XCTAssertEqual(plan.today(today + 1), 0)
        XCTAssertEqual(plan.scheduled[1]?.level, 0)
    }

    func testSpacingAndFailedRecall() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var plan = RevisionPlan()
        var date = noon
        for gap in [1, 3, 7, 14, 30, 30] {
            plan.record(try result(bank), in: bank, at: date)
            XCTAssertEqual(plan.scheduled[1]?.due, RevisionPlan.day(date) + gap)
            date = try XCTUnwrap(Calendar(identifier: .gregorian).date(byAdding: .day, value: gap, to: date))
        }
        plan.record(try result(bank, correct: false), in: bank, at: date)
        XCTAssertNil(plan.scheduled[1])
        XCTAssertEqual(try JSONDecoder().decode(RevisionPlan.self, from: JSONEncoder().encode(plan)), plan)
    }

    func testOmissionsDoNotMeetGoalAndDiscardDoesNotCount() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var plan = RevisionPlan()
        var r = Round(mode: .mock, queue: [1, 2])
        r.answers[1] = 2
        plan.record(r, in: bank, at: noon)
        XCTAssertEqual(plan.attempts.count, 0)
        r.complete = true
        plan.record(r, in: bank, at: noon)
        XCTAssertEqual(plan.today(RevisionPlan.day(noon)), 1)
        XCTAssertNil(plan.scheduled[2])
    }

    func testPocketMath() {
        var c = PocketMath()
        ["1","2","0","0","0","×","2","5","%","="].forEach { c.press($0) }
        XCTAssertEqual(c.display, "3000")
        ["AC","5","÷","0","="].forEach { c.press($0) }
        XCTAssertEqual(c.display, "—")
        ["9","−","3","="].forEach { c.press($0) }
        XCTAssertEqual(c.display, "6")
    }
}
