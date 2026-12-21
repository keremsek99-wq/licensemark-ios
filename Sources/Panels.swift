import SwiftUI

struct QuestionPanel: View {
    let bank: StudyBank
    let es: Bool
    let round: Round
    @Binding var history: StudyHistory
    @State private var selected: Int?
    @State private var grid = false

    private var questionID: Int { round.queue[round.index] }
    private var finalItem: Bool { round.index == round.queue.count - 1 }
    private var flagged: Bool { round.flags.contains(questionID) }

    var body: some View {
        if let item = bank.byID[questionID] {
            if round.mode == .warmup {
                warmup(item)
            } else {
                regularQuestion(item)
            }
        }
    }

    private func warmup(_ item: Question) -> some View {
        let answered = round.answers[item.id] != nil
        let step = "\(round.index + 1) / \(round.queue.count)"
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text(es ? "California · Leyes y negocios" : "California · Law & Business")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Palette.leaf)
                HStack(spacing: 7) {
                    ForEach(round.queue.indices, id: \.self) { index in
                        Capsule().fill(index <= round.index ? Palette.leaf : Color.white.opacity(0.25))
                            .frame(height: 5)
                    }
                }.accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline) {
                    Text(stageTitle(item)).font(.system(.title2, design: .rounded, weight: .bold))
                    Spacer(minLength: 6)
                    Text(step).font(.subheadline.monospacedDigit().bold())
                }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                if round.index == 0 && !answered {
                    Text(es ? "Del anuncio al anticipo en tres preguntas. Toca una opción para ver la explicación." :
                            "From ad to deposit in three questions. Tap an answer to see why.")
                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }.foregroundStyle(.white).paperCard(Palette.ink)
            if let answer = round.answers[item.id] {
                AnswerNote(item: item, answer: answer, es: es, showText: true)
                Button {
                    history.advance(in: bank)
                } label: {
                    Label(nextLabel, systemImage: finalItem ? "checkmark.circle" : "arrow.right")
                }.buttonStyle(StudyButton())
                let saved = history.bookmarks.contains(item.id)
                Button { history.toggleBookmark(item.id) } label: {
                    Label(saved ? (es ? "Quitar de guardadas" : "Remove bookmark") :
                            (es ? "Guardar para después" : "Save for later"),
                          systemImage: saved ? "bookmark.fill" : "bookmark")
                        .font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44)
                }
            } else {
                Text(item.prompt(es))
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                ForEach(0..<4, id: \.self) { position in
                    option(item, position: position)
                }
            }
        }
    }

    private func stageTitle(_ item: Question) -> String {
        switch item.id {
        case 1: return es ? "Publicar el anuncio" : "Place the ad"
        case 5: return es ? "Calcular la oferta" : "Price the job"
        case 17: return es ? "Fijar el anticipo" : "Set the deposit"
        default: return item.topic(es)
        }
    }

    private var nextLabel: String {
        let next = round.index + 1
        guard round.queue.indices.contains(next), let item = bank.byID[round.queue[next]] else {
            return es ? "Ver mi siguiente paso" : "See what to practice"
        }
        return (es ? "Siguiente · " : "Next · ") + stageTitle(item)
    }

    private func regularQuestion(_ item: Question) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(item.topic(es)).font(.subheadline.bold()).foregroundStyle(Palette.teal)
                Spacer(minLength: 4)
                Text("\(round.index + 1) / \(round.queue.count)")
                    .font(.caption.monospacedDigit().bold()).fixedSize()
                if round.mode.timed {
                    Button { history.toggleFlag(in: bank) } label: {
                        Image(systemName: flagged ? "flag.fill" : "flag")
                            .foregroundStyle(flagged ? Palette.rust : Palette.teal)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(flagged ? (es ? "Quitar marca" : "Unflag question") :
                                            (es ? "Marcar para revisar" : "Flag for review"))
                }
                BookmarkControl(id: item.id, es: es, history: $history)
            }
            ProgressView(value: Double(round.answers.count), total: Double(round.queue.count))
                .tint(Palette.teal)
                .accessibilityLabel(es ? "Respondidas" : "Answered")
            Text(item.prompt(es))
                .font(.system(.title3, design: .rounded, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(0..<4, id: \.self) { position in
                option(item, position: position)
            }
            if round.mode.timed {
                timedControls
            } else if let answer = round.answers[item.id] {
                AnswerNote(item: item, answer: answer, es: es, showText: false)
                Button(finalItem ? (es ? "Ver resultados" : "See results") :
                        (es ? "Siguiente" : "Next question")) {
                    history.advance(in: bank)
                }.buttonStyle(StudyButton())
            } else {
                Button {
                    if let selected { history.choose(selected, in: bank) }
                } label: {
                    if round.mode.instant {
                        Text(es ? "Comprobar" : "Check answer")
                    } else if finalItem {
                        Text(es ? "Terminar diagnóstico" : "Finish diagnostic")
                    } else {
                        Text(es ? "Guardar y continuar" : "Submit and continue")
                    }
                }
                .buttonStyle(StudyButton()).disabled(selected == nil)
                .opacity(selected == nil ? 0.48 : 1)
                if !round.mode.instant {
                    Text(es ? "Cada respuesta es definitiva. Verás las explicaciones al terminar." :
                            "Each submitted answer is final. Explanations appear at the end.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .sheet(isPresented: $grid) {
            ExamNavigator(round: round, es: es, jump: { index in
                grid = false
                history.go(to: index, in: bank)
            }, submit: {
                grid = false
                history.submit(in: bank)
            })
        }
    }

    private var timedControls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Button {
                    history.go(to: round.index - 1, in: bank)
                } label: {
                    Image(systemName: "chevron.left").frame(width: 46, height: 46).background(.white, in: Circle())
                }
                .accessibilityLabel(es ? "Anterior" : "Previous")
                .disabled(round.index == 0)
                Button { grid = true } label: {
                    Label("\(round.answers.count)/\(round.queue.count)", systemImage: "square.grid.2x2")
                        .font(.subheadline.monospacedDigit().bold())
                        .frame(minWidth: 88, minHeight: 46)
                        .background(.white, in: Capsule())
                }
                .accessibilityLabel(es ? "Ver todas las preguntas" : "All questions")
                Button {
                    if finalItem { grid = true }
                    else { history.go(to: round.index + 1, in: bank) }
                } label: {
                    if finalItem {
                        Text(es ? "Revisar" : "Review")
                    } else if round.answers[questionID] == nil {
                        Text(es ? "Saltar" : "Skip")
                    } else {
                        Text(es ? "Siguiente" : "Next")
                    }
                }.buttonStyle(StudyButton())
            }
            if round.index == 0 {
                Text(es ? "Puedes cambiar tus respuestas hasta entregar. La bandera marca preguntas para esta ronda. El marcador guarda preguntas para practicar después." :
                        "Change your answers until submission. Flag questions for this round or bookmark them for future practice.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            SubmitExam(round: round, es: es) { history.submit(in: bank) }
        }
    }

    private func option(_ item: Question, position: Int) -> some View {
        let option = round.order(for: item.id)[position]
        let recorded = round.answers[item.id]
        let locked = recorded != nil && round.mode.instant
        let chosen = (recorded ?? selected) == option
        let positive = locked && item.answer == option
        let negative = locked && chosen && !positive
        let accent = negative ? Palette.rust : Palette.teal
        let marked = chosen || positive
        return Button {
            if round.mode == .warmup {
                history.answerWarmup(option, round: round, in: bank)
            } else if round.mode.timed { history.choose(option, in: bank) }
            else { selected = option }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 11) {
                Text(["A", "B", "C", "D"][position])
                    .font(.subheadline.bold().monospaced())
                    .foregroundStyle(marked ? Color.white : Palette.teal)
                    .frame(minWidth: 30, minHeight: 30)
                    .background(marked ? accent : Palette.paper, in: Circle())
                Text(item.choices(es)[option])
                    .font(.body.weight(chosen ? .semibold : .regular))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if marked {
                    Image(systemName: negative ? "xmark.circle.fill" :
                            (positive ? "checkmark.circle.fill" : "circle.inset.filled"))
                        .foregroundStyle(accent)
                }
            }
            .padding(13)
            .contentShape(Rectangle())
            .background(.white, in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).stroke(marked ? accent : Color.clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityValue(positive ? (es ? "Correcta" : "Correct") : negative ? (es ? "Incorrecta" : "Incorrect") : "")
    }
}

struct BookmarkControl: View {
    let id: Int
    let es: Bool
    @Binding var history: StudyHistory

    var body: some View {
        let active = history.bookmarks.contains(id)
        Button { history.toggleBookmark(id) } label: {
            Image(systemName: active ? "bookmark.fill" : "bookmark")
                .foregroundStyle(Palette.teal)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(active ? (es ? "Quitar de guardadas" : "Remove bookmark") :
                                (es ? "Guardar pregunta" : "Bookmark question"))
    }
}

private struct SubmitExam: View {
    let round: Round
    let es: Bool
    let submit: () -> Void
    @State private var confirming = false

    var body: some View {
        Button(es ? "Entregar simulacro" : "Submit mock") { confirming = true }
            .font(.subheadline.bold()).frame(minHeight: 44)
            .confirmationDialog(es ? "¿Entregar ahora?" : "Submit now?", isPresented: $confirming,
                                titleVisibility: .visible) {
                Button(es ? "Entregar" : "Submit", action: submit)
                Button(es ? "Seguir revisando" : "Keep reviewing", role: .cancel) {}
            } message: {
                Text(es ? "Sin responder \(round.omitted) · Marcadas \(round.flags.count). Las preguntas sin respuesta no suman puntos." :
                        "\(round.omitted) unanswered · \(round.flags.count) flagged. Unanswered questions earn no points.")
            }
    }
}

private struct ExamNavigator: View {
    let round: Round
    let es: Bool
    let jump: (Int) -> Void
    let submit: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var filter = 0

    private var indices: [Int] {
        round.queue.indices.filter { i in
            let id = round.queue[i]
            return filter == 0 || (filter == 1 && round.answers[id] == nil) ||
                (filter == 2 && round.flags.contains(id))
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                HStack {
                    Text(es ? "Respondidas \(round.answers.count)/\(round.queue.count)" :
                            "Answered \(round.answers.count)/\(round.queue.count)")
                    Spacer()
                    if let deadline = round.deadline {
                        Text(deadline, style: .timer).monospacedDigit().foregroundStyle(Palette.rust)
                    }
                }.font(.headline)
                Picker(es ? "Filtro" : "Filter", selection: $filter) {
                    Text(es ? "Todas" : "All").tag(0)
                    Text(es ? "En blanco \(round.omitted)" : "Blank \(round.omitted)").tag(1)
                    Text(es ? "Marcadas \(round.flags.count)" : "Flagged \(round.flags.count)").tag(2)
                }.pickerStyle(.segmented)
                ScrollView {
                    if indices.isEmpty {
                        Text(es ? "No hay preguntas en esta lista." : "No questions in this list.")
                            .foregroundStyle(.secondary).padding()
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 51), spacing: 9)], spacing: 9) {
                            ForEach(indices, id: \.self) { i in cell(i) }
                        }.padding(3)
                    }
                }
                SubmitExam(round: round, es: es, submit: submit)
            }
            .padding()
            .background(Palette.paper)
            .navigationTitle(es ? "Preguntas" : "Questions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(es ? "Volver" : "Back") { dismiss() }
                }
            }
        }
        .tint(Palette.teal)
    }

    private func cell(_ i: Int) -> some View {
        let id = round.queue[i]
        let answered = round.answers[id] != nil
        let flagged = round.flags.contains(id)
        let info = answered ? (es ? "Respondida" : "Answered") : (es ? "En blanco" : "Blank")
        return Button { jump(i) } label: {
            VStack(spacing: 3) {
                Text(String(i + 1)).font(.body.monospacedDigit().bold())
                HStack(spacing: 3) {
                    Image(systemName: answered ? "checkmark" : "circle")
                    if flagged { Image(systemName: "flag.fill").foregroundStyle(Palette.rust) }
                }.font(.caption2)
            }
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity, minHeight: 53)
            .background(answered ? Palette.leaf : Color.white, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(round.index == i ? Palette.teal : Color.clear, lineWidth: 2))
        }
        .accessibilityLabel("\(i + 1), \(info)" + (flagged ? (es ? ", marcada" : ", flagged") : ""))
    }
}
