import SwiftUI

struct StudyHome: View {
    let bank: StudyBank
    @Binding var history: StudyHistory
    let plan: RevisionPlan
    let day: Int
    let es: Bool
    let reset: () -> Void
    let sources: () -> Void
    @State private var requested: StudyMode?
    @State private var planning = false
    @State private var plannedQueue: [Int] = []
    @AppStorage(ExamPlan.storageKey) private var examDay = 0

    private let weights = StudyBank.weights
    private let icons = ["building.2", "chart.bar", "person.2", "shield", "doc.text", "building.columns", "cross.case"]
    private var due: [Int] { plan.due(day, in: bank) }
    private var examHint: String {
        if examDay > 0 && examDay < day {
            return es ? "La fecha ya pasó. Elige otra para seguir." : "That date has passed. Set a new one to continue."
        }
        if examDay == day { return es ? "Examen hoy · Repaso rápido" : "Exam today · Quick review" }
        if examDay == day + 1 { return es ? "Examen mañana · Último repaso" : "Exam tomorrow · Final review" }
        if examDay > day && examDay <= day + 366 {
            return es ? "Faltan \(examDay - day) días · Ver la práctica de hoy" :
                "\(examDay - day) days left · View today’s practice"
        }
        return es ? "Elige una fecha y prioriza tus temas más difíciles." :
            "Set a date for daily practice on your weakest topics."
    }
    private var title: String {
        if !due.isEmpty { return es ? "Repaso de hoy" : "Due for review" }
        if history.missed > 0 { return es ? "Vuelve a intentarlo" : "Try your misses again" }
        if history.latest.isEmpty { return es ? "¿Por dónde empezar?" : "Find your starting point" }
        return es ? "Práctica mixta" : "Mixed practice"
    }
    private var primary: String {
        if !due.isEmpty { return es ? "Repasar · \(min(10, due.count))" : "Review · \(min(10, due.count))" }
        if history.missed > 0 { return es ? "Corregir · \(min(10, history.missed))" : "Retry · \(min(10, history.missed))" }
        return history.latest.isEmpty ? (es ? "Diagnóstico · 10" : "Start diagnostic · 10") :
            (es ? "Practicar · 10" : "Practice · 10")
    }
    private func begin() {
        if !due.isEmpty { history.current = Round(mode: .review, queue: Array(due.prefix(10))) }
        else if history.missed > 0 {
            let ids = bank.selection(.review, latest: history.latest)
            if !ids.isEmpty { history.current = Round(mode: .review, queue: Array(ids.prefix(10))) }
        } else { history.start(history.latest.isEmpty ? .diagnostic : .practice, in: bank) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            hero
            HStack(alignment: .top, spacing: 10) {
                modeButton(.mock, "timer", es ? "14 preguntas · 14 min" : "14 items · 14 min")
                modeButton(.full, "list.clipboard", es ? "100 preguntas · 100 min" : "100 items · 100 min")
            }
            HStack(spacing: 12) {
                shortcut(.review, "arrow.counterclockwise", history.missed, es ? "Errores" : "Missed")
                shortcut(.saved, "bookmark", history.bookmarks.count, es ? "Guardadas" : "Saved")
            }
            Button { planning = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "calendar.badge.clock").font(.title2).foregroundStyle(Palette.teal)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(es ? "Plan de examen" : "Exam plan").font(.headline)
                            Text("PRO").font(.caption2.bold()).padding(.horizontal, 7)
                                .padding(.vertical, 3).background(Palette.leaf, in: Capsule())
                        }
                        Text(examHint).font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold())
                }.multilineTextAlignment(.leading).paperCard()
            }.buttonStyle(.plain)
            topics
            if !plan.attempts.isEmpty { recents }
            ProInfoButton(spanish: es)
            Button(action: sources) {
                Label(es ? "Fuentes y guía de estudio" : "Sources and study guide", systemImage: "books.vertical")
            }
            Text(es ? "Práctica independiente. Los tiempos son de LicenseMark. Las puntuaciones no predicen el resultado oficial." :
                    "Independent practice. LicenseMark sets the time limits. Scores do not predict your exam result.")
                .font(.footnote).foregroundStyle(.secondary)
            Button(es ? "Borrar mi progreso" : "Erase my progress", role: .destructive, action: reset)
                .font(.footnote).padding(.vertical, 5)
        }
        .sheet(isPresented: $planning, onDismiss: {
            if !plannedQueue.isEmpty && history.current == nil {
                history.current = Round(mode: .practice, queue: plannedQueue)
            }
            plannedQueue = []
        }) {
            ProGate(spanish: es) {
                ExamPlanSheet(bank: bank, history: history, revision: plan, es: es) { ids in
                    plannedQueue = ids
                    planning = false
                }
            }
        }
        .confirmationDialog(es ? "¿Empezar la práctica con tiempo?" : "Start timed practice?", isPresented: Binding(
            get: { requested != nil }, set: { if !$0 { requested = nil } }
        ), titleVisibility: .visible, presenting: requested) { mode in
            Button(es ? "Empezar" : "Start") { history.start(mode, in: bank) }
            Button(es ? "Cancelar" : "Cancel", role: .cancel) {}
        } message: { mode in
            let n = mode == .full ? 100 : 14
            Text(es ? "\(n) preguntas en \(n) minutos. El tiempo sigue corriendo al salir de la app. Puedes revisar y cambiar respuestas antes de entregar." :
                    "\(n) questions in \(n) minutes. The clock keeps running outside the app. You can review and change answers before submitting.")
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(es ? "California · Aspectos legales del negocio" : "California · Law & Business")
                .font(.subheadline.weight(.medium)).foregroundStyle(Palette.leaf)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.system(.title2, design: .rounded, weight: .bold))
                    Text(es ? "\(history.latest.count) de \(bank.questions.count) vistas" :
                            "\(history.latest.count) of \(bank.questions.count) seen")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                }
                Spacer(minLength: 0)
                VStack(spacing: 4) {
                    ZStack {
                        Circle().stroke(.white.opacity(0.18), lineWidth: 6)
                        Circle().trim(from: 0, to: min(1, CGFloat(plan.today(day)) / 10))
                            .stroke(Palette.leaf, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(plan.today(day))/10").font(.caption.bold().monospacedDigit()).minimumScaleFactor(0.55)
                    }.frame(width: 62, height: 62)
                    Text(es ? "Hoy" : "Today").font(.caption)
                }
            }
            Button(action: begin) {
                HStack { Text(primary); Image(systemName: "arrow.right") }
            }.buttonStyle(StudyButton(bright: true))
            if history.latest.isEmpty {
                Text(es ? "Sin límite de tiempo. Al final verás qué temas repasar." :
                        "No timer. Finish to see which topics need work.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.9))
            }
        }.foregroundStyle(.white).paperCard(Palette.ink)
    }

    private var topics: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(es ? "Por tema" : "By topic").font(.title3.bold())
                Spacer()
                Text(es ? "Aciertos / vistas" : "Correct / seen").font(.caption)
            }
            ForEach(Array(bank.topics.enumerated()), id: \.offset) { i, topic in
                topicButton(i, topic)
                if i < bank.topics.count - 1 { Divider() }
            }
            Text(es ? "Los porcentajes reflejan el peso aproximado en la guía de la CSLB." :
                    "Percentages show approximate weights in the CSLB guide.")
                .font(.caption).foregroundStyle(.secondary)
        }.paperCard()
    }

    private func topicButton(_ index: Int, _ topic: String) -> some View {
        let cards = bank.questions.filter { $0.topic == topic }
        let seen = cards.filter { history.latest[$0.id] != nil }.count
        let correct = cards.filter { history.latest[$0.id] == true }.count
        return Button { history.start(.practice, in: bank, topic: topic) } label: {
            HStack(spacing: 12) {
                Image(systemName: icons[index]).frame(width: 24).foregroundStyle(Palette.teal)
                VStack(alignment: .leading, spacing: 5) {
                    Text(cards.first?.topic(es) ?? topic).font(.subheadline.bold())
                    Text(es ? "\(weights[index])% · \(cards.count) preguntas" : "\(weights[index])% · \(cards.count) items")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text(seen == 0 ? "—" : "\(correct)/\(seen)").font(.subheadline.monospacedDigit().weight(.semibold))
                Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(.secondary)
            }.multilineTextAlignment(.leading).frame(minHeight: 46).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var recents: some View {
        DisclosureGroup(es ? "Últimas sesiones" : "Recent rounds") {
            ForEach(plan.attempts.prefix(10)) { a in
                HStack {
                    Text(a.mode.title(es))
                    Spacer()
                    Text(a.date, style: .date).foregroundStyle(.secondary)
                    Text("\(a.score)/\(a.count)").bold()
                }.font(.caption.monospacedDigit()).padding(.vertical, 6)
            }
        }.paperCard()
    }

    private func modeButton(_ mode: StudyMode, _ symbol: String, _ note: String) -> some View {
        Button { requested = mode } label: {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(Palette.teal)
                Text(mode.title(es)).font(.headline)
                Text(note).font(.caption).foregroundStyle(.secondary)
            }.multilineTextAlignment(.leading).paperCard()
        }.buttonStyle(.plain)
    }

    private func shortcut(_ mode: StudyMode, _ icon: String, _ count: Int, _ label: String) -> some View {
        Button { history.start(mode, in: bank) } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                Text(label)
                Text("\(count)").monospacedDigit()
            }.font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44)
                .background(.white, in: Capsule())
        }.disabled(count == 0)
    }
}

struct MathSheet: View {
    @Binding var calculator: PocketMath
    var es: Bool
    @Environment(\.dismiss) private var dismiss
    private let keys = ["AC", "⌫", "%", "÷", "7", "8", "9", "×", "4", "5", "6", "−", "1", "2", "3", "+", "0", ".", "="]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        Text(calculator.op).foregroundStyle(Palette.teal)
                        Spacer()
                        Text(calculator.display).font(.largeTitle.monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1)
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 9) {
                        ForEach(keys, id: \.self) { token in
                            Button { calculator.press(token) } label: {
                                Text(token).font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 48)
                                    .background(token == "=" ? Palette.leaf : Palette.paper, in: RoundedRectangle(cornerRadius: 13))
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(20)
            }.navigationTitle(es ? "Calculadora" : "Calculator")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button(es ? "Listo" : "Done") { dismiss() } }
                }
        }.presentationDetents([.fraction(0.65), .large])
    }
}
