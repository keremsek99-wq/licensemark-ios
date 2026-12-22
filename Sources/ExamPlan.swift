import Foundation

/// The simple pace shown before Pro: unseen questions over the days left.
enum ExamPace {
    static func perDay(unseen: Int, days: Int) -> Int {
        guard unseen > 0 else { return 0 }
        return Int((Double(unseen) / Double(max(1, days))).rounded(.up))
    }
}

/// A local calendar day travels with the learner, even across time zones.
struct ExamPlan {
    static let storageKey = "licenseMark.examDay"

    struct Focus: Identifiable {
        let id: String
        let spanish: String
        let weight: Int
        let seen: Int
        let missed: Int
        let pending: [Int]

        // One correct and one missed observation smooth very small samples.
        // This is a selection weight, never a predicted score.
        var priority: Double { Double(weight * (missed + 1)) / Double(seen + 2) }
    }

    let daysLeft: Int
    let todayCount: Int
    let target: Int
    let pendingCount: Int
    let topics: [Focus]
    let queue: [Int]
    let errors: Int
    let reviews: Int
    var newItems: Int { queue.count - errors - reviews }
    var met: Bool { todayCount >= target }

    init(bank: StudyBank, history: StudyHistory, revision: RevisionPlan, today: Int, until: Int) {
        let days = max(0, until) - today
        daysLeft = days
        let tried = revision.answered(on: today).intersection(bank.byID.keys)
        todayCount = tried.count
        let due = Set(revision.due(today, in: bank))
        let latest = history.latest
        var groups: [Focus] = []
        var open = Set<Int>()
        for (index, name) in bank.topics.enumerated() {
            let cards = bank.questions.filter { $0.topic == name }
            let ids = cards.map(\.id)
            let wrong = ids.filter { latest[$0] == false }
            let review = ids.filter { latest[$0] == true && due.contains($0) }
            let unseen = ids.filter { latest[$0] == nil }
            let pending = wrong + review + unseen
            open.formUnion(pending)
            guard !pending.isEmpty else { continue }
            groups.append(Focus(id: name, spanish: cards.first?.topicES ?? name,
                                weight: StudyBank.weights[index], seen: ids.count - unseen.count,
                                missed: wrong.count, pending: pending))
        }
        groups.sort { $0.priority == $1.priority ? $0.id < $1.id : $0.priority > $1.priority }
        topics = groups
        pendingCount = open.count
        // Keep today's completed questions in the denominator. Repeating a miss
        // cannot inflate progress. Leave the exam day free where possible.
        let load = open.union(tried).count
        let pace = Int(ceil(Double(load) / Double(max(days, 1))))
        let goal = days < 0 ? 0 : min(load, max(10, pace))
        target = goal
        let gap = max(0, goal - tried.count)
        let limit = days < 0 ? 0 : min(10, gap > 0 ? gap : 10)
        var selected: [Int] = []
        var uses = [Int](repeating: 0, count: groups.count)
        // Spread a ten-item round across topics by diminishing each score
        // after a pick. Finish fresh work before repeating today's mistakes.
        for repeatToday in [false, true] {
            var pools = groups.map { $0.pending.filter { tried.contains($0) == repeatToday } }
            while selected.count < limit {
                var best = -1.0
                var choice: Int?
                for i in groups.indices where !pools[i].isEmpty {
                    let score = groups[i].priority / Double(uses[i] + 1)
                    if score > best { best = score; choice = i }
                }
                guard let choice else { break }
                selected.append(pools[choice].removeFirst())
                uses[choice] += 1
            }
        }
        queue = selected
        errors = selected.filter { latest[$0] == false }.count
        reviews = selected.filter { latest[$0] == true }.count
    }
}
