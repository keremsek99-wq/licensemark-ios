import SwiftUI
import Combine

struct ExamPlanSheet: View {
    let bank: StudyBank
    let history: StudyHistory
    let revision: RevisionPlan
    let es: Bool
    let start: ([Int]) -> Void
    @AppStorage(ExamPlan.storageKey) private var savedDay = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @State private var anchor = Date()

    private var calendar: Calendar { Calendar(identifier: .gregorian) }
    private var today: Int { RevisionPlan.day(anchor) }
    private var hasDate: Bool { savedDay >= today && savedDay <= today + 366 }
    private var goal: Int { hasDate ? savedDay : today + 14 }
    private func offset(_ n: Int) -> Date {
        calendar.date(byAdding: .day, value: n, to: calendar.startOfDay(for: anchor)) ?? anchor
    }
    private var selection: Binding<Date> {
        Binding(get: { offset(goal - today) }, set: { savedDay = RevisionPlan.day($0) })
    }

    var body: some View {
        let plan = ExamPlan(bank: bank, history: history, revision: revision, today: today, until: goal)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    dateControl
                    pace(plan)
                    if !plan.queue.isEmpty {
                        nextSet(plan)
                        priorities(plan)
                    } else {
                        Label(es ? "Todo al día. Vuelve cuando toque repasar." :
                                "All caught up. Come back when a review is due.", systemImage: "checkmark.circle")
                            .paperCard()
                    }
                    Text(es ? "Este plan organiza tu práctica. No predice el resultado del examen." :
                            "This plan schedules practice. It does not predict your exam result.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.padding(18)
            }
            .background(Palette.paper.ignoresSafeArea())
            .foregroundStyle(Palette.ink)
            .navigationTitle(es ? "Plan de examen" : "Exam plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(es ? "Cerrar" : "Close") { dismiss() }
                }
            }
        }
        .environment(\.locale, Locale(identifier: es ? "es_US" : "en_US"))
        .onChange(of: scene) { _, phase in if phase == .active { anchor = Date() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in anchor = Date() }
    }

    private var dateControl: some View {
        VStack(alignment: .leading, spacing: 9) {
            DatePicker(es ? "Fecha del examen" : "Exam date", selection: selection,
                       in: offset(0)...offset(366), displayedComponents: .date)
                .datePickerStyle(.compact).font(.headline)
            if !hasDate {
                if savedDay > 0 && savedDay < today {
                    Text(es ? "La última fecha ya pasó." : "Your previous exam date has passed.")
                        .font(.footnote).foregroundStyle(Palette.rust)
                }
                Text(es ? "Sugerimos dos semanas. Ajusta la fecha o empieza para guardar esta propuesta." :
                        "We suggest two weeks. Change the date or start a set to save this one.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Button(es ? "Borrar fecha" : "Clear date") { savedDay = 0 }.font(.subheadline)
            }
        }.paperCard()
    }

    private func countdown(_ days: Int) -> String {
        if days == 0 { return es ? "Examen hoy" : "Exam today" }
        if days == 1 { return es ? "Examen mañana" : "Exam tomorrow" }
        return es ? "Faltan \(days) días" : "\(days) days left"
    }

    private func pace(_ plan: ExamPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(countdown(plan.daysLeft)).font(.headline).foregroundStyle(Palette.leaf)
            if plan.target > 0 {
                Text(es ? "Hoy · \(min(plan.todayCount, plan.target)) de \(plan.target)" :
                        "Today · \(min(plan.todayCount, plan.target)) of \(plan.target)")
                    .font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
                ProgressView(value: Double(min(plan.todayCount, plan.target)), total: Double(plan.target)).tint(Palette.leaf)
            }
            if plan.todayCount > plan.target {
                Text(es ? "Preguntas extra · \(plan.todayCount - plan.target)" :
                        "Extra questions · \(plan.todayCount - plan.target)").font(.subheadline.bold())
            } else if plan.target - plan.todayCount > 10 {
                let left = (plan.target - plan.todayCount + 9) / 10
                Text(es ? "Quedan \(left) rondas de hasta 10 preguntas." :
                        "\(left) sets left, up to 10 questions each.").font(.subheadline.bold())
            }
            Text(es ? "\(plan.pendingCount) pendientes. El ritmo diario se ajusta a tu fecha. Solo cuentan respuestas distintas en rondas terminadas." :
                    "\(plan.pendingCount) open items. Your pace adjusts to the date. Only distinct questions answered in finished rounds count.")
                .font(.footnote).foregroundStyle(.white.opacity(0.9))
        }.foregroundStyle(.white).paperCard(Palette.ink)
    }

    private func nextSet(_ plan: ExamPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(plan.met ? (es ? "Meta cumplida · Extra" : "Goal met · Extra practice") :
                    (es ? "Siguiente ronda" : "Next set")).font(.headline)
            Text(es ? "\(plan.errors) errores · \(plan.reviews) repasos · \(plan.newItems) nuevas" :
                    "\(plan.errors) missed · \(plan.reviews) due · \(plan.newItems) new").font(.subheadline)
            Button {
                let now = Date()
                guard RevisionPlan.day(now) == today else { anchor = now; return }
                savedDay = goal
                start(plan.queue)
            } label: {
                Text(es ? "Practicar · \(plan.queue.count)" : "Practice · \(plan.queue.count)")
            }.buttonStyle(StudyButton())
            Text(es ? "Sin reloj. La siguiente ronda se adaptará a tus respuestas." :
                    "No timer. The next set adapts to your answers.").font(.footnote).foregroundStyle(.secondary)
        }.paperCard()
    }

    private func priorities(_ plan: ExamPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(es ? "Orden de prioridad" : "Topic priority").font(.headline)
            Text(es ? "Usamos el peso del tema y tus últimos errores. Los temas sin datos reciben una prioridad inicial media según su peso." :
                    "We balance topic weights with your latest misses. Untested topics start with a neutral error rate.")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(plan.topics) { topic in
                let count = plan.queue.filter { topic.pending.contains($0) }.count
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(es ? topic.spanish : topic.id).font(.subheadline.bold())
                        Text(detail(topic)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    if count > 0 {
                        Text(es ? "\(count) ahora" : "\(count) in set")
                            .font(.caption.bold()).padding(7).background(Palette.leaf, in: Capsule())
                    }
                }
            }
        }.paperCard()
    }

    private func detail(_ topic: ExamPlan.Focus) -> String {
        let label = topic.seen == 0 ? (es ? "Sin datos" : "Not tried") :
            (es ? "\(topic.missed) fallos de \(topic.seen)" : "\(topic.missed) missed of \(topic.seen)")
        return "\(topic.weight)% · \(label)"
    }
}
