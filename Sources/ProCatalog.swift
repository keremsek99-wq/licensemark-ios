import SwiftUI

enum ProCatalog {
    static let app = "LicenseMark"
    static let id = "com.keremsekerci.licensemark.pro"
    static let symbol = "calendar.badge.clock"
    static let title = "Full exam prep"
    static let headline = "Prepare for the whole exam."
    static let lead = "Unlock every question, the 100-question mock and a daily plan for your date."
    static let points = ["All 150 questions in English and Spanish.", "The 100-question timed mock, weighted like the CSLB guide.", "A daily target built from your exam date and misses."]
    static let nextStep = "Set your exam date in Exam plan, or start the 100-question mock."
    static let free = "40 questions across all seven topics, the diagnostic and the mini mock."
    static let data = "Study history, bookmarks and your planned date are stored on your device. Use Erase my progress on the home screen to reset study history and your exam plan."
    static let spanishPoints = ["Las 150 preguntas en inglés y español.", "El simulacro de 100 preguntas con los pesos de la guía de la CSLB.", "Una meta diaria según tu fecha y tus errores."]
    static let spanishTitle = "Preparación completa"
    static let spanishHeadline = "Prepárate para todo el examen."
    static let spanishLead = "Desbloquea todas las preguntas, el simulacro de 100 y un plan diario según tu fecha."
    static let spanishNextStep = "Elige tu fecha en el Plan de examen o empieza el simulacro de 100."
    static let spanishFree = "40 preguntas de los siete temas, el diagnóstico y el simulacro breve."
    static let spanishData = "El progreso, los errores, los marcadores y tu fecha de examen se guardan en este dispositivo. Puedes borrar el progreso desde Inicio."
    static let privacyURL = "https://keremsek99-wq.github.io/privacy/licensemark.html"
    static let ink = Palette.ink

    static func firstRound(_ es: Bool) -> ProPitch {
        es ? ProPitch(headline: "Terminaste tu primera ronda.",
                      lead: "Sigue gratis con 40 preguntas. Pro abre las 150, el simulacro de 100 y un plan para tu fecha.") :
            ProPitch(headline: "First round done.",
                     lead: "Keep going free with 40 questions. Pro opens all 150, the 100-question mock and a plan for your date.")
    }

    static func pace(_ count: Int, days: Int, _ es: Bool) -> ProPitch {
        let when = es ? (days == 1 ? "Falta 1 día." : "Faltan \(days) días.") : (days == 1 ? "1 day left." : "\(days) days left.")
        return es ? ProPitch(headline: "\(count) preguntas al día.",
                             lead: when + " Pro abre las 150 preguntas, el simulacro de 100 y tu plan diario.") :
            ProPitch(headline: "\(count) questions a day.",
                     lead: when + " Pro opens all 150 questions, the 100-question mock and your daily plan.")
    }

    static func mock(_ es: Bool) -> ProPitch {
        es ? ProPitch(headline: "Haz el simulacro completo.",
                      lead: "100 preguntas en 100 minutos, con los pesos de la guía de la CSLB.") :
            ProPitch(headline: "Take the full mock.",
                     lead: "100 questions in 100 minutes, weighted like the CSLB guide.")
    }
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
        let count = (150 + days - 1) / days
        VStack(alignment: .leading, spacing: 8) {
            ExampleLabel(caption: es ? "Ejemplo · 150 preguntas" : "Sample · 150 questions")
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
