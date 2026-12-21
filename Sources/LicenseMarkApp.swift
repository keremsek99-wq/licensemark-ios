import SwiftUI

@main
@MainActor
struct LicenseMarkApp: App {
    var body: some Scene {
        WindowGroup {
            ProHost {
                if let bank = StudyBank.bundled {
                    StudyRoot(bank: bank)
                } else {
                    ContentUnavailableView("Questions unavailable", systemImage: "book.closed",
                                           description: Text("The study pack could not be opened."))
                }
            }
        }
    }
}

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
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundStyle(bright ? Palette.ink : .white)
            .background(bright ? Palette.leaf : Palette.teal, in: Capsule())
            .opacity(configuration.isPressed ? 0.68 : 1)
    }
}

struct StudyRoot: View {
    let bank: StudyBank
    @State private var history = StudyHistory.load(in: StudyBank.bundled)
    @State private var plan = RevisionPlan.load()
    @State private var day = RevisionPlan.day()
    @AppStorage("licenseMark.es") private var es = false
    @Environment(\.scenePhase) private var scene
    @State private var discard = false
    @State private var reset = false
    @State private var info = false
    @State private var math = false
    @State private var calculator = PocketMath()

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    if let round = history.current {
                        if round.complete {
                            ResultPanel(bank: bank, es: es, round: round, history: $history)
                        } else {
                            QuestionPanel(bank: bank, es: es, round: round, history: $history)
                        }
                    } else {
                        StudyHome(bank: bank, history: $history, plan: plan, day: day, es: es,
                                  reset: { reset = true }, sources: { info = true })
                    }
                }.padding(.horizontal, 18).padding(.bottom, 28).padding(.top, 8)
            }.id(scrollKey)
        }
        .background(Palette.paper.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        .tint(Palette.teal)
        .preferredColorScheme(.light)
        .onChange(of: history, initial: true) { _, state in
            if let round = state.current, round.complete {
                math = false
                discard = false
                plan.record(round, in: bank)
                plan.save()
            }
            state.save()
            day = RevisionPlan.day()
        }
        .onChange(of: history.current?.id) { _, _ in calculator = PocketMath() }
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
        return "\(round.id)-\(round.index)-\(round.complete)"
    }

    private var header: some View {
        HStack(spacing: 7) {
            if let round = history.current {
                Button {
                    if round.complete { history.current = nil } else { discard = true }
                } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 34, height: 44)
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
                        Image(systemName: "plus.forwardslash.minus").frame(width: 42, height: 44)
                    }.accessibilityLabel(es ? "Calculadora" : "Calculator")
                }
            } else {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.teal).font(.title2)
                Text("LicenseMark").font(.title3.bold()).tracking(-0.7).minimumScaleFactor(0.75).lineLimit(1)
                Button { info = true } label: {
                    Image(systemName: "info.circle").frame(width: 34, height: 44)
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
