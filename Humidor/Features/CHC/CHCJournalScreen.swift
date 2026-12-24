import SwiftUI

struct CHCJournalScreen: View {
    @ObservedObject var store: CHCNotebookStore
    var onEdit: (CHCJournalDraft) -> Void

    @State private var search = ""
    @State private var filter = "all"

    private var english: Bool { store.isEnglish }

    private var visible: [CHCJournalEntry] {
        let needle = search.lowercased()
        return store.notebook.journal.filter { entry in
            let matches: Bool = {
                switch filter {
                case "confirmed": return entry.verified
                case "draft": return !entry.verified
                default: return true
                }
            }()
            let haystack = [entry.cigar, entry.drink, entry.notes, entry.date].joined(separator: " ").lowercased()
            return matches && (needle.isEmpty || haystack.contains(needle))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CHCPageHead(
                title: CHCCopy.t("Diario de experiencias", "Tasting journal", english: english),
                detail: CHCCopy.t(
                    "Evaluaciones personales, confirmadas o pendientes. También las fallidas.",
                    "Personal evaluations, confirmed or pending. Include failed pairings.",
                    english: english
                ),
                actionTitle: CHCCopy.t("Nueva evaluación", "New evaluation", english: english),
                action: { onEdit(CHCJournalDraft()) }
            )
            TextField(CHCCopy.t("Buscar experiencias…", "Search experiences…", english: english), text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .frame(minHeight: 43)
                .background(CHCTheme.field)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CHCTheme.line, lineWidth: 1))
                .foregroundStyle(CHCTheme.text)
            Picker("Filter", selection: $filter) {
                Text(CHCCopy.t("Todas", "All", english: english)).tag("all")
                Text(CHCCopy.t("Confirmadas por mí", "Confirmed by me", english: english)).tag("confirmed")
                Text(CHCCopy.t("Borradores", "Drafts", english: english)).tag("draft")
            }
            .pickerStyle(.menu)
            .tint(CHCTheme.gold)
            if visible.isEmpty {
                CHCEmpty(text: CHCCopy.t(
                    "Todavía no hay experiencias personales registradas aquí. Las fichas históricas están en Archivo CHC.",
                    "No personal tastings logged here yet. Historic records are in the CHC archive.",
                    english: english
                ))
            } else {
                ForEach(visible) { entry in
                    card(entry)
                }
            }
        }
    }

    private func card(_ entry: CHCJournalEntry) -> some View {
        let labels = [
            CHCCopy.t("Balance", "Balance", english: english),
            CHCCopy.t("Sabores", "Flavors", english: english),
            CHCCopy.t("Intensidad", "Intensity", english: english),
            CHCCopy.t("Final", "Finish", english: english)
        ]
        return CHCPanel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 7) {
                        CHCBadge(
                            text: entry.verified
                                ? CHCCopy.t("Confirmada por el usuario", "User-confirmed", english: english)
                                : CHCCopy.t("Borrador / no confirmada", "Draft / not confirmed", english: english),
                            tone: entry.verified ? .green : .gray
                        )
                        Text("\(entry.cigar) + \(entry.drink)")
                            .font(HumidorFont.body(18, weight: .semibold))
                            .foregroundStyle(CHCTheme.text)
                        Text("\(entry.date) · \(entry.format.isEmpty ? "—" : entry.format)")
                            .font(HumidorFont.body(14))
                            .foregroundStyle(CHCTheme.muted)
                    }
                    Spacer()
                    CHCScore(value: String(format: "%.2f", entry.score), suffix: "/10")
                }
                if !entry.notes.isEmpty {
                    Text(entry.notes)
                        .font(HumidorFont.body(15))
                        .foregroundStyle(CHCTheme.muted)
                }
                ForEach(Array(entry.ratings.enumerated()), id: \.offset) { index, value in
                    CHCBarRow(label: labels[index], valueText: String(format: "%.1f", value), fraction: value / 10)
                }
                Text("\(CHCCopy.t("Tercios: ", "Thirds: ", english: english))\(entry.thirds.filter { !$0.isEmpty }.joined(separator: " · ").ifEmpty("—"))")
                    .font(HumidorFont.body(13))
                    .foregroundStyle(CHCTheme.muted)
                CHCButton(title: CHCCopy.t("Editar", "Edit", english: english)) {
                    onEdit(CHCJournalDraft(entryID: entry.id, cigar: entry.cigar, drink: entry.drink, format: entry.format))
                }
            }
        }
    }
}

struct CHCJournalEditor: View {
    @ObservedObject var store: CHCNotebookStore
    let draft: CHCJournalDraft
    var onSaved: () -> Void
    var onCancel: () -> Void

    @State private var cigar = ""
    @State private var drink = ""
    @State private var date = CHCCopy.today()
    @State private var format = ""
    @State private var ratings = [8.0, 8.0, 8.0, 8.0]
    @State private var thirds = ["", "", ""]
    @State private var notes = ""
    @State private var verified = false
    @State private var confirmDelete = false

    private var english: Bool { store.isEnglish }
    private var score: Double { CHCPairingEngine.weightedScore(ratings) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    CHCNotice(text: CHCCopy.t(
                        "Introduce tus propias notas y puntuaciones; los valores iniciales son ejemplos editables. Marca confirmada solo si probaste el maridaje.",
                        "Enter your own notes and scores; initial values are editable examples. Confirm only if you tasted the pairing.",
                        english: english
                    ))
                    CHCField(title: CHCCopy.t("Cigarro", "Cigar", english: english), text: $cigar)
                    CHCField(title: CHCCopy.t("Bebida", "Drink", english: english), text: $drink)
                    CHCField(title: CHCCopy.t("Fecha", "Date", english: english), text: $date)
                    CHCField(title: CHCCopy.t("Formato de servicio", "Serving format", english: english), text: $format)
                    HStack {
                        Text(CHCCopy.t("Puntuación ponderada", "Weighted score", english: english))
                            .font(HumidorFont.body(18, weight: .semibold))
                            .foregroundStyle(CHCTheme.text)
                        Spacer()
                        CHCScore(value: String(format: "%.2f", score), suffix: "")
                    }
                    ForEach(0..<4, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(label(index)) · \(Int(CHCPairingEngine.weights[index] * 100))%  \(String(format: "%.1f", ratings[index]))")
                                .font(HumidorFont.body(14))
                                .foregroundStyle(CHCTheme.muted)
                            Slider(value: $ratings[index], in: 0...10, step: 0.1)
                                .tint(CHCTheme.gold)
                        }
                    }
                    thirdField(CHCCopy.t("Primer tercio", "First third", english: english), index: 0)
                    thirdField(CHCCopy.t("Segundo tercio", "Second third", english: english), index: 1)
                    thirdField(CHCCopy.t("Último tercio", "Final third", english: english), index: 2)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(CHCCopy.t("Experiencia y conclusión", "Experience and conclusion", english: english))
                            .font(HumidorFont.body(14))
                            .foregroundStyle(CHCTheme.muted)
                        Text(CHCCopy.t("¿Se complementaron o compitieron?", "Did they complement or compete?", english: english))
                            .font(HumidorFont.body(13))
                            .foregroundStyle(CHCTheme.muted)
                        TextEditor(text: $notes)
                            .frame(minHeight: 84)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(CHCTheme.field)
                            .foregroundStyle(CHCTheme.text)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(CHCTheme.line, lineWidth: 1))
                    }
                    Toggle(
                        CHCCopy.t("Confirmo que personalmente degusté este maridaje", "I confirm I personally tasted this pairing", english: english),
                        isOn: $verified
                    )
                    .tint(CHCTheme.gold)
                    .foregroundStyle(CHCTheme.text)
                    if draft.entryID != nil {
                        CHCButton(title: CHCCopy.t("Eliminar", "Delete", english: english), kind: .danger) {
                            confirmDelete = true
                        }
                    }
                }
                .padding(16)
            }
            .background(CHCTheme.panel.ignoresSafeArea())
            .navigationTitle(CHCCopy.t("Evaluación CHC", "CHC evaluation", english: english))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(CHCCopy.t("Cerrar", "Close", english: english), action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(CHCCopy.t("Guardar evaluación", "Save evaluation", english: english), action: save)
                        .disabled(cigar.trimmingCharacters(in: .whitespaces).isEmpty || drink.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .alert(CHCCopy.t("¿Eliminar evaluación?", "Delete evaluation?", english: english), isPresented: $confirmDelete) {
                Button(CHCCopy.t("Eliminar", "Delete", english: english), role: .destructive) {
                    if let id = draft.entryID { store.deleteJournal(id: id) }
                    onCancel()
                }
                Button(CHCCopy.t("Cancelar", "Cancel", english: english), role: .cancel) {}
            }
        }
        .onAppear(perform: load)
        .preferredColorScheme(.dark)
    }

    private func label(_ index: Int) -> String {
        [
            CHCCopy.t("Balance", "Balance", english: english),
            CHCCopy.t("Sabores", "Flavors", english: english),
            CHCCopy.t("Intensidad", "Intensity", english: english),
            CHCCopy.t("Final", "Finish", english: english)
        ][index]
    }

    private func thirdField(_ title: String, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(HumidorFont.body(14))
                .foregroundStyle(CHCTheme.muted)
            TextEditor(text: $thirds[index])
                .frame(minHeight: 64)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(CHCTheme.field)
                .foregroundStyle(CHCTheme.text)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CHCTheme.line, lineWidth: 1))
        }
    }

    private func load() {
        cigar = draft.cigar
        drink = draft.drink
        format = draft.format
        date = CHCCopy.today()
        if let id = draft.entryID, let existing = store.notebook.journal.first(where: { $0.id == id }) {
            cigar = existing.cigar
            drink = existing.drink
            date = existing.date
            format = existing.format
            ratings = existing.ratings
            thirds = existing.thirds.count == 3 ? existing.thirds : ["", "", ""]
            notes = existing.notes
            verified = existing.verified
        }
    }

    private func save() {
        let entry = CHCJournalEntry(
            id: draft.entryID ?? UUID().uuidString.lowercased(),
            cigar: cigar.trimmingCharacters(in: .whitespacesAndNewlines),
            drink: drink.trimmingCharacters(in: .whitespacesAndNewlines),
            date: date,
            format: format.trimmingCharacters(in: .whitespacesAndNewlines),
            ratings: ratings,
            thirds: thirds,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            verified: verified,
            source: "new",
            updated: ISO8601DateFormatter().string(from: Date())
        )
        guard !entry.cigar.isEmpty, !entry.drink.isEmpty else { return }
        store.upsertJournal(entry)
        onSaved()
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String {
        isEmpty ? fallback : self
    }
}
