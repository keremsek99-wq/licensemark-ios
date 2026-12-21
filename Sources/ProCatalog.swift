import SwiftUI

enum ProCatalog {
    static let app = "LicenseMark"
    static let id = "com.keremsekerci.licensemark.pro"
    static let symbol = "calendar.badge.clock"
    static let title = "Exam plan"
    static let headline = "What should I study today?"
    static let lead = "Turn your exam date into a daily practice target."
    static let points = ["Choose your date and get a daily target.","Spend more time on topics you missed.","Start a focused set of up to 10 questions."]
    static let nextStep = "Open Exam plan from the study screen to set your exam date."
    static let free = "All 140 questions, timed tests, saved items and mistake review."
    static let data = "Study history, bookmarks and your planned date are stored on your device. Use Erase my progress on the home screen to reset study history and your exam plan."
    static let spanishPoints = ["Elige la fecha y descubre tu meta diaria.", "Refuerza los temas con más errores.", "Resuelve series de hasta diez preguntas."]
    static let ink = Palette.ink
    static let accent = Palette.leaf
}

private struct ExampleLabel: View {
    let caption: String
    var body: some View {
        Text(caption.uppercased()).font(.caption.bold()).tracking(0.6)
            .foregroundStyle(.white.opacity(0.86)).fixedSize(horizontal: false, vertical: true)
    }
}

private struct ExampleToggle: View {
    let label: String
    let change: () -> Void
    var body: some View {
        Button(action: change) {
            Label(label, systemImage: "arrow.left.arrow.right")
                .font(.subheadline.bold()).padding(.horizontal, 13).frame(minHeight: 44)
                .foregroundStyle(ProCatalog.ink).background(Color.white, in: Capsule())
        }.buttonStyle(.plain)
    }
}

struct ProExample: View {
    let es: Bool
    @State private var soon = false
    var body: some View {
        let days = soon ? 7 : 14
        let count = 140 / days
        VStack(alignment: .leading, spacing: 8) {
            ExampleLabel(caption: es ? "Ejemplo · 140 preguntas" : "Sample · 140 questions")
            Text(es ? "Examen en \(days) días" : "Exam in \(days) days").font(.subheadline)
            Text(es ? "\(count) preguntas al día" : "\(count) questions a day")
                .font(.title2.bold()).monospacedDigit()
            HStack(spacing: 4) {
                ForEach(0..<days, id: \.self) { i in
                    Capsule().fill(i == 0 ? ProCatalog.accent : Color.white.opacity(0.4))
                        .frame(height: 8)
                }
            }.accessibilityHidden(true)
            let n = soon ? 14 : 7
            ExampleToggle(label: es ? "Probar con \(n) días" : "Try a \(n)-day schedule") { soon.toggle() }
        }
    }
}
