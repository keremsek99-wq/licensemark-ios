import SwiftUI
import Combine

@main
@MainActor
struct LicenseMarkApp: App {
    @AppStorage("licenseMark.es") private var es = Locale.current.language.languageCode?.identifier == "es"

    var body: some Scene {
        WindowGroup {
            ProHost {
                if let bank = StudyBank.bundled {
                    #if DEBUG && targetEnvironment(simulator)
                    if ProcessInfo.processInfo.arguments.contains("--preview-return") {
                        ReviewPreview(bank: bank)
                    } else if ProcessInfo.processInfo.arguments.contains("--preview-limit") {
                        LimitPreview(bank: bank)
                    } else {
                        StudyRoot(bank: bank)
                    }
                    #else
                    StudyRoot(bank: bank)
                    #endif
                } else {
                    ContentUnavailableView(es ? "Preguntas no disponibles" : "Questions unavailable",
                                           systemImage: "book.closed",
                                           description: Text(es ? "No se pudo abrir el material de estudio." :
                                                                "The study pack could not be opened."))
                }
            }
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
/// Standalone snapshot of a completed set. No user defaults or progress writes.
private struct ReviewPreview: View {
    let bank: StudyBank
    @State private var history: StudyHistory
    @State private var es = false

    init(bank: StudyBank) {
        self.bank = bank
        var sample = StudyHistory()
        sample.latest = [1: false, 5: false, 17: false]
        let ids = [1, 2, 5, 6, 17, 18, 19].filter { bank.byID[$0] != nil }
        sample.current = Round(mode: .practice, queue: ids)
        for id in ids {
            guard let answer = bank.byID[id]?.answer else { continue }
            sample.choose(id == 5 || id == 18 ? (answer + 1) % 4 : answer, in: bank)
            sample.advance(in: bank)
        }
        _history = State(initialValue: sample)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(es ? "Resultados · Ejemplo" : "Results · Sample").font(.headline)
                Spacer()
                Picker("Language", selection: $es) {
                    Text("EN").tag(false)
                    Text("ES").tag(true)
                }.pickerStyle(.segmented).frame(width: 94)
            }.padding(.horizontal, 18).frame(minHeight: 56)
            ScrollView {
                if let round = history.current, round.complete {
                    ResultPanel(bank: bank, es: es, round: round, history: $history,
                                next: NextStudySet(bank: bank, history: history, revision: RevisionPlan(), today: 1))
                        .padding(.horizontal, 18)
                } else if let round = history.current {
                    QuestionPanel(bank: bank, es: es, round: round, history: $history)
                        .padding(.horizontal, 18)
                } else {
                    Button(es ? "Últimos resultados" : "Last results") { history.reopenLastResult() }
                }
            }.id(history.current?.index)
        }
        .background(Palette.paper.ignoresSafeArea()).foregroundStyle(Palette.ink)
        .tint(Palette.teal).preferredColorScheme(.light)
    }
}

/// The study screen a free user sees after a few rounds. Memory only.
private struct LimitPreview: View {
    let bank: StudyBank
    @State private var history: StudyHistory

    init(bank: StudyBank) {
        self.bank = bank
        var seen = StudyHistory()
        for question in bank.sample().questions { seen.latest[question.id] = question.id % 5 != 0 }
        _history = State(initialValue: seen)
    }

    var body: some View {
        let free = bank.sample()
        ScrollView {
            StudyHome(bank: free, full: bank, history: $history, plan: RevisionPlan(), day: 1, es: false,
                      next: NextStudySet(bank: free, history: history, revision: RevisionPlan(), today: 1),
                      reset: {}, sources: {}).padding(18)
        }
        .background(Palette.paper.ignoresSafeArea()).foregroundStyle(Palette.ink)
        .tint(Palette.teal).preferredColorScheme(.light)
    }
}
#endif

enum Palette {
    static let ink = Color(red: 0.071, green: 0.176, blue: 0.188)
    static let paper = Color(red: 0.957, green: 0.957, blue: 0.929)
    static let teal = Color(red: 0.071, green: 0.408, blue: 0.373)
    static let leaf = Color(red: 0.831, green: 0.953, blue: 0.553)
    static let rust = Color(red: 0.714, green: 0.310, blue: 0.247)
}

extension View {
    func paperCard(_ color: Color = .white) -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct StudyButton: ButtonStyle {
    var bright = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundStyle(bright ? Palette.ink : .white)
            .background(bright ? Palette.leaf : Palette.teal, in: Capsule())
            .opacity(configuration.isPressed ? 0.68 : 1)
    }
}

struct StudyRoot: View {
    let bank: StudyBank
    private let free: StudyBank
    @State private var history: StudyHistory
    @State private var starter: Round
    @State private var plan = RevisionPlan.load()
    @State private var day = RevisionPlan.day()
    @AppStorage("licenseMark.es") private var es = Locale.current.language.languageCode?.identifier == "es"
    @AppStorage(ExamPlan.storageKey) private var examDay = 0
    @EnvironmentObject private var store: ProAccess
    @Environment(\.scenePhase) private var scene
    @State private var discard = false
    @State private var reset = false
    @State private var info = false
    @State private var math = false
    @State private var calculator = PocketMath()
    @State private var offerReady = false

    init(bank: StudyBank) {
        self.bank = bank
        free = bank.sample()
        _history = State(initialValue: StudyHistory.load(in: bank))
        _starter = State(initialValue: Round(mode: .warmup, queue: bank.selection(.warmup, latest: [:])))
    }

    // New rounds draw from the pool. Answers, results and restored rounds always
    // use the whole bank, so a change in access never breaks a round in progress.
    private var pool: StudyBank { store.rights.unlocked ? bank : free }

    private var next: NextStudySet {
        NextStudySet(bank: pool, history: history, revision: plan, today: day,
                     examDay: store.rights.unlocked ? examDay : nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            header.proFirstOffer(ready: $offerReady, spanish: es, pitch: ProCatalog.firstRound(es))
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    if let round = history.current {
                        if round.complete {
                            ResultPanel(bank: bank, es: es, round: round, history: $history, next: next)
                        } else {
                            QuestionPanel(bank: bank, es: es, round: round, history: $history)
                        }
                    } else {
                        if history.latest.isEmpty && next.reason != .calendar {
                            QuestionPanel(bank: bank, es: es, round: starter, history: $history)
                        }
                        StudyHome(bank: pool, full: bank, history: $history, plan: plan, day: day, es: es, next: next,
                                  reset: { reset = true }, sources: { info = true })
                    }
                }.padding(.horizontal, 18).padding(.bottom, 28).padding(.top, 8)
            }.id(scrollKey)
        }
        .background(Palette.paper.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        .tint(Palette.teal)
        .preferredColorScheme(.light)
        .environment(\.locale, Locale(identifier: es ? "es_US" : "en_US"))
        .onChange(of: history, initial: true) { previous, state in
            if let round = state.current, round.complete {
                math = false
                discard = false
                plan.record(round, in: bank)
                plan.save()
                if round.justFinished(after: previous.current) {
                    ReviewMilestone.record()
                }
            } else if state.current == nil, state.latest.isEmpty,
                      previous.current != nil || !previous.latest.isEmpty {
                starter = Round(mode: .warmup, queue: bank.selection(.warmup, latest: [:]))
            }
            state.save()
            // Offer Pro on the way home from a finished round, never over a question.
            if state.current != nil {
                offerReady = false
            } else if previous.current?.complete == true, !state.latest.isEmpty {
                offerReady = true
            }
            day = RevisionPlan.day()
        }
        .onChange(of: history.current?.id) { _, _ in
            // Moving to results keeps the round ID. Leaving or replacing it cancels the prompt.
            ReviewMilestone.cancel.send(())
            calculator = PocketMath()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            day = RevisionPlan.day()
        }
        .onChange(of: scene) { _, phase in
            if phase == .active { history.expire(in: bank); day = RevisionPlan.day() }
            else { history.save(); plan.save() }
        }
        .task(id: history.current?.deadline) {
            guard let end = history.current?.deadline, history.current?.complete == false else { return }
            while !Task.isCancelled && history.current?.complete == false {
                if end <= Date() { history.expire(in: bank); return }
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            }
        }
        .confirmationDialog(es ? "¿Descartar esta ronda?" : "Discard this round?",
                            isPresented: $discard, titleVisibility: .visible) {
            Button(es ? "Descartar" : "Discard round", role: .destructive) {
                history.expire(in: bank)
                if history.current?.complete == false { history.current = nil }
            }
            Button(es ? "Continuar" : "Keep studying", role: .cancel) {}
        } message: {
            Text(es ? "Se conservarán las rondas terminadas y las preguntas guardadas." :
                    "Completed rounds and bookmarks will stay on this device.")
        }
        .confirmationDialog(es ? "¿Borrar el progreso y las preguntas guardadas?" : "Erase progress and bookmarks?",
                            isPresented: $reset, titleVisibility: .visible) {
            Button(es ? "Borrar todo" : "Erase progress", role: .destructive) {
                history = StudyHistory()
                plan = RevisionPlan()
                plan.save()
                UserDefaults.standard.removeObject(forKey: ExamPlan.storageKey)
            }
            Button(es ? "Cancelar" : "Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $info) { StudyReferences(bank: bank, es: es) }
        .sheet(isPresented: $math) { MathSheet(calculator: $calculator, es: es) }
    }

    private var scrollKey: String {
        guard let round = history.current else { return "home" }
        let feedback = round.mode == .warmup && round.answers[round.queue[round.index]] != nil
        return "\(round.id)-\(round.index)-\(round.complete)-\(feedback)"
    }

    private var header: some View {
        HStack(spacing: 7) {
            if let round = history.current {
                Button {
                    if round.complete { history.current = nil } else { discard = true }
                } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                }.accessibilityLabel(es ? "Cerrar" : "Close")
                if let deadline = round.deadline, !round.complete {
                    Text(deadline, style: .timer)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(Palette.rust).fixedSize()
                } else {
                    Text(round.complete ? (es ? "Resultados" : "Results") : round.mode.title(es))
                        .font(.headline).lineLimit(1).minimumScaleFactor(0.65)
                }
                Spacer(minLength: 0)
                if !round.complete {
                    Button { math = true } label: {
                        Image(systemName: "plus.forwardslash.minus").frame(width: 44, height: 44)
                    }.accessibilityLabel(es ? "Calculadora" : "Calculator")
                }
            } else {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.teal).font(.title2)
                Text("LicenseMark").font(.title3.bold()).tracking(-0.7).minimumScaleFactor(0.75).lineLimit(1)
                Button { info = true } label: {
                    Image(systemName: "info.circle").frame(width: 44, height: 44)
                }.accessibilityLabel(es ? "Fuentes" : "Sources")
                Spacer(minLength: 0)
            }
            Picker(es ? "Idioma" : "Language", selection: $es) {
                Text("EN").tag(false)
                Text("ES").tag(true)
            }.pickerStyle(.segmented).frame(width: 94)
        }.padding(.horizontal, 16).padding(.vertical, 6)
    }
}
