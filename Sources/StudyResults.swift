import SwiftUI
import Combine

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
                .accessibilityAddTraits(.isHeader)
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
                        .font(.caption.bold()).foregroundStyle(Palette.teal).frame(minHeight: 44)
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
    let next: NextStudySet
    @State private var filter: ResultFilter?
    @State private var topic: String?

    private var score: Int { round.score(in: bank) }
    private var perfect: Bool { score == round.queue.count }
    private var viewMode: ResultFilter { filter ?? (perfect ? .all : .missed) }
    private var visibleIDs: [Int] { round.results(in: bank, matching: viewMode, topic: topic) }
    private var retryIDs: [Int] { round.retryIDs(in: bank, matching: viewMode, topic: topic) }
    private var topicNames: [String] {
        let present = Set(round.queue.compactMap { bank.byID[$0]?.topic })
        return bank.topics.filter { present.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            scoreCard
            Button(es ? "Volver al inicio" : "Back to study") { history.current = nil }
                .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            resultFilter
            let displayed = visibleIDs
            if displayed.isEmpty {
                Button(es ? "Sin coincidencias · Ver todas" : "No matches · Show all") {
                    topic = nil
                    filter = .all
                }.font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44)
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
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .monospacedDigit().accessibilityLabel(es ? "\(score) aciertos de \(round.queue.count)" :
                                                        "\(score) correct out of \(round.queue.count)")
            if !round.previousMisses.isEmpty {
                let count = round.corrected(in: bank)
                let total = round.previousMisses.count
                Label(es ? "Errores anteriores corregidos · \(count) de \(total)" :
                        "Previous misses corrected · \(count) of \(total)", systemImage: "arrow.counterclockwise")
                    .font(.subheadline.bold()).foregroundStyle(Palette.leaf)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if round.omitted > 0 {
                Text(es ? "Errores \(round.answers.count - score) · En blanco \(round.omitted)" :
                        "Wrong \(round.answers.count - score) · Blank \(round.omitted)")
                    .font(.subheadline.monospacedDigit().bold())
            }
            if round.timedOut {
                Text(es ? "Tiempo agotado. Las preguntas en blanco pasan al repaso." :
                        "Time is up. Blank questions are in your review list.")
            }
            Divider().overlay(Color.white.opacity(0.25))
            NextStudyAction(next: next, history: $history, bank: bank, es: es)
            Text(es ? "Tu puntuación de práctica no predice el resultado oficial." :
                    "Practice scores do not predict your exam result.")
                .font(.footnote).foregroundStyle(.white.opacity(0.9))
        }.foregroundStyle(.white).paperCard(Palette.ink)
    }

    private func categoryLabel(_ category: String) -> String {
        let items = round.queue.compactMap { bank.byID[$0] }.filter { $0.topic == category }
        let right = items.filter { $0.answer == round.answers[$0.id] }.count
        let name = items.first?.topic(es) ?? category
        return "\(name) · \(right)/\(items.count)"
    }

    private var topicMenu: some View {
        Menu {
            Picker(es ? "Resultados por tema" : "Results by topic", selection: $topic) {
                Text(es ? "Todos los temas" : "All topics").tag(nil as String?)
                ForEach(topicNames, id: \.self) { category in
                    Text(categoryLabel(category)).tag(Optional(category))
                }
            }
        } label: {
            HStack {
                Image(systemName: "line.3.horizontal.decrease.circle")
                Text(topic.map(categoryLabel) ?? (es ? "Todos los temas" : "All topics"))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }.multilineTextAlignment(.leading).font(.subheadline.bold()).frame(minHeight: 44)
        }
        .accessibilityHint(es ? "Filtra las respuestas y consulta tus aciertos por tema." :
                                "Filter answers and see scores for each topic.")
    }

    private var answerPicker: some View {
        Picker(es ? "Respuestas" : "Answers", selection: Binding<ResultFilter>(
            get: { viewMode }, set: { filter = $0 }
        )) {
            Text(es ? "Todas" : "All").tag(ResultFilter.all)
            Text(es ? "Errores" : "Missed").tag(ResultFilter.missed)
            if !round.flags.isEmpty { Text(es ? "Marcadas" : "Flagged").tag(ResultFilter.flagged) }
            if round.omitted > 0 { Text(es ? "En blanco" : "Blank").tag(ResultFilter.blank) }
        }
    }

    private var resultFilter: some View {
        VStack(alignment: .leading, spacing: 8) {
            if topicNames.count > 1 { topicMenu }
            ViewThatFits(in: .horizontal) {
                answerPicker.pickerStyle(.segmented).fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity)
                answerPicker.pickerStyle(.menu).frame(minHeight: 44)
            }
            let retries = retryIDs
            if !retries.isEmpty && (topic != nil || viewMode == .blank || viewMode == .flagged || Set(retries) != Set(next.queue)) {
                Button {
                    history.retry(from: round.id, in: bank, matching: viewMode, topic: topic)
                } label: {
                    Label(es ? "Repetir errores · \(retries.count)" : "Retry misses · \(retries.count)",
                          systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .font(.subheadline.bold())
                        .background(Palette.teal.opacity(0.09), in: Capsule())
                }.accessibilityHint(es ? "Solo los errores y las preguntas en blanco de esta selección." :
                                         "Only incorrect or unanswered questions in this selection.")
            }
        }.paperCard()
        .onChange(of: filter) { _, _ in ReviewMilestone.cancel.send(()) }
        .onChange(of: topic) { _, _ in ReviewMilestone.cancel.send(()) }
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
