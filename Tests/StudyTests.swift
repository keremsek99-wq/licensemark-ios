import XCTest
@testable import LicenseMark

final class StudyTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1000)

    func testFilteredRetryUsesOnlyVisibleMissesAndNeverOverwritesAnActiveRound() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var h = StudyHistory()
        h.current = Round(mode: .mock, queue: [1, 2, 3, 5, 6], start: start)
        h.current?.flags = [1, 2, 5]
        for id in [1, 2, 5] {
            let correct = try XCTUnwrap(bank.byID[id]).answer
            h.current?.answers[id] = id == 2 ? correct : (correct + 1) % 4
        }
        h.submit(in: bank, now: start)
        let first = try XCTUnwrap(h.current)
        XCTAssertEqual(first.results(in: bank, matching: .flagged, topic: "Licensing"), [1, 2])
        XCTAssertEqual(first.retryIDs(in: bank, matching: .blank, topic: "Finances"), [6])
        XCTAssertEqual(first.retryIDs(in: bank, matching: .all, topic: "Licensing"), [1, 3])
        XCTAssertEqual(first.retryIDs(in: bank, matching: .missed, topic: nil), [1, 3, 5, 6])
        h.retry(from: first.id, in: bank, matching: .blank, topic: "Safety")
        XCTAssertEqual(h.current, first)
        h.retry(from: first.id, in: bank, matching: .flagged, topic: "Licensing")
        let retry = try XCTUnwrap(h.current)
        XCTAssertEqual(retry.mode, .review)
        XCTAssertEqual(retry.queue, [1])
        XCTAssertNil(retry.deadline)
        h.retry(from: first.id, in: bank, matching: .all, topic: nil)
        h.reopenLastResult()
        XCTAssertEqual(h.current, retry)
        h.choose(try XCTUnwrap(bank.byID[1]).answer, in: bank)
        h.advance(in: bank)
        XCTAssertEqual(h.lastMock, 1)
        XCTAssertEqual(h.missed, 3)
        XCTAssertEqual(h.lastResult?.corrected(in: bank), 1)
        XCTAssertEqual(h.lastResult?.previousMisses, Set([1]))
    }

    func testReopeningLastResultsKeepsCorrectionCountAndDoesNotRecordAnotherAttempt() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var h = StudyHistory()
        h.latest = [1: false, 2: false, 3: true]
        h.current = Round(mode: .practice, queue: [1, 2, 3, 5])
        for id in [1, 2, 3, 5] {
            let correct = try XCTUnwrap(bank.byID[id]).answer
            h.choose(id == 2 ? (correct + 1) % 4 : correct, in: bank)
            h.advance(in: bank)
        }
        let round = try XCTUnwrap(h.current)
        XCTAssertEqual(round.previousMisses, [1, 2])
        XCTAssertEqual(round.score(in: bank), 3)
        XCTAssertEqual(round.corrected(in: bank), 1)
        var plan = RevisionPlan()
        plan.record(round, in: bank, at: start)
        let before = plan
        h.current = nil
        var restored = StudyHistory.restored(try JSONEncoder().encode(h), in: bank)
        restored.reopenLastResult()
        let reopened = try XCTUnwrap(restored.current)
        XCTAssertEqual(round, reopened)
        XCTAssertFalse(reopened.justFinished(after: nil))
        plan.record(reopened, in: bank, at: start.addingTimeInterval(86_400))
        XCTAssertEqual(plan, before)
        XCTAssertEqual(restored.rounds, 1)
    }

    func testWarmupUsesRealQuestionsAndResumesWithoutChangingChoiceOrder() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        let warmup = Round(mode: .warmup, queue: bank.selection(.warmup, latest: [:]))
        XCTAssertEqual(warmup.queue, [1, 5, 17])
        XCTAssertTrue(warmup.mode.instant)
        XCTAssertNil(warmup.deadline)
        var history = StudyHistory()
        let first = try XCTUnwrap(bank.byID[1])
        history.answerWarmup(first.answer, round: warmup, in: bank)
        history.answerWarmup((first.answer + 1) % 4, round: warmup, in: bank)
        XCTAssertEqual(history.current?.answers[1], first.answer)
        XCTAssertTrue(history.latest.isEmpty)
        history.toggleBookmark(1)
        history.advance(in: bank)
        let restored = StudyHistory.restored(try JSONEncoder().encode(history), in: bank)
        XCTAssertEqual(restored, history)
        XCTAssertEqual(restored.current?.order(for: 5), warmup.order(for: 5))
        history.answerWarmup(1, round: warmup, in: bank)
        XCTAssertNil(history.current?.answers[5], "An old tap must not answer the next question.")
        for id in warmup.queue.dropFirst() {
            let round = try XCTUnwrap(history.current)
            let item = try XCTUnwrap(bank.byID[id])
            history.answerWarmup(item.answer, round: round, in: bank)
            history.advance(in: bank)
        }
        XCTAssertEqual(history.latest, [1: true, 5: true, 17: true])
        XCTAssertEqual(history.rounds, 1)
        XCTAssertNil(history.lastDiagnostic)
        XCTAssertEqual(history.bookmarks, [1])
        let next = NextStudySet(bank: bank, history: history, revision: RevisionPlan(), today: 200)
        XCTAssertEqual(next.reason, .discover)
        XCTAssertEqual(Set(next.queue.compactMap { bank.byID[$0]?.topic }),
                       ["Employment", "Insurance & liens", "Public works", "Safety"])
        XCTAssertEqual(next.queue.count, 4)
    }

    func testFocusPracticesNewExamplesInMissedTopicsBeforeRepeating() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var history = StudyHistory()
        history.latest = [1: false, 5: true, 17: false]
        let next = NextStudySet(bank: bank, history: history, revision: RevisionPlan(), today: 200)
        XCTAssertEqual(next.reason, .focus)
        XCTAssertEqual(next.queue.count, 4)
        XCTAssertEqual(Set(next.queue.suffix(2)), [1, 17])
        XCTAssertEqual(Set(next.queue.prefix(2).compactMap { bank.byID[$0]?.topic }), ["Licensing", "Contracts"])
        XCTAssertTrue(next.queue.prefix(2).allSatisfy { history.latest[$0] == nil })
        XCTAssertTrue(Round(mode: next.mode, queue: next.queue).valid(in: bank))
        history.latest = Dictionary(uniqueKeysWithValues: bank.questions.map { ($0.id, $0.id != 1) })
        let retry = NextStudySet(bank: bank, history: history, revision: RevisionPlan(), today: 200)
        XCTAssertEqual(retry.queue, [1])
        history.latest[1] = true
        let mixed = NextStudySet(bank: bank, history: history, revision: RevisionPlan(), today: 200)
        XCTAssertEqual(mixed.reason, .mixed)
        XCTAssertEqual(Set(mixed.queue).count, 10)
    }

    func testScheduledReviewAndAnActiveExamDateTakePriority() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var history = StudyHistory()
        history.latest = [1: true, 5: false]
        var previous = Round(mode: .practice, queue: [1])
        previous.answers[1] = try XCTUnwrap(bank.byID[1]).answer
        previous.complete = true
        var revision = RevisionPlan()
        revision.record(previous, in: bank, at: start)
        let today = RevisionPlan.day(start) + 1
        let review = NextStudySet(bank: bank, history: history, revision: revision, today: today)
        XCTAssertEqual(review.reason, .due)
        XCTAssertEqual(review.queue, [1])
        let planned = NextStudySet(bank: bank, history: history, revision: revision, today: today, examDay: today + 8)
        XCTAssertEqual(planned.reason, .calendar)
        XCTAssertEqual(planned.queue, ExamPlan(bank: bank, history: history, revision: revision,
                                               today: today, until: today + 8).queue)
        let expired = NextStudySet(bank: bank, history: history, revision: revision, today: today, examDay: today - 1)
        XCTAssertEqual(expired.reason, .due)
    }

    func testMilestoneOnlyOnANewMeaningfulCompletionRegardlessOfScore() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        for correct in [false, true] {
            var history = StudyHistory()
            history.start(.warmup, in: bank)
            var prior: Round?
            for id in try XCTUnwrap(history.current).queue {
                let answer = try XCTUnwrap(bank.byID[id]).answer
                history.choose(correct ? answer : (answer + 1) % 4, in: bank)
                prior = history.current
                history.advance(in: bank)
            }
            let done = try XCTUnwrap(history.current)
            XCTAssertTrue(done.justFinished(after: prior))
            XCTAssertFalse(done.justFinished(after: nil))
            XCTAssertFalse(done.justFinished(after: done))
            XCTAssertFalse(done.justFinished(after: Round(mode: .warmup, queue: done.queue)))
            var timeout = done
            timeout.timedOut = true
            XCTAssertFalse(timeout.justFinished(after: prior))
            XCTAssertFalse(try XCTUnwrap(prior).justFinished(after: prior))
        }
        var short = Round(mode: .review, queue: [1])
        let before = short
        short.answers[1] = 0
        short.complete = true
        XCTAssertFalse(short.justFinished(after: before))
        var partial = Round(mode: .mock, queue: bank.selection(.mock, latest: [:]))
        let active = partial
        for id in partial.queue.prefix(3) { partial.answers[id] = 1 }
        partial.complete = true
        XCTAssertFalse(partial.justFinished(after: active))
    }

    func testBilingualPack() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        XCTAssertEqual(bank.questions.count, 150)
        XCTAssertEqual(Set(bank.byID.keys), Set(1...150))
        let counts = bank.topics.map { name in bank.questions.filter { $0.topic == name }.count }
        XCTAssertEqual(counts, [21, 22, 28, 17, 35, 7, 20])
        for q in bank.questions {
            XCTAssertTrue(q.valid)
            XCTAssertNotEqual(q.prompt(true), q.prompt(false))
            XCTAssertEqual(q.choices(false)[q.answer], q.choices[q.answer])
            XCTAssertEqual(q.choices(true)[q.answer], q.choicesES[q.answer])
        }
    }

    func testFreeEditionCoversEveryTopicAndAFullMiniMock() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        let free = bank.sample()
        XCTAssertEqual(free.questions.count, 40)
        XCTAssertEqual(free.topics.map { name in free.questions.filter { $0.topic == name }.count }, StudyBank.sampleQuota)
        XCTAssertEqual(bank.sample().questions.map(\.id), free.questions.map(\.id))
        XCTAssertEqual(free.selection(.warmup, latest: [:]), [1, 5, 17])
        XCTAssertEqual(free.selection(.mock, latest: [:]).count, 14)
        XCTAssertEqual(free.selection(.diagnostic, latest: [:]).count, 10)
    }

    func testFreeSuggestionsStayInTheFreeSetAndPlayAgainstTheWholeBank() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        let free = bank.sample()
        var history = StudyHistory()
        history.latest = [1: false, 5: true]
        for _ in 0..<12 {
            let next = NextStudySet(bank: free, history: history, revision: RevisionPlan(), today: 200)
            XCTAssertFalse(next.queue.isEmpty)
            XCTAssertTrue(next.queue.allSatisfy { free.byID[$0] != nil })
            for id in next.queue { history.latest[id] = true }
        }
        XCTAssertTrue(history.latest.keys.allSatisfy { free.byID[$0] != nil })
        // Losing access keeps a paid round playable to the end.
        let paid = try XCTUnwrap(bank.questions.last)
        history.current = Round(mode: .practice, queue: [paid.id])
        history.choose(paid.answer, in: bank)
        history.advance(in: bank)
        XCTAssertEqual(history.current?.complete, true)
        XCTAssertEqual(history.latest[paid.id], true)
    }

    func testBalancedRounds() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        for mode in [StudyMode.mock, .diagnostic, .practice] {
            let ids = bank.selection(mode, latest: [:])
            let topics = ids.compactMap { bank.byID[$0]?.topic }
            XCTAssertEqual(Set(ids).count, mode == .mock ? 14 : 10)
            XCTAssertEqual(Set(topics).count, 7)
            if mode == .mock {
                XCTAssertTrue(bank.topics.allSatisfy { t in topics.filter { $0 == t }.count == 2 })
            }
        }
    }

    func testFullPracticeBlueprintAndTimer() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        for _ in 0..<10 {
            var h = StudyHistory()
            h.start(.full, in: bank, now: start)
            let r = try XCTUnwrap(h.current)
            XCTAssertTrue(r.valid(in: bank))
            XCTAssertEqual(r.remaining(at: start), 6000)
            XCTAssertEqual(r.queue.count, 100)
            XCTAssertEqual(Set(r.queue).count, 100)
            let counts = bank.topics.map { topic in r.queue.filter { bank.byID[$0]?.topic == topic }.count }
            XCTAssertEqual(counts, [13, 15, 20, 12, 21, 5, 14])
        }
    }

    func testShortTopicsAndTargetedPractice() throws {
        let b = try XCTUnwrap(StudyBank.bundled)
        let short = b.selection(.practice, latest: [:], topic: "Public works")
        XCTAssertEqual(short.count, 7)
        XCTAssertTrue(short.allSatisfy { b.byID[$0]?.topic == "Public works" })
        let ids = b.questions.filter { $0.topic == "Safety" }.map(\.id)
        var latest = Dictionary(uniqueKeysWithValues: ids.map { ($0, true) })
        latest[ids[0]] = false
        latest[ids[1]] = nil
        let targeted = b.selection(.practice, latest: latest, topic: "Safety")
        XCTAssertEqual(targeted.count, 10)
        XCTAssertEqual(Array(targeted.prefix(2)), Array(ids.prefix(2)))
        XCTAssertTrue(b.selection(.practice, latest: latest, topic: "Missing").isEmpty)
    }

    func testMissThenCorrectAndPersist() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var history = StudyHistory()
        history.start(.practice, in: bank, topic: "Contracts")
        let round = try XCTUnwrap(history.current)
        XCTAssertEqual(round.queue.count, 10)
        for (index, id) in round.queue.enumerated() {
            let card = try XCTUnwrap(bank.byID[id])
            history.choose(index == 0 ? (card.answer + 1) % 4 : card.answer, in: bank)
            history.choose(card.answer, in: bank) // locked until next
            history.advance(in: bank)
        }
        XCTAssertEqual(history.missed, 1)
        XCTAssertEqual(history.correct, 9)
        XCTAssertEqual(history.rounds, 1)
        history.start(.review, in: bank)
        XCTAssertEqual(history.current?.queue, [round.queue[0]])
        let first = try XCTUnwrap(bank.byID[round.queue[0]])
        history.choose(first.answer, in: bank)
        history.advance(in: bank)
        history.advance(in: bank)
        XCTAssertEqual(history.missed, 0)
        XCTAssertEqual(history.correct, 10)
        XCTAssertEqual(history.rounds, 2)
        let data = try JSONEncoder().encode(history)
        let restored = try JSONDecoder().decode(StudyHistory.self, from: data)
        XCTAssertEqual(restored, history)
    }

    func testTimedEditsNavigationFlagsAndBlankSubmission() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var h = StudyHistory()
        h.start(.full, in: bank, now: start)
        let r = try XCTUnwrap(h.current)
        let first = try XCTUnwrap(bank.byID[r.queue[0]])
        let next = try XCTUnwrap(bank.byID[r.queue[1]])
        h.choose((first.answer + 1) % 4, in: bank, now: start)
        XCTAssertEqual(h.current?.index, 0)
        h.toggleFlag(in: bank, now: start)
        h.go(to: 99, in: bank, now: start)
        h.go(to: 100, in: bank, now: start)
        XCTAssertEqual(h.current?.index, 99)
        h.go(to: 1, in: bank, now: start)
        h.choose((next.answer + 1) % 4, in: bank, now: start)
        h.go(to: 0, in: bank, now: start)
        h.choose(first.answer, in: bank, now: start)
        XCTAssertEqual(h.current?.flags, [first.id])
        XCTAssertEqual(h.current?.omitted, 98)
        XCTAssertTrue(h.latest.isEmpty)
        h.submit(in: bank, now: start.addingTimeInterval(55))
        XCTAssertEqual(h.lastFull, 1)
        XCTAssertNil(h.lastMock)
        XCTAssertEqual(h.missed, 99)
        XCTAssertEqual(h.current?.timedOut, false)
        let frozen = h
        h.choose(2, in: bank, now: start)
        h.go(to: 2, in: bank, now: start)
        h.toggleFlag(in: bank, now: start)
        h.submit(in: bank, now: start)
        h.expire(in: bank, now: start.addingTimeInterval(6500))
        XCTAssertEqual(h, frozen)
    }

    func testTimeoutRejectsLateAnswerAndCountsOnce() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var history = StudyHistory()
        history.start(.mock, in: bank, now: start)
        let round = try XCTUnwrap(history.current)
        XCTAssertEqual(round.remaining(at: start), 840)
        let first = try XCTUnwrap(bank.byID[round.queue[0]])
        history.choose(first.answer, in: bank, now: start)
        let end = try XCTUnwrap(round.deadline)
        history.choose((first.answer + 1) % 4, in: bank, now: end)
        history.expire(in: bank, now: end.addingTimeInterval(10))
        XCTAssertEqual(history.current?.timedOut, true)
        XCTAssertEqual(history.current?.answers.count, 1)
        XCTAssertEqual(history.lastMock, 1)
        XCTAssertEqual(history.missed, 13)
        XCTAssertEqual(history.rounds, 1)
    }

    func testTimedRelaunchKeepsOrderAndOriginalDeadline() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var h = StudyHistory()
        h.start(.full, in: bank, now: start)
        h.go(to: 64, in: bank, now: start)
        let round = try XCTUnwrap(h.current)
        let current = round.queue[64]
        let q = try XCTUnwrap(bank.byID[current])
        let letters = round.order(for: current)
        XCTAssertEqual(letters.sorted(), [0, 1, 2, 3])
        let letter = try XCTUnwrap(letters.firstIndex(of: q.answer))
        h.choose(letters[letter], in: bank, now: start)
        h.toggleFlag(in: bank, now: start)
        let data = try JSONEncoder().encode(h)
        var restored = StudyHistory.restored(data, in: bank)
        XCTAssertEqual(h, restored)
        XCTAssertEqual(restored.current?.order(for: current), letters)
        XCTAssertEqual(restored.current?.answers[current], q.answer)
        restored.expire(in: bank, now: start.addingTimeInterval(6000))
        XCTAssertEqual(restored.lastFull, 1)
        XCTAssertEqual(restored.current?.timedOut, true)
        XCTAssertEqual(restored.current?.omitted, 99)
    }

    func testBookmarkQueueIsIndependentOfScoresAndRoundFlags() throws {
        let b = try XCTUnwrap(StudyBank.bundled)
        var h = StudyHistory()
        h.start(.saved, in: b)
        XCTAssertNil(h.current)
        h.toggleBookmark(1)
        h.toggleBookmark(11)
        h.toggleBookmark(11)
        h.toggleBookmark(26)
        h.start(.saved, in: b)
        XCTAssertEqual(Set(h.current?.queue ?? []), Set([1, 26]))
        h.toggleFlag(in: b)
        XCTAssertTrue(h.current?.flags.isEmpty == true)
        let snapshot = try JSONEncoder().encode(h)
        let decoded = StudyHistory.restored(snapshot, in: b)
        XCTAssertEqual(decoded.bookmarks, [1, 26])
        XCTAssertEqual(decoded.missed, 0)
    }

    func testDiagnosticScoresAfterTenSubmissions() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        var history = StudyHistory()
        history.start(.diagnostic, in: bank)
        let round = try XCTUnwrap(history.current)
        history.choose(9, in: bank)
        XCTAssertEqual(history.current?.answers.count, 0)
        for id in round.queue {
            let q = try XCTUnwrap(bank.byID[id])
            history.choose(q.answer, in: bank)
        }
        XCTAssertEqual(history.lastDiagnostic, 10)
        XCTAssertEqual(history.correct, 10)
        XCTAssertEqual(history.current?.complete, true)
    }

    func testOldSavedRoundContinuesWithOriginalChoiceOrder() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        let legacy = """
        {"rounds":2,"latest":{"2":true,"3":false},"lastMock":11,
        "current":{"id":"47F90B66-747E-4A62-BB6C-9F6610FE1A11","mode":"practice","index":1,
        "complete":false,"timedOut":false,"queue":[1,2,3,4],"answers":{"1":1}}}
        """
        let h = StudyHistory.restored(Data(legacy.utf8), in: bank)
        XCTAssertEqual(h.rounds, 2)
        XCTAssertEqual(h.lastMock, 11)
        XCTAssertTrue(h.bookmarks.isEmpty)
        XCTAssertEqual(h.current?.order(for: 2), [0, 1, 2, 3])
        XCTAssertEqual(h.current?.index, 1)
        XCTAssertEqual(h.current?.answers[1], 1)
    }

    func testInvalidStoredRoundDropsOnlyRound() throws {
        let b = try XCTUnwrap(StudyBank.bundled)
        var h = StudyHistory()
        h.latest = [3: true, 20000: false]
        h.bookmarks = [3, 40000]
        h.current = Round(mode: .practice, queue: [3, 3])
        let data = try JSONEncoder().encode(h)
        let restored = StudyHistory.restored(data, in: b)
        XCTAssertNil(restored.current)
        XCTAssertEqual(restored.latest, [3: true])
        XCTAssertEqual(restored.bookmarks, [3])
        XCTAssertFalse(Round(mode: .review, queue: []).valid(in: b))
    }

    func testIncompleteOrAmbiguousBankFailsValidation() throws {
        let bank = try XCTUnwrap(StudyBank.bundled)
        let url = try XCTUnwrap(Bundle.main.url(forResource: "questions", withExtension: "json"))
        let data = try Data(contentsOf: url)
        var items = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertEqual(items.count, bank.questions.count)
        items[0]["choicesES"] = ["A", "B", "A", "C"]
        XCTAssertThrowsError(try StudyBank(data: JSONSerialization.data(withJSONObject: items)))
        XCTAssertThrowsError(try StudyBank(data: Data("[]".utf8)))
    }
}
