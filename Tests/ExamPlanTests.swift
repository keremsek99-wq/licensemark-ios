import XCTest
@testable import LicenseMark

final class ExamPlanTests: XCTestCase {
    private let noon = Date(timeIntervalSince1970: 1_798_200_000)
    private var day: Int { RevisionPlan.day(noon) }

    func testDailyPaceUsesCalendarDaysAndCapsEachSet() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        for (gap, expected) in [(0, 150), (1, 150), (3, 50), (14, 11), (180, 10)] {
            let p = ExamPlan(bank: bank, history: StudyHistory(), revision: RevisionPlan(),
                             today: day, until: day + gap)
            XCTAssertEqual(p.daysLeft, gap)
            XCTAssertEqual(p.target, expected)
            XCTAssertEqual(p.newItems, 10)
            XCTAssertEqual(Set(p.queue).count, 10)
            XCTAssertTrue(Round(mode: .practice, queue: p.queue).valid(in: bank))
            XCTAssertEqual(p.topics.first?.id, "Contracts")
            XCTAssertTrue(p.topics.allSatisfy { !$0.spanish.isEmpty })
        }
    }

    func testPastDateDoesNotQueueQuestions() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        let p = ExamPlan(bank: bank, history: StudyHistory(), revision: RevisionPlan(),
                         today: day, until: day - 1)
        XCTAssertEqual(p.daysLeft, -1)
        XCTAssertTrue(p.queue.isEmpty)
        XCTAssertEqual(p.target, 0)
    }

    func testMissedFinancesBeatsUntestedHigherWeightContracts() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        let ids = bank.questions.filter { $0.topic == "Finances" }.map(\.id)
        var history = StudyHistory()
        for id in ids { history.latest[id] = false }
        let p = ExamPlan(bank: bank, history: history, revision: RevisionPlan(),
                         today: day, until: day + 20)
        XCTAssertEqual(p.topics.first?.id, "Finances")
        XCTAssertEqual(p.queue.first, ids.first)
        XCTAssertGreaterThan(p.errors, 0)
        XCTAssertEqual(p.newItems + p.errors, p.queue.count)
        XCTAssertGreaterThan(p.newItems, 0)
    }

    func testPaceDoesNotShrinkMiddayOrCountSecondAttempt() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var history = StudyHistory()
        var revision = RevisionPlan()
        let ids = Array(bank.questions.prefix(8).map(\.id))
        for _ in 0..<2 {
            var r = Round(mode: .practice, queue: ids)
            for id in ids {
                history.latest[id] = true
                r.answers[id] = bank.byID[id]?.answer
            }
            r.complete = true
            revision.record(r, in: bank, at: noon)
        }
        let p = ExamPlan(bank: bank, history: history, revision: revision,
                         today: day, until: day + 14)
        XCTAssertEqual(p.todayCount, 8)
        XCTAssertEqual(p.target, 11)
        XCTAssertEqual(p.queue.count, 3)
        XCTAssertTrue(Set(p.queue).isDisjoint(with: ids))
        let urgent = ExamPlan(bank: bank, history: history, revision: revision,
                              today: day, until: day + 2)
        XCTAssertEqual(urgent.target, 75)
    }

    func testDueItemsReappearAfterMidnightAndExcludeFutureOnes() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var history = StudyHistory()
        history.latest = bank.byID.mapValues { _ in true }
        let q = try XCTUnwrap(bank.questions.first)
        var revision = RevisionPlan()
        var r = Round(mode: .practice, queue: [q.id])
        r.answers[q.id] = q.answer
        r.complete = true
        revision.record(r, in: bank, at: noon)
        let p = ExamPlan(bank: bank, history: history, revision: revision,
                         today: day, until: day + 10)
        XCTAssertTrue(p.queue.isEmpty)
        XCTAssertTrue(p.met)
        let tomorrow = ExamPlan(bank: bank, history: history, revision: revision,
                                today: day + 1, until: day + 10)
        XCTAssertEqual(tomorrow.todayCount, 0)
        XCTAssertEqual(tomorrow.queue, [q.id])
        XCTAssertEqual(tomorrow.reviews, 1)
        XCTAssertEqual(tomorrow.target, 1)
    }

    func testOmissionNeedsWorkButDoesNotEarnProgress() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        let q = try XCTUnwrap(bank.questions.first)
        var history = StudyHistory()
        history.latest = bank.byID.mapValues { _ in true }
        history.current = Round(mode: .mock, queue: [q.id], start: noon)
        history.submit(in: bank, now: noon)
        var revision = RevisionPlan()
        revision.record(try XCTUnwrap(history.current), in: bank, at: noon)
        let p = ExamPlan(bank: bank, history: history, revision: revision,
                         today: day, until: day + 7)
        XCTAssertEqual(p.todayCount, 0)
        XCTAssertEqual(p.errors, 1)
        XCTAssertEqual(p.queue, [q.id])
        XCTAssertFalse(p.met)
    }

    func testFreshQuestionsBeforeSameDayRetriesAndNoDuplicates() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        let q = try XCTUnwrap(bank.questions.first)
        let fresh = try XCTUnwrap(bank.questions.last)
        var history = StudyHistory()
        history.latest = bank.byID.mapValues { _ in true }
        history.latest[fresh.id] = nil
        history.latest[q.id] = false
        var revision = RevisionPlan()
        var r = Round(mode: .practice, queue: [q.id])
        r.answers[q.id] = (q.answer + 1) % 4
        r.complete = true
        revision.record(r, in: bank, at: noon)
        let p = ExamPlan(bank: bank, history: history, revision: revision,
                         today: day, until: day + 2)
        XCTAssertEqual(p.target, 2)
        XCTAssertEqual(p.queue, [fresh.id])
        history.latest[fresh.id] = true
        let extra = ExamPlan(bank: bank, history: history, revision: revision,
                             today: day, until: day + 2)
        XCTAssertTrue(extra.met)
        XCTAssertEqual(extra.queue, [q.id])
    }
}

final class ExamPaceTests: XCTestCase {
    func testPaceRoundsUpAndHandlesTheLastDay() {
        XCTAssertEqual(ExamPace.perDay(unseen: 110, days: 14), 8)
        XCTAssertEqual(ExamPace.perDay(unseen: 110, days: 0), 110)
        XCTAssertEqual(ExamPace.perDay(unseen: 0, days: 14), 0)
    }
}
