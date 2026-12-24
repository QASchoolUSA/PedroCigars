import SwiftUI

struct CHCHomeScreen: View {
    @ObservedObject var store: CHCNotebookStore
    var onFindPairing: () -> Void
    var onBrowseArchive: () -> Void
    var onNewEvaluation: () -> Void

    private var english: Bool { store.isEnglish }
    private var archiveCount: Int { CigarPairingService.shared.archiveRecords.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            hero
            stats
            philosophy
            journalPreview
            archiveTeaser
        }
    }

    private var hero: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text("CHC · SINCE 1991")
                    .font(HumidorFont.body(13, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(CHCTheme.gold)
                (
                    Text("The Art of Pairing ")
                        .foregroundStyle(CHCTheme.text)
                    + Text("2.0")
                        .foregroundStyle(CHCTheme.gold)
                )
                .font(HumidorFont.display(35, weight: .regular))
                Text(CHCCopy.t(
                    "No se trata de intensidad — se trata de armonía. Tu colección, tus experiencias y el equilibrio entre dos perfiles.",
                    "It is not about intensity — it is about harmony. Your collection, your experiences, and the balance between two profiles.",
                    english: english
                ))
                .font(HumidorFont.body(15))
                .foregroundStyle(Color(hex: 0xDED7C5))
                .fixedSize(horizontal: false, vertical: true)
                CHCButton(
                    title: CHCCopy.t("Buscar un maridaje", "Find a pairing", english: english),
                    kind: .primary,
                    action: onFindPairing
                )
            }
            Image("CHCLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 78, height: 78)
                .accessibilityHidden(true)
        }
        .padding(23)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RadialGradient(
                colors: [CHCTheme.heroStart, CHCTheme.heroMid, CHCTheme.heroEnd],
                center: .trailing,
                startRadius: 10,
                endRadius: 280
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(CHCTheme.heroLine, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var stats: some View {
        let confirmed = store.notebook.journal.filter(\.verified).count
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            stat(store.notebook.cigars.filter(\.active).count, CHCCopy.t("Referencias en humidor", "Humidor references", english: english))
            stat(store.notebook.drinks.filter(\.active).count, CHCCopy.t("Referencias en bar", "Bar references", english: english))
            stat(archiveCount, CHCCopy.t("Fichas originales", "Original records", english: english))
            stat(confirmed, CHCCopy.t("Experiencias confirmadas", "Confirmed experiences", english: english))
        }
    }

    private func stat(_ value: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(value)")
                .font(HumidorFont.display(30, weight: .regular))
                .foregroundStyle(CHCTheme.gold)
            Text(label)
                .font(HumidorFont.body(14))
                .foregroundStyle(CHCTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CHCTheme.panel)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(CHCTheme.line, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var philosophy: some View {
        CHCPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text(CHCCopy.t("Filosofía CHC", "CHC philosophy", english: english))
                    .font(HumidorFont.display(23, weight: .regular))
                    .foregroundStyle(CHCTheme.text)
                Text(CHCCopy.t(
                    "El maridaje es balance. No intensidad contra intensidad. Estructura con estructura. Dulzor como herramienta. La vitola influye; el momento define la experiencia.",
                    "Pairing is balance. Not intensity against intensity. Structure with structure. Sweetness as a tool. Vitola matters; the moment shapes the experience.",
                    english: english
                ))
                .font(HumidorFont.body(15))
                .foregroundStyle(CHCTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
                Rectangle().fill(CHCTheme.line).frame(height: 1)
                CHCBarRow(label: CHCCopy.t("Balance", "Balance", english: english), valueText: "40%", fraction: 0.40)
                CHCBarRow(label: CHCCopy.t("Sabores", "Flavors", english: english), valueText: "30%", fraction: 0.30)
                CHCBarRow(label: CHCCopy.t("Intensidad", "Intensity", english: english), valueText: "20%", fraction: 0.20)
                CHCBarRow(label: CHCCopy.t("Final", "Finish", english: english), valueText: "10%", fraction: 0.10)
            }
        }
    }

    private var journalPreview: some View {
        CHCPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text(CHCCopy.t("Tu diario", "Your journal", english: english))
                    .font(HumidorFont.display(23, weight: .regular))
                    .foregroundStyle(CHCTheme.text)
                if store.notebook.journal.isEmpty {
                    Text(CHCCopy.t(
                        "Registra una experiencia real y conserva también los maridajes que no funcionaron.",
                        "Record a real experience, including pairings that did not work.",
                        english: english
                    ))
                    .font(HumidorFont.body(15))
                    .foregroundStyle(CHCTheme.muted)
                } else {
                    ForEach(store.notebook.journal.prefix(3)) { entry in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(entry.cigar) + \(entry.drink)")
                                    .font(HumidorFont.body(15, weight: .semibold))
                                    .foregroundStyle(CHCTheme.text)
                                Text("\(entry.date) · \(entry.verified ? CHCCopy.t("Confirmada", "Confirmed", english: english) : CHCCopy.t("Borrador", "Draft", english: english))")
                                    .font(HumidorFont.body(14))
                                    .foregroundStyle(CHCTheme.muted)
                            }
                            Spacer()
                            Text(String(format: "%.1f", entry.score))
                                .font(HumidorFont.display(28, weight: .regular))
                                .foregroundStyle(CHCTheme.gold)
                        }
                    }
                }
                Rectangle().fill(CHCTheme.line).frame(height: 1)
                CHCButton(
                    title: CHCCopy.t("Nueva evaluación", "New evaluation", english: english),
                    kind: .primary,
                    action: onNewEvaluation
                )
            }
        }
    }

    private var archiveTeaser: some View {
        CHCPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(CHCCopy.t("Archivo recuperado", "Recovered archive", english: english))
                        .font(HumidorFont.display(23, weight: .regular))
                        .foregroundStyle(CHCTheme.text)
                    Spacer()
                    CHCButton(title: CHCCopy.t("Consultar", "Browse", english: english), action: onBrowseArchive)
                }
                Text(CHCCopy.t(
                    "Libro maestro de CHC, calendario estacional 2026 y fichas de primavera. Los planes son recomendaciones históricas; no son degustaciones confirmadas.",
                    "CHC master book, 2026 seasonal calendar and spring records. Plans are historical recommendations, not confirmed tastings.",
                    english: english
                ))
                .font(HumidorFont.body(15))
                .foregroundStyle(CHCTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
