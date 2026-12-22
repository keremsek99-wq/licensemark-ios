import SwiftUI

struct StudyHome: View {
    let bank: StudyBank
    let full: StudyBank
    @Binding var history: StudyHistory
    let plan: RevisionPlan
    let day: Int
    let es: Bool
    let next: NextStudySet
    let reset: () -> Void
    let sources: () -> Void
    @EnvironmentObject private var store: ProAccess
    @State private var requested: StudyMode?
    @State private var paywall = false
    @State private var pitch: ProPitch?
    @State private var planning = false
    @State private var plannedQueue: [Int] = []
    @AppStorage(ExamPlan.storageKey) private var examDay = 0

    private let weights = StudyBank.weights
    private let icons = ["building.2", "chart.bar", "person.2", "shield", "doc.text", "building.columns", "cross.case"]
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
        if history.missed > 0 {
            return es ? "Elige tu fecha para repartir el repaso de tus errores entre los días que quedan." :
                "Set your exam date to spread missed questions across the days you have left."
        }
        if !history.latest.isEmpty {
            return es ? "Elige tu fecha para calcular cuántas preguntas practicar al día." :
                "Set your exam date to find a daily pace for the remaining questions."
        }
        return es ? "Elige una fecha y prioriza tus temas más difíciles." :
            "Set a date for daily practice on your weakest topics."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if history.latest.isEmpty && next.reason != .calendar {
                DisclosureGroup {
                    options.padding(.top, 12)
                    if limited { examCard } else { examButton }
                } label: {
                    Label(es ? "Otras formas de practicar" : "Other ways to practice", systemImage: "square.grid.2x2")
                        .font(.headline).frame(minHeight: 44)
                }
            } else {
                hero
                if let last = history.lastResult {
                    Button {
                        history.reopenLastResult()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "clock.arrow.circlepath").foregroundStyle(Palette.teal)
                            Text(es ? "Últimos resultados" : "Last results")
                            Spacer(minLength: 0)
                            Text("\(last.score(in: full))/\(last.queue.count)").monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                        }
                        .font(.subheadline.bold()).multilineTextAlignment(.leading)
                        .padding(.horizontal, 16).frame(minHeight: 50)
                        .background(.white, in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain)
                }
                if limited { examCard } else { examButton }
                options
                if !plan.attempts.isEmpty { recents }
            }
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 14) {
                    Button(action: sources) {
                        Label(es ? "Fuentes y guía de estudio" : "Sources and study guide", systemImage: "books.vertical")
                            .frame(minHeight: 44)
                    }
                    ProInfoButton(spanish: es)
                    if !history.latest.isEmpty || !history.bookmarks.isEmpty || examDay != 0 {
                        Button(es ? "Borrar mi progreso" : "Erase my progress", role: .destructive, action: reset)
                            .font(.subheadline).frame(minHeight: 44)
                    }
                }.padding(.top, 10)
            } label: {
                Label(es ? "Fuentes y ajustes" : "Sources and settings", systemImage: "gearshape")
                    .font(.subheadline.bold()).frame(minHeight: 44)
            }
            Text(es ? "Práctica independiente para el examen de la CSLB. LicenseMark fija los tiempos. Las puntuaciones no predicen el resultado oficial." :
                    "Independent CSLB practice. LicenseMark sets the time limits. Scores do not predict your exam result.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .sheet(isPresented: $planning, onDismiss: {
            if !plannedQueue.isEmpty && history.current == nil {
                history.current = Round(mode: .practice, queue: plannedQueue)
            }
            plannedQueue = []
        }) {
            ProGate(spanish: es) {
                ExamPlanSheet(bank: full, history: history, revision: plan, es: es) { ids in
                    plannedQueue = ids
                    planning = false
                }
            }
        }
        .sheet(isPresented: $paywall) { ProPaywall(spanish: es, pitch: pitch) }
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

    private var limited: Bool { bank.questions.count < full.questions.count }

    private var hasDate: Bool { examDay >= day && examDay <= day + 366 }
    private var pace: Int {
        ExamPace.perDay(unseen: full.questions.count - history.latest.count, days: examDay - day)
    }

    private func dated(_ offset: Int) -> Date {
        let calendar = Calendar(identifier: .gregorian)
        return calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: Date())) ?? Date()
    }

    /// One card for the exam date and the Pro limit. The date and the pace are free.
    private var examCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(es ? "¿Cuándo es tu examen?" : "When is your exam?", systemImage: "calendar.badge.clock")
                .font(.headline)
            if hasDate {
                DatePicker(es ? "Fecha del examen" : "Exam date", selection: Binding(
                    get: { dated(examDay - day) },
                    set: { examDay = day + (Calendar(identifier: .gregorian).dateComponents([.day], from: dated(0), to: $0).day ?? 0) }
                ), in: dated(0)...dated(366), displayedComponents: .date)
                    .datePickerStyle(.compact).font(.subheadline)
                if pace > 0 {
                    Text(es ? "\(pace) preguntas nuevas al día para ver las \(full.questions.count)." :
                            "\(pace) new questions a day to see all \(full.questions.count).")
                        .font(.subheadline.bold()).foregroundStyle(Palette.teal)
                }
            } else {
                Text(es ? "Elige la fecha para ver cuántas preguntas te tocan al día." :
                        "Pick the date to see how many questions you need each day.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button(es ? "Elegir fecha" : "Choose a date") { examDay = day + 14 }
                    .font(.subheadline.bold()).foregroundStyle(Palette.teal)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(Palette.teal.opacity(0.1), in: Capsule())
            }
            Divider()
            Button {
                pitch = hasDate && pace > 0 && examDay > day ? ProCatalog.pace(pace, days: examDay - day, es) : nil
                paywall = true
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(es ? "Desbloquea las \(full.questions.count) preguntas" : "Unlock all \(full.questions.count) questions")
                            .font(.subheadline.bold())
                        Text(es ? "Tienes \(bank.questions.count) gratis." : "You have \(bank.questions.count) free.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Text("Pro").font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Palette.leaf, in: Capsule())
                }.multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("pro.limit")
        }.paperCard()
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(es ? "California · Leyes y negocios" : "California · Law & Business",
                  systemImage: "checkmark.seal")
                .font(.subheadline.weight(.medium)).foregroundStyle(Palette.leaf)
            NextStudyAction(next: next, history: $history, bank: bank, es: es)
            Divider().overlay(Color.white.opacity(0.25))
            let count = plan.today(day)
            let goal = 10
            let today = (es ? "Hoy · " : "Today · ") +
                (next.reason == .calendar || count > goal ? "\(count)" : "\(count)/\(goal)")
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(today)
                    Spacer()
                    coverage
                }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 5) {
                    Text(today)
                    coverage
                }
            }.font(.subheadline.monospacedDigit().weight(.medium))
            if next.reason != .calendar {
                ProgressView(value: Double(min(count, goal)), total: Double(goal))
                    .tint(Palette.leaf)
                    .accessibilityLabel(es ? "Meta diaria de 10 preguntas" : "Daily goal of 10 questions")
            }
        }.foregroundStyle(.white).paperCard(Palette.ink)
    }

    private var coverage: some View {
        Text(es ? "\(history.latest.count) de \(full.questions.count) vistas" :
                "\(history.latest.count) of \(full.questions.count) seen")
    }

    private var examButton: some View {
        Button { planning = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar.badge.clock").font(.title2).foregroundStyle(Palette.teal)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text((es ? "Plan de examen" : "Exam plan") + (store.rights.unlocked ? "" : " · Pro")).font(.headline)
                    Text(examHint).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold()).accessibilityHidden(true)
            }.multilineTextAlignment(.leading).paperCard()
        }.buttonStyle(.plain)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 14) {
            if history.missed > 0 || !history.bookmarks.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { shortcuts }.fixedSize(horizontal: true, vertical: false)
                    VStack(spacing: 10) { shortcuts }
                }.frame(maxWidth: .infinity)
            }
            DisclosureGroup {
                topics
            } label: {
                Label(es ? "Practicar por tema" : "Practice by topic", systemImage: "books.vertical")
                    .font(.headline).frame(minHeight: 44)
            }.paperCard()
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 6) {
                    modeButton(.diagnostic, "scope", es ? "10 preguntas sin reloj · Resultados al final" :
                                "10 untimed questions · Feedback at the end")
                    Divider()
                    modeButton(.mock, "timer", es ? "14 preguntas · 14 min" : "14 questions · 14 min")
                    Divider()
                    modeButton(.full, "list.clipboard", (es ? "100 preguntas · 100 min" : "100 questions · 100 min") +
                               (limited ? " · Pro" : ""))
                }.padding(.top, 8)
            } label: {
                Label(es ? "Diagnóstico y simulacros" : "Diagnostic and mocks", systemImage: "timer")
                    .font(.headline).frame(minHeight: 44)
            }.paperCard()
        }
    }

    @ViewBuilder private var shortcuts: some View {
        if history.missed > 0 {
            shortcut(.review, "arrow.counterclockwise", history.missed, es ? "Errores" : "Missed")
        }
        if !history.bookmarks.isEmpty {
            shortcut(.saved, "bookmark", history.bookmarks.count, es ? "Guardadas" : "Saved")
        }
    }

    private var topics: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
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
        }.padding(.top, 12)
    }

    private func topicButton(_ index: Int, _ topic: String) -> some View {
        let cards = bank.questions.filter { $0.topic == topic }
        let seen = cards.filter { history.latest[$0.id] != nil }.count
        let correct = cards.filter { history.latest[$0.id] == true }.count
        let total = full.questions.filter { $0.topic == topic }.count
        let amount = cards.count == total ? (es ? "\(total) preguntas" : "\(total) questions") :
            (es ? "\(cards.count) de \(total) gratis" : "\(cards.count) of \(total) free")
        return Button { history.start(.practice, in: bank, topic: topic) } label: {
            HStack(spacing: 12) {
                Image(systemName: icons[index]).frame(width: 24).foregroundStyle(Palette.teal)
                VStack(alignment: .leading, spacing: 5) {
                    Text(cards.first?.topic(es) ?? topic).font(.subheadline.bold())
                    Text("\(weights[index])% · \(amount)")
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
        Button {
            if mode == .full && limited {
                pitch = ProCatalog.mock(es)
                paywall = true
            }
            else if mode.timed { requested = mode }
            else { history.start(mode, in: bank) }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(Palette.teal)
                Text(mode.title(es)).font(.headline)
                Text(note).font(.caption).foregroundStyle(.secondary)
            }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func shortcut(_ mode: StudyMode, _ icon: String, _ count: Int, _ label: String) -> some View {
        Button { history.start(mode, in: bank) } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                Text(label)
                Text("\(count)").monospacedDigit()
            }.font(.subheadline.bold()).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 44)
                .background(.white, in: Capsule())
        }.disabled(count == 0)
    }
}

struct NextStudyAction: View {
    let next: NextStudySet
    @Binding var history: StudyHistory
    let bank: StudyBank
    let es: Bool

    private var title: String {
        switch next.reason {
        case .calendar: return es ? "Tu plan de hoy" : "Today’s exam plan"
        case .due: return es ? "Es hora de repasar" : "Due for review"
        case .focus: return es ? "Refuerza lo que fallaste" : "Practice what you missed"
        case .discover: return es ? "Preguntas nuevas" : "New questions"
        case .mixed: return es ? "Práctica mixta" : "Mixed practice"
        }
    }

    private var detail: String {
        switch next.reason {
        case .calendar:
            return es ? "Esta ronda sigue el ritmo que marcaste para el examen." :
                "This set follows the pace for your exam date."
        case .due:
            return es ? "Vuelve a responder preguntas que acertaste en sesiones anteriores." :
                "Revisit questions you answered correctly in earlier rounds."
        case .focus:
            let names = bank.topics.compactMap { topic in
                next.queue.compactMap { bank.byID[$0] }.first { $0.topic == topic }?.topic(es)
            }
            let topics = names.joined(separator: " · ")
            if next.queue.contains(where: { history.latest[$0] == nil }) {
                return es ? "\(topics). Practica con ejemplos nuevos y luego repite los errores." :
                    "\(topics). Try fresh examples, then retry your misses."
            }
            return topics
        case .discover:
            let topics = next.queue.compactMap { bank.byID[$0]?.topic(es) }
            if topics.count <= 4 { return topics.joined(separator: " · ") }
            return es ? "Una pregunta nueva por tema, con explicación inmediata." :
                "One new question per topic with instant explanations."
        case .mixed:
            return es ? "Combina los siete temas en una ronda sin reloj." :
                "Mix all seven topics in one untimed round."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(.title2, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text(detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Button {
                guard history.current?.complete != false, !next.queue.isEmpty else { return }
                history.current = Round(mode: next.mode, queue: next.queue)
            } label: {
                HStack {
                    Text(es ? "Practicar · \(next.queue.count)" : "Practice · \(next.queue.count)")
                    Image(systemName: "arrow.right").accessibilityHidden(true)
                }
            }.buttonStyle(StudyButton(bright: true))
        }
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
