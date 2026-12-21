import SwiftUI

struct AnswerNote: View {
    let item: Question
    let answer: Int?
    let es: Bool
    let showText: Bool

    var body: some View {
        let correct = answer == item.answer
        let label = correct ? (es ? "Correcta" : "Correct") :
            (answer == nil ? (es ? "Sin responder" : "Unanswered") : (es ? "Incorrecta" : "Incorrect"))
        VStack(alignment: .leading, spacing: 10) {
            Label(label, systemImage: correct ? "checkmark.circle.fill" : "minus.circle.fill")
                .font(.subheadline.bold())
                .foregroundStyle(correct ? Palette.teal : Palette.rust)
            if showText {
                Text(item.prompt(es)).font(.headline)
                if let answer, !correct {
                    Text((es ? "Elegiste " : "You chose ") + item.choices(es)[answer])
                        .font(.subheadline).foregroundStyle(Palette.rust)
                }
            }
            if showText || !correct {
                Text(item.choices(es)[item.answer]).font(.subheadline.bold()).foregroundStyle(Palette.teal)
            }
            Text(item.explanation(es)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            if let url = URL(string: item.sourceURL) {
                Link(destination: url) {
                    Label(es ? "Fuente · \(url.host ?? item.source)" : item.source, systemImage: "arrow.up.right.square")
                        .font(.caption.bold()).foregroundStyle(Palette.teal)
                }
            }
        }
        .paperCard()
    }
}

struct ResultPanel: View {
    let bank: StudyBank
    let es: Bool
    let round: Round
    @Binding var history: StudyHistory
    @State private var filter: Int?
    @State private var topic: String?

    private var score: Int { round.score(in: bank) }
    private var perfect: Bool { score == round.queue.count }
    private var viewMode: Int { filter ?? (perfect ? 0 : 1) }
    private var visibleIDs: [Int] {
        round.queue.filter { id in
            guard let question = bank.byID[id], topic == nil || topic == question.topic else { return false }
            switch viewMode {
            case 1: return round.answers[id] != question.answer
            case 2: return round.flags.contains(id)
            case 3: return round.answers[id] == nil
            default: return true
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            scoreCard
            if !perfect {
                Button(es ? "Repasar errores y preguntas en blanco" : "Retry missed and blank questions") {
                    let ids = round.queue.filter { round.answers[$0] != bank.byID[$0]?.answer }
                    if !ids.isEmpty { history.current = Round(mode: .review, queue: ids.shuffled()) }
                }.buttonStyle(StudyButton())
            }
            if round.mode == .diagnostic || round.mode.timed || Set(round.queue.compactMap({ bank.byID[$0]?.topic })).count > 1 {
                topicCard
            }
            resultFilter
            let displayed = visibleIDs
            if displayed.isEmpty {
                Text(es ? "No hay resultados con estos filtros." : "No questions match these filters.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(displayed, id: \.self) { id in
                    if let item = bank.byID[id] {
                        HStack(spacing: 8) {
                            Text(item.topic(es)).font(.caption.bold()).foregroundStyle(Palette.teal)
                            if round.flags.contains(id) {
                                Image(systemName: "flag.fill").foregroundStyle(Palette.rust)
                                    .accessibilityLabel(es ? "Marcada" : "Flagged")
                            }
                            Spacer()
                            BookmarkControl(id: id, es: es, history: $history)
                        }
                        AnswerNote(item: item, answer: round.answers[id], es: es, showText: true)
                    }
                }
            }
        }
    }

    private var scoreCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(round.mode.title(es)).font(.headline).foregroundStyle(Palette.leaf)
            Text("\(score) / \(round.queue.count)")
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .monospacedDigit()
            HStack(spacing: 16) {
                Text(es ? "Errores \(round.answers.count - score)" : "Wrong \(round.answers.count - score)")
                Text(es ? "En blanco \(round.omitted)" : "Blank \(round.omitted)")
            }.font(.subheadline.monospacedDigit().bold())
            if round.timedOut {
                Text(es ? "Tiempo agotado. Las preguntas en blanco pasan al repaso." :
                        "Time is up. Blank questions are in your review list.")
            }
            Text(es ? "Este resultado mide tu práctica y no predice si aprobarás." :
                    "Your practice score does not predict whether you’ll pass.")
                .font(.subheadline)
            Button(es ? "Volver al inicio" : "Back to study") { history.current = nil }
                .buttonStyle(StudyButton(bright: true))
        }.foregroundStyle(.white).paperCard(Palette.ink)
    }

    private var topicCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(es ? "Resultados por tema" : "Results by topic").font(.headline)
            ForEach(bank.topics, id: \.self) { category in
                let items = round.queue.compactMap { bank.byID[$0] }.filter { $0.topic == category }
                if let first = items.first {
                    let right = items.filter { $0.answer == round.answers[$0.id] }.count
                    Button {
                        topic = topic == category ? nil : category
                        filter = 0
                    } label: {
                        HStack {
                            Text(first.topic(es)).font(.subheadline)
                            Spacer()
                            Text("\(right) / \(items.count)").font(.subheadline.monospacedDigit().bold())
                                .foregroundStyle(right == items.count ? Palette.teal : Palette.rust)
                            Image(systemName: topic == category ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(Palette.teal)
                        }
                        .frame(minHeight: 41)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }.paperCard()
    }

    private var resultFilter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(es ? "Respuestas" : "Answers", selection: Binding(
                get: { viewMode }, set: { filter = $0 }
            )) {
                Text(es ? "Todas" : "All").tag(0)
                Text(es ? "Repaso" : "Review").tag(1)
                if !round.flags.isEmpty { Text(es ? "Marcadas" : "Flagged").tag(2) }
                if round.omitted > 0 { Text(es ? "En blanco" : "Blank").tag(3) }
            }.pickerStyle(.segmented)
            if let topic, let question = bank.questions.first(where: { $0.topic == topic }) {
                Button {
                    self.topic = nil
                } label: {
                    Label(question.topic(es), systemImage: "xmark.circle.fill")
                        .font(.subheadline.bold())
                }
            }
        }
    }
}

struct StudyReferences: View {
    let bank: StudyBank
    let es: Bool
    @Environment(\.dismiss) private var dismiss

    private var references: [Question] {
        var seen = Set<String>()
        return bank.questions.filter { seen.insert($0.sourceURL).inserted }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(es ? "Las \(bank.questions.count) preguntas son originales. El simulacro de 100 preguntas sigue los porcentajes aproximados de los siete temas de la guía de la CSLB. El breve incluye dos preguntas por tema." :
                            "All \(bank.questions.count) questions are original. The 100-question mock follows the CSLB guide’s approximate topic weights. The mini mock has two questions per topic.")
                    Text(es ? "LicenseMark fija el tiempo de práctica en 14 o 100 minutos. No reproduce un examen oficial." :
                            "LicenseMark sets the practice timers at 14 or 100 minutes. These are independent study sessions.")
                    Text(es ? "Sin afiliación ni aprobación de la CSLB. Traducciones para practicar. Verifica los requisitos vigentes con la autoridad competente." :
                            "Independent study aid, unaffiliated with CSLB. Translations are for practice. Check current requirements with the relevant agency.")
                }
                Section(es ? "Guías de la CSLB" : "CSLB study guides") {
                    ForEach(["LawStudyGuide", "LAW_ES_StudyGuide"], id: \.self) { guide in
                        if let url = URL(string: "https://www.cslb.ca.gov/Resources/StudyGuides/\(guide).pdf") {
                            Link(guide == "LawStudyGuide" ? "Law and Business · English" : "Leyes y Negocios · Español",
                                 destination: url)
                        }
                    }
                }
                Section(es ? "Referencias externas" : "External references") {
                    ForEach(references) { item in
                        if let url = URL(string: item.sourceURL) {
                            Link(item.source, destination: url)
                        }
                    }
                }
            }
            .navigationTitle(es ? "Fuentes" : "Study sources")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(es ? "Listo" : "Done") { dismiss() }
                }
            }
        }.tint(Palette.teal)
    }
}
