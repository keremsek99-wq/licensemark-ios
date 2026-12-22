import Foundation

struct Question: Decodable, Identifiable {
    let id: Int
    let topic, prompt, explanation, source, sourceURL: String
    let choices: [String]
    let answer: Int
    let topicES, promptES, explanationES: String
    let choicesES: [String]

    func topic(_ es: Bool) -> String { es ? topicES : topic }
    func prompt(_ es: Bool) -> String { es ? promptES : prompt }
    func choices(_ es: Bool) -> [String] { es ? choicesES : choices }
    func explanation(_ es: Bool) -> String { es ? explanationES : explanation }

    var valid: Bool {
        let labels = [topic, topicES, prompt, promptES, explanation, explanationES, source]
        guard id > 0, (0..<4).contains(answer), let url = URL(string: sourceURL),
              url.scheme == "https", url.host != nil,
              (labels + choices + choicesES).allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { return false }
        return [choices, choicesES].allSatisfy { $0.count == 4 && Set($0).count == 4 }
    }
}

struct StudyBank {
    let questions: [Question]
    let byID: [Int: Question]
    let topics = ["Licensing", "Finances", "Employment", "Insurance & liens", "Contracts", "Public works", "Safety"]
    // Convert the guide's approximate weights into a 100-item practice blueprint.
    static let weights = [13, 15, 20, 12, 21, 5, 14]

    static let bundled: StudyBank? = {
        guard let url = Bundle.main.url(forResource: "questions", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? StudyBank(data: data)
    }()

    enum ContentError: Error { case malformed }

    init(data: Data) throws {
        let list = try JSONDecoder().decode([Question].self, from: data)
        let groups = Dictionary(grouping: list, by: \.topic)
        guard groups.count == topics.count, Set(list.map(\.id)).count == list.count,
              list.allSatisfy(\.valid) else { throw ContentError.malformed }
        for (topic, count) in zip(topics, Self.weights) {
            guard let group = groups[topic], group.count >= count,
                  Set(group.map(\.topicES)).count == 1 else { throw ContentError.malformed }
        }
        questions = list
        byID = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }

    /// The free edition: about 40% of the exam weights, taken in order so the
    /// set never changes between launches. It covers a full mini mock.
    static let sampleQuota = [5, 6, 8, 5, 8, 2, 6]

    private init(list: [Question]) {
        questions = list
        byID = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }

    func sample() -> StudyBank {
        var picked = Set<Int>()
        for (topic, count) in zip(topics, Self.sampleQuota) {
            picked.formUnion(questions.filter { $0.topic == topic }.prefix(count).map(\.id))
        }
        return StudyBank(list: questions.filter { picked.contains($0.id) })
    }

    func selection(_ mode: StudyMode, latest: [Int: Bool], topic: String? = nil,
                   bookmarks: Set<Int> = []) -> [Int] {
        if mode == .warmup {
            // From advertising to pricing and taking a deposit. Keep the sequence
            // usable if a future edition retires one of these bilingual questions.
            let featured = [1, 5, 17].filter { byID[$0] != nil }
            let others = questions.map(\.id).filter { !featured.contains($0) }
            return Array((featured + others).prefix(3))
        }
        func priority(_ items: [Question]) -> [Int] {
            let ids = items.map(\.id).shuffled()
            let mistakes = ids.filter { latest[$0] == false }
            let unseen = ids.filter { latest[$0] == nil }
            return mistakes + unseen + ids.filter { latest[$0] == true }
        }
        if mode == .review {
            return questions.filter { latest[$0.id] == false }.map(\.id).shuffled()
        }
        if mode == .saved {
            return priority(questions.filter { bookmarks.contains($0.id) })
        }
        if mode == .practice, let topic {
            return Array(priority(questions.filter { $0.topic == topic }).prefix(10))
        }
        var ids: [Int] = []
        for (index, name) in topics.enumerated() {
            let count = mode == .full ? Self.weights[index] : (mode == .mock ? 2 : 1)
            let pool = questions.filter { $0.topic == name }
            let ordered = mode.timed ? pool.map(\.id).shuffled() : priority(pool)
            ids.append(contentsOf: ordered.prefix(count))
        }
        if mode == .diagnostic || mode == .practice {
            let picked = Set(ids)
            let others = priority(questions.filter { !picked.contains($0.id) })
            ids.append(contentsOf: others.prefix(10 - ids.count))
        }
        return ids.shuffled()
    }
}

enum StudyMode: String, Codable {
    case warmup, diagnostic, practice, mock, full, review, saved

    func title(_ es: Bool) -> String {
        switch self {
        case .warmup: return es ? "Práctica inicial" : "Warm-up"
        case .diagnostic: return es ? "Diagnóstico" : "Diagnostic"
        case .practice: return es ? "Práctica" : "Practice"
        case .mock: return es ? "Simulacro breve" : "Mini mock"
        case .full: return es ? "Simulacro de 100" : "100-question mock"
        case .review: return es ? "Repaso" : "Review"
        case .saved: return es ? "Guardadas" : "Saved"
        }
    }

    var instant: Bool { self == .warmup || self == .practice || self == .review || self == .saved }
    var timed: Bool { self == .mock || self == .full }
}

enum ResultFilter: Hashable {
    case all, missed, flagged, blank
}

struct Round: Codable, Equatable, Identifiable {
    let id: UUID
    let mode: StudyMode
    let queue: [Int]
    let deadline: Date?
    // Answers always use the canonical bilingual answer key, never a displayed letter.
    var answers: [Int: Int] = [:]
    var index = 0
    var complete = false
    var timedOut = false
    var flags: Set<Int> = []
    var previousMisses: Set<Int> = []
    private let options: [Int: [Int]]

    init(mode: StudyMode, queue: [Int], start: Date = Date()) {
        id = UUID()
        self.mode = mode
        self.queue = queue
        deadline = mode.timed ? start.addingTimeInterval(mode == .full ? 6000 : 840) : nil
        var layout: [Int: [Int]] = [:]
        for item in queue { layout[item] = (0..<4).shuffled() }
        options = layout
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        mode = try c.decode(StudyMode.self, forKey: .mode)
        queue = try c.decode([Int].self, forKey: .queue)
        deadline = try c.decodeIfPresent(Date.self, forKey: .deadline)
        answers = try c.decode([Int: Int].self, forKey: .answers)
        index = try c.decode(Int.self, forKey: .index)
        complete = try c.decode(Bool.self, forKey: .complete)
        timedOut = try c.decode(Bool.self, forKey: .timedOut)
        flags = try c.decodeIfPresent(Set<Int>.self, forKey: .flags) ?? []
        previousMisses = try c.decodeIfPresent(Set<Int>.self, forKey: .previousMisses) ?? []
        // Original saved rounds used the unshuffled order.
        options = try c.decodeIfPresent([Int: [Int]].self, forKey: .options) ?? [:]
    }

    func order(for itemID: Int) -> [Int] { options[itemID] ?? [0, 1, 2, 3] }

    func valid(in bank: StudyBank) -> Bool {
        let ids = Set(queue)
        guard queue.indices.contains(index), ids.count == queue.count,
              queue.allSatisfy({ bank.byID[$0] != nil }),
              (deadline != nil) == mode.timed, flags.isSubset(of: ids), previousMisses.isSubset(of: ids),
              options.allSatisfy({ ids.contains($0.key) && $0.value.sorted() == [0, 1, 2, 3] })
        else { return false }
        return answers.allSatisfy { ids.contains($0.key) && (0..<4).contains($0.value) }
    }

    func remaining(at now: Date) -> Int {
        guard let deadline else { return 0 }
        return max(0, Int(ceil(deadline.timeIntervalSince(now))))
    }

    var omitted: Int { queue.count - answers.count }

    func results(in bank: StudyBank, matching filter: ResultFilter, topic: String?) -> [Int] {
        guard complete else { return [] }
        return queue.filter { id in
            guard let item = bank.byID[id], topic == nil || topic == item.topic else { return false }
            switch filter {
            case .all: return true
            case .missed: return answers[id] != item.answer
            case .flagged: return flags.contains(id)
            case .blank: return answers[id] == nil
            }
        }
    }

    func retryIDs(in bank: StudyBank, matching filter: ResultFilter, topic: String?) -> [Int] {
        results(in: bank, matching: filter, topic: topic).filter { answers[$0] != bank.byID[$0]?.answer }
    }

    func corrected(in bank: StudyBank) -> Int {
        previousMisses.filter { id in
            guard let question = bank.byID[id] else { return false }
            return answers[id] == question.answer
        }.count
    }

    func justFinished(after previous: Round?) -> Bool {
        guard let previous, previous.id == id, !previous.complete else { return false }
        return complete && !timedOut && answers.count >= 3 && omitted == 0
    }
    func score(in bank: StudyBank) -> Int {
        queue.filter { id in
            guard let answer = answers[id] else { return false }
            return answer == bank.byID[id]?.answer
        }.count
    }
}

struct StudyHistory: Equatable, Codable {
    var latest: [Int: Bool] = [:]
    var rounds = 0
    var lastDiagnostic: Int?
    var lastMock: Int?
    var lastFull: Int?
    var bookmarks: Set<Int> = []
    var current: Round?
    private(set) var lastResult: Round?
    var missed: Int { latest.values.filter { !$0 }.count }
    var correct: Int { latest.values.filter { $0 }.count }

    static let storageKey = "licenseMark.progress.1"

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        latest = try c.decode([Int: Bool].self, forKey: .latest)
        rounds = try c.decode(Int.self, forKey: .rounds)
        lastDiagnostic = try c.decodeIfPresent(Int.self, forKey: .lastDiagnostic)
        lastMock = try c.decodeIfPresent(Int.self, forKey: .lastMock)
        lastFull = try c.decodeIfPresent(Int.self, forKey: .lastFull)
        bookmarks = try c.decodeIfPresent(Set<Int>.self, forKey: .bookmarks) ?? []
        current = try c.decodeIfPresent(Round.self, forKey: .current)
        lastResult = try c.decodeIfPresent(Round.self, forKey: .lastResult)
    }

    static func restored(_ data: Data, in bank: StudyBank) -> StudyHistory {
        guard var history = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        history.latest = history.latest.filter { bank.byID[$0.key] != nil }
        history.bookmarks.formIntersection(bank.byID.keys)
        if let round = history.current, !round.valid(in: bank) { history.current = nil }
        if let last = history.lastResult, !last.complete || !last.valid(in: bank) { history.lastResult = nil }
        if let round = history.current, round.complete { history.lastResult = round }
        return history
    }

    static func load(in bank: StudyBank?) -> StudyHistory {
        guard let bank, let data = UserDefaults.standard.data(forKey: storageKey) else { return Self() }
        return restored(data, in: bank)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    mutating func start(_ mode: StudyMode, in bank: StudyBank, topic: String? = nil, now: Date = Date()) {
        let queue = bank.selection(mode, latest: latest, topic: topic, bookmarks: bookmarks)
        guard !queue.isEmpty else { return }
        current = Round(mode: mode, queue: queue, start: now)
    }

    mutating func reopenLastResult() {
        guard current == nil, let lastResult, lastResult.complete else { return }
        current = lastResult
    }

    mutating func retry(from roundID: UUID, in bank: StudyBank, matching filter: ResultFilter, topic: String?) {
        guard let round = current, round.id == roundID, round.complete else { return }
        let ids = round.retryIDs(in: bank, matching: filter, topic: topic)
        guard !ids.isEmpty else { return }
        current = Round(mode: .review, queue: ids.shuffled())
    }

    mutating func answerWarmup(_ option: Int, round: Round, in bank: StudyBank) {
        guard round.mode == .warmup, !round.complete, (0..<4).contains(option) else { return }
        if current == nil {
            guard latest.isEmpty, round.index == 0, round.answers.isEmpty, round.valid(in: bank) else { return }
            current = round
        }
        guard current?.id == round.id, current?.index == round.index else { return }
        choose(option, in: bank)
    }

    mutating func toggleBookmark(_ id: Int) {
        if !bookmarks.insert(id).inserted { bookmarks.remove(id) }
    }

    mutating func toggleFlag(in bank: StudyBank, now: Date = Date()) {
        expire(in: bank, now: now)
        guard let round = current, !round.complete, round.mode.timed else { return }
        let id = round.queue[round.index]
        if round.flags.contains(id) { current?.flags.remove(id) }
        else { current?.flags.insert(id) }
    }

    mutating func go(to index: Int, in bank: StudyBank, now: Date = Date()) {
        expire(in: bank, now: now)
        guard let round = current, round.mode.timed, !round.complete,
              round.queue.indices.contains(index) else { return }
        current?.index = index
    }

    mutating func choose(_ option: Int, in bank: StudyBank, now: Date = Date()) {
        expire(in: bank, now: now)
        guard let round = current, !round.complete, round.queue.indices.contains(round.index),
              (0..<4).contains(option) else { return }
        let id = round.queue[round.index]
        guard round.mode.timed || round.answers[id] == nil else { return }
        current?.answers[id] = option
        if round.mode == .diagnostic { advance(in: bank) }
    }

    mutating func advance(in bank: StudyBank) {
        guard let round = current, !round.complete, !round.mode.timed,
              round.queue.indices.contains(round.index),
              round.answers[round.queue[round.index]] != nil else { return }
        if round.index == round.queue.count - 1 {
            finish(in: bank, timedOut: false)
        } else {
            current?.index += 1
        }
    }

    mutating func submit(in bank: StudyBank, now: Date = Date()) {
        guard current?.mode.timed == true else { return }
        expire(in: bank, now: now)
        finish(in: bank, timedOut: false)
    }

    mutating func expire(in bank: StudyBank, now: Date = Date()) {
        if let end = current?.deadline, now >= end { finish(in: bank, timedOut: true) }
    }

    private mutating func finish(in bank: StudyBank, timedOut: Bool) {
        guard let round = current, !round.complete else { return }
        current?.previousMisses = Set(round.queue.filter { latest[$0] == false })
        for id in round.queue {
            if let question = bank.byID[id] { latest[id] = round.answers[id] == question.answer }
        }
        current?.complete = true
        current?.timedOut = timedOut
        lastResult = current
        rounds += 1
        switch round.mode {
        case .mock: lastMock = round.score(in: bank)
        case .full: lastFull = round.score(in: bank)
        case .diagnostic: lastDiagnostic = round.score(in: bank)
        default: break
        }
    }
}

/// A single suggestion for both results and home. The first
/// matching rule wins. This queue never replaces a round already in progress.
struct NextStudySet {
    enum Reason: Equatable { case calendar, due, focus, discover, mixed }
    let reason: Reason
    let queue: [Int]
    var mode: StudyMode { reason == .due ? .review : .practice }

    init(bank: StudyBank, history: StudyHistory, revision: RevisionPlan, today: Int, examDay: Int? = nil) {
        if let examDay, (today...today + 366).contains(examDay) {
            let plan = ExamPlan(bank: bank, history: history, revision: revision, today: today, until: examDay)
            if !plan.met && !plan.queue.isEmpty {
                reason = .calendar
                queue = plan.queue
                return
            }
        }
        let due = revision.due(today, in: bank)
        if !due.isEmpty {
            reason = .due
            queue = Array(due.prefix(10))
            return
        }
        let fresh = bank.questions.filter { history.latest[$0.id] == nil }
        let misses = bank.questions.filter { history.latest[$0.id] == false }.prefix(3)
        if !misses.isEmpty {
            // Check transfer to another example before repeating the actual miss.
            var examples: [Int] = []
            for miss in misses {
                if let next = fresh.first(where: { $0.topic == miss.topic && !examples.contains($0.id) }) {
                    examples.append(next.id)
                }
            }
            reason = .focus
            queue = examples + misses.map(\.id)
            return
        }
        if !fresh.isEmpty {
            let seen = Set(bank.questions.filter { history.latest[$0.id] != nil }.map(\.topic))
            let untried = bank.topics.filter { !seen.contains($0) }
            let topics = untried.isEmpty ? bank.topics : untried
            reason = .discover
            queue = topics.compactMap { topic in fresh.first { $0.topic == topic }?.id }
            return
        }
        reason = .mixed
        queue = bank.selection(.practice, latest: history.latest)
    }
}
