import SwiftUI

struct CHCPairScreen: View {
    @ObservedObject var store: CHCNotebookStore
    @Binding var direction: CHCInventoryKind
    @Binding var chosen: String
    var onEvaluate: (String, String) -> Void

    @State private var counterpartFilter = "all"
    @State private var onlyActive = true

    private var english: Bool { store.isEnglish }
    private var other: CHCInventoryKind { direction == .cigars ? .drinks : .cigars }

    private var selectable: [CHCNotebookItem] {
        store.items(direction).filter { !onlyActive || $0.active }
    }

    private var selected: CHCNotebookItem? {
        selectable.first { $0.id == chosen } ?? selectable.first
    }

    private var categories: [String] {
        Array(Set(store.items(other).map(\.category).filter { !$0.isEmpty })).sorted()
    }

    private var results: [(CHCNotebookItem, CHCEstimate)] {
        guard let selected else { return [] }
        return store.items(other)
            .filter { (!onlyActive || $0.active) && (counterpartFilter == "all" || $0.category == counterpartFilter) }
            .compactMap { counterpart -> (CHCNotebookItem, CHCEstimate)? in
                let cigar = direction == .cigars ? selected : counterpart
                let drink = direction == .cigars ? counterpart : selected
                guard let estimate = CHCPairingEngine.estimate(cigar, drink) else { return nil }
                return (counterpart, estimate)
            }
            .sorted { $0.1.score > $1.1.score }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CHCPageHead(
                title: CHCCopy.t("Buscador de maridajes", "Pairing finder", english: english),
                detail: CHCCopy.t(
                    "Compatibilidad sensorial bidireccional · modelo CHC 40/30/20/10.",
                    "Two-way sensory compatibility · CHC 40/30/20/10 model.",
                    english: english
                )
            )
            CHCPanel {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        directionButton(
                            CHCCopy.t("Cigarro → bebida", "Cigar → drink", english: english),
                            kind: .cigars
                        )
                        directionButton(
                            CHCCopy.t("Bebida → cigarro", "Drink → cigar", english: english),
                            kind: .drinks
                        )
                    }
                    picker(
                        CHCCopy.t(
                            direction == .cigars ? "Selecciona un cigarro" : "Selecciona una bebida",
                            direction == .cigars ? "Select a cigar" : "Select a drink",
                            english: english
                        ),
                        selection: selectedID,
                        options: selectable.map { ($0.id, $0.name) }
                    )
                    picker(
                        CHCCopy.t("Filtrar contraparte", "Filter counterpart", english: english),
                        selection: $counterpartFilter,
                        options: [("all", CHCCopy.t("Todas las categorías", "All categories", english: english))] + categories.map { ($0, $0) }
                    )
                    Toggle(isOn: $onlyActive) {
                        Text(CHCCopy.t("Solo referencias disponibles", "Available references only", english: english))
                            .font(HumidorFont.body(14))
                            .foregroundStyle(CHCTheme.muted)
                    }
                    .tint(CHCTheme.gold)
                    if let selected {
                        Rectangle().fill(CHCTheme.line).frame(height: 1)
                        CHCTagList(tags: selected.tags, english: english)
                    }
                }
            }
            CHCNotice(text: CHCCopy.t(
                "Puntuaciones estimadas, no experiencias. Los perfiles iniciales son aproximados; el final se aproxima por cuerpo. Ajusta los datos y confirma en el diario. Umbral CHC: 8.5/10.",
                "Estimated scores, not tasting experiences. Seed profiles are approximate; finish is inferred from body. Edit profiles and confirm in the journal. CHC threshold: 8.5/10.",
                english: english
            ))
            HStack {
                Text(CHCCopy.t("Compatibilidades calculadas", "Calculated matches", english: english))
                    .font(HumidorFont.display(23, weight: .regular))
                    .foregroundStyle(CHCTheme.text)
                Spacer()
                Text("\(results.count) \(CHCCopy.t("evaluables", "scorable", english: english))")
                    .font(HumidorFont.body(14))
                    .foregroundStyle(CHCTheme.muted)
            }
            if results.isEmpty {
                CHCEmpty(text: CHCCopy.t(
                    "Completa intensidad, cuerpo y notas en ambos perfiles para calcular.",
                    "Complete intensity, body and notes in both profiles to calculate.",
                    english: english
                ))
            } else {
                ForEach(results, id: \.0.id) { counterpart, estimate in
                    resultCard(counterpart, estimate)
                }
            }
        }
        .onAppear { syncChosen() }
        .onChange(of: direction) { _, _ in
            counterpartFilter = "all"
            syncChosen()
        }
        .onChange(of: onlyActive) { _, _ in syncChosen() }
    }

    private var selectedID: Binding<String> {
        Binding(
            get: { selected?.id ?? "" },
            set: { chosen = $0 }
        )
    }

    private func syncChosen() {
        if !selectable.contains(where: { $0.id == chosen }) {
            chosen = selectable.first?.id ?? ""
        }
    }

    private func directionButton(_ title: String, kind: CHCInventoryKind) -> some View {
        Button {
            direction = kind
            chosen = ""
        } label: {
            Text(title)
                .font(HumidorFont.body(14, weight: .semibold))
                .foregroundStyle(direction == kind ? CHCTheme.gold : CHCTheme.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(direction == kind ? CHCTheme.gold : CHCTheme.line, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func picker(_ title: String, selection: Binding<String>, options: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(HumidorFont.body(14))
                .foregroundStyle(CHCTheme.muted)
            Picker(title, selection: selection) {
                ForEach(options, id: \.0) { value, label in
                    Text(label).tag(value)
                }
            }
            .pickerStyle(.menu)
            .tint(CHCTheme.gold)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 43, alignment: .leading)
            .background(CHCTheme.field)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(CHCTheme.line, lineWidth: 1)
            )
        }
    }

    private func resultCard(_ counterpart: CHCNotebookItem, _ estimate: CHCEstimate) -> some View {
        let labels = [
            CHCCopy.t("Balance", "Balance", english: english),
            CHCCopy.t("Sabores", "Flavors", english: english),
            CHCCopy.t("Intensidad", "Intensity", english: english),
            CHCCopy.t("Final", "Finish", english: english)
        ]
        let shared = estimate.common.map { CHCCopy.tag($0, english: english) }.joined(separator: ", ")
        let complements = estimate.complements.map { pair in
            pair.map { CHCCopy.tag($0, english: english) }.joined(separator: " + ")
        }.joined(separator: "; ")
        return CHCPanel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 7) {
                        CHCBadge(
                            text: estimate.score >= CHCPairingEngine.undisputedThreshold
                                ? CHCCopy.t("Candidato indiscutible", "Undisputed candidate", english: english)
                                : CHCCopy.t("Estimación", "Estimate", english: english),
                            tone: estimate.score >= CHCPairingEngine.undisputedThreshold ? .green : .gray
                        )
                        Text(counterpart.name)
                            .font(HumidorFont.body(18, weight: .semibold))
                            .foregroundStyle(CHCTheme.text)
                        Text(counterpart.category)
                            .font(HumidorFont.body(14))
                            .foregroundStyle(CHCTheme.muted)
                    }
                    Spacer()
                    CHCScore(value: String(format: "%.2f", estimate.score))
                }
                CHCTagList(tags: counterpart.tags, english: english)
                Text("\(CHCCopy.t("Notas compartidas: ", "Shared notes: ", english: english))\(shared.isEmpty ? CHCCopy.t("ninguna", "none", english: english) : shared) · \(CHCCopy.t("Complementos: ", "Complements: ", english: english))\(complements.isEmpty ? "—" : complements)")
                    .font(HumidorFont.body(13))
                    .foregroundStyle(CHCTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(Array(estimate.ratings.enumerated()), id: \.offset) { index, value in
                    CHCBarRow(label: labels[index], valueText: String(format: "%.1f", value), fraction: value / 10)
                }
                CHCButton(title: CHCCopy.t("Evaluar experiencia", "Evaluate experience", english: english)) {
                    guard let selected else { return }
                    if direction == .cigars {
                        onEvaluate(selected.name, counterpart.name)
                    } else {
                        onEvaluate(counterpart.name, selected.name)
                    }
                }
            }
        }
    }
}
