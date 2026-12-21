import Foundation

/// The practice calendar is independent of answer order and language.
struct RevisionPlan: Codable, Equatable {
    struct Review: Codable, Equatable {
        var level: Int
        var due: Int
    }

    struct Attempt: Codable, Equatable, Identifiable {
        let id: UUID
        let mode: StudyMode
        let count: Int
        let score: Int
        let date: Date
    }

    static let intervals = [1, 3, 7, 14, 30]
    static let key = "licenseMark.revision.2"
    private(set) var scheduled: [Int: Review] = [:]
    private(set) var attempts: [Attempt] = []
    private var activeDay: Int?
    private var practiced: Set<Int> = []

    static func day(_ date: Date = Date(), zone: TimeZone = .current) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.ordinality(of: .day, in: .era, for: date) ?? 0
    }

    func today(_ day: Int) -> Int { day == activeDay ? practiced.count : 0 }

    func answered(on day: Int) -> Set<Int> { day == activeDay ? practiced : [] }

    func due(_ day: Int, in bank: StudyBank) -> [Int] {
        scheduled.compactMap { id, entry -> Int? in
            entry.due <= day && bank.byID[id] != nil ? id : nil
        }.sorted { lhs, rhs in
            let a = scheduled[lhs]?.due ?? 0
            let b = scheduled[rhs]?.due ?? 0
            return a == b ? lhs < rhs : a < b
        }
    }

    mutating func record(_ round: Round, in bank: StudyBank, at date: Date = Date()) {
        guard round.complete, !attempts.contains(where: { $0.id == round.id }) else { return }
        let day = Self.day(date)
        if day != activeDay { activeDay = day; practiced.removeAll() }
        for id in round.queue {
            guard let item = bank.byID[id] else { continue }
            if round.answers[id] != nil { practiced.insert(id) }
            guard round.answers[id] == item.answer else {
                scheduled.removeValue(forKey: id)
                continue
            }
            if let previous = scheduled[id], previous.due > day { continue }
            let level = min(max(0, (scheduled[id]?.level ?? -1) + 1), Self.intervals.count - 1)
            scheduled[id] = Review(level: level, due: day + Self.intervals[level])
        }
        attempts.insert(Attempt(id: round.id, mode: round.mode, count: round.queue.count,
                                score: round.score(in: bank), date: date), at: 0)
        attempts = Array(attempts.prefix(30))
    }

    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: key),
              let plan = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return plan
    }

    func save() {
        if let bytes = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(bytes, forKey: Self.key)
        }
    }
}

struct PocketMath {
    private(set) var display = "0"
    private(set) var op = ""
    private var held: Double?
    private var fresh = true

    mutating func press(_ token: String) {
        if token == "AC" { self = Self(); return }
        if display == "—" { self = Self() }
        if token == "⌫" {
            if !fresh && display.count > 1 { display.removeLast() } else { display = "0" }
            if display == "-" { display = "0" }
            return
        }
        if token == "." || (token.count == 1 && token.first?.isNumber == true) {
            if fresh { display = "0"; fresh = false }
            guard display.count < 13 else { return }
            if token == "." && display.contains(".") { return }
            display = display == "0" && token != "." ? token : display + token
            return
        }
        guard var n = Double(display) else { self = Self(); return }
        if token == "%" { n /= 100 }
        else {
            if let a = held, !fresh {
                switch op {
                case "+": n = a + n
                case "−": n = a - n
                case "×": n = a * n
                case "÷": n = a / n
                default: break
                }
            }
            op = token == "=" ? "" : token
            held = token == "=" ? nil : n
        }
        guard n.isFinite else { self = Self(); display = "—"; return }
        display = String(format: "%.11g", locale: Locale(identifier: "en_US_POSIX"), n)
        fresh = token != "%"
    }
}
