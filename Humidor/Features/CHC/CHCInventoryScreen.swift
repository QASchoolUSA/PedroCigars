import SwiftUI

struct CHCInventoryScreen: View {
    @ObservedObject var store: CHCNotebookStore
    let kind: CHCInventoryKind
    var onPair: (CHCInventoryKind, String) -> Void

    @State private var search = ""
    @State private var filter = "all"
    @State private var editing: CHCNotebookItem?
    @State private var creating = false
    @State private var savedToast = false
    @State private var capturing = false

    private var english: Bool { store.isEnglish }
    private var cigars: Bool { kind == .cigars }

    private var categories: [String] {
        Array(Set(store.items(kind).map(\.category).filter { !$0.isEmpty })).sorted()
    }

    private var visible: [CHCNotebookItem] {
        let needle = search.lowercased()
        return store.items(kind).filter { item in
            let matchesFilter: Bool = {
                switch filter {
                case "all": return true
                case "active": return item.active
                case "inactive": return !item.active
                default: return item.category == filter
                }
            }()
            let haystack = ([item.name, item.category, item.notes] + item.tags.map { CHCCopy.tag($0, english: english) })
                .joined(separator: " ")
                .lowercased()
            return matchesFilter && (needle.isEmpty || haystack.contains(needle))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CHCPageHead(
                detail: CHCCopy.t(
                    "Inventario editable · la disponibilidad inicial debe confirmarse.",
                    "Editable inventory · initial availability must be confirmed.",
                    english: english
                )
            )
            Picker(CHCCopy.t("Filtrar", "Filter", english: english), selection: $filter) {
                Text(CHCCopy.t("Todas las referencias", "All references", english: english)).tag("all")
                Text(CHCCopy.t("Disponibles", "Available", english: english)).tag("active")
                Text(CHCCopy.t("No disponibles", "Unavailable", english: english)).tag("inactive")
                ForEach(categories, id: \.self) { category in
                    Text(category).tag(category)
                }
            }
            .pickerStyle(.menu)
            .tint(CHCTheme.gold)
            Text("\(visible.count) \(CHCCopy.t("referencias", "references", english: english))")
                .font(HumidorFont.body(14))
                .foregroundStyle(CHCTheme.muted)
            if visible.isEmpty {
                CHCEmpty(text: CHCCopy.t("No hay resultados.", "No results.", english: english))
                CHCButton(
                    title: cigars
                        ? CHCCopy.t("Añadir un cigarro", "Add a cigar", english: english)
                        : CHCCopy.t("Añadir referencia", "Add reference", english: english),
                    kind: .primary
                ) {
                    startAdd()
                }
            } else {
                ForEach(visible) { item in
                    card(item)
                }
            }
        }
        .searchable(
            text: $search,
            prompt: CHCCopy.t("Buscar por nombre, perfil…", "Search name, profile…", english: english)
        )
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: startAdd) {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(
                    cigars
                        ? CHCCopy.t("Añadir un cigarro", "Add a cigar", english: english)
                        : CHCCopy.t("Añadir referencia", "Add reference", english: english)
                )
            }
        }
        .sheet(isPresented: $creating) {
            CHCItemEditor(store: store, kind: kind, item: nil, onSaved: {
                savedToast = true
            }) {
                creating = false
            }
        }
        .sheet(isPresented: $capturing) {
            CHCAddCigarView(store: store) {
                capturing = false
            }
        }
        .sheet(item: $editing) { item in
            CHCItemEditor(store: store, kind: kind, item: item, onSaved: {
                savedToast = true
            }) {
                editing = nil
            }
        }
        .overlay(alignment: .bottom) {
            if savedToast {
                Text(CHCCopy.t("Referencia guardada", "Reference saved", english: english))
                    .font(HumidorFont.body(14, weight: .medium))
                    .foregroundStyle(CHCTheme.text)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(CHCTheme.navActive)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(CHCTheme.gold, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.bottom, 12)
                    .onAppear {
                        Task {
                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                            savedToast = false
                        }
                    }
            }
        }
    }

    private func startAdd() {
        if cigars {
            capturing = true
        } else {
            creating = true
        }
    }

    private func card(_ item: CHCNotebookItem) -> some View {
        CHCPanel {
            VStack(alignment: .leading, spacing: 10) {
                CHCBadge(
                    text: item.active
                        ? CHCCopy.t("Disponible*", "Available*", english: english)
                        : CHCCopy.t("No disponible", "Unavailable", english: english),
                    tone: item.active ? .green : .gray
                )
                Text(item.name)
                    .font(HumidorFont.body(18, weight: .semibold))
                    .foregroundStyle(CHCTheme.text)
                Text("\(item.category.isEmpty ? CHCCopy.t("Sin categoría", "No category", english: english) : item.category) · \(CHCCopy.t("Cantidad", "Quantity", english: english)): \(item.quantity.isEmpty ? "—" : item.quantity)")
                    .font(HumidorFont.body(14))
                    .foregroundStyle(CHCTheme.muted)
                CHCTagList(tags: item.tags, english: english)
                Text("\(CHCCopy.t("Intensidad", "Intensity", english: english)): \(scoreText(item.intensity)) / 10 · \(CHCCopy.t("Cuerpo", "Body", english: english)): \(scoreText(item.body)) / 10")
                    .font(HumidorFont.body(14))
                    .foregroundStyle(CHCTheme.muted)
                Text(profileLine(item))
                    .font(HumidorFont.body(13))
                    .foregroundStyle(CHCTheme.muted)
                if !item.notes.isEmpty {
                    Text(item.notes)
                        .font(HumidorFont.body(15))
                        .foregroundStyle(CHCTheme.muted)
                }
                HStack(spacing: 8) {
                    CHCButton(title: CHCCopy.t("Editar", "Edit", english: english)) { editing = item }
                    CHCButton(title: CHCCopy.t("Maridar", "Pair", english: english), kind: .subtle) {
                        onPair(kind, item.id)
                    }
                }
            }
        }
    }

    private func scoreText(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }

    private func profileLine(_ item: CHCNotebookItem) -> String {
        if item.source == "memory" {
            let edited = item.profile == "user"
            return CHCCopy.t(
                "Colección recordada · perfil \(edited ? "editado" : "estimado")",
                "Recalled collection · \(edited ? "edited" : "estimated") profile",
                english: english
            )
        }
        return CHCCopy.t("Nueva referencia · perfil del usuario", "New entry · user profile", english: english)
    }
}

struct CHCItemEditor: View {
    @ObservedObject var store: CHCNotebookStore
    let kind: CHCInventoryKind
    let item: CHCNotebookItem?
    var onSaved: () -> Void = {}
    var onClose: () -> Void

    @State private var name = ""
    @State private var category = ""
    @State private var quantity = ""
    @State private var intensity = ""
    @State private var bodyScore = ""
    @State private var abv = ""
    @State private var active = true
    @State private var tags: Set<String> = []
    @State private var notes = ""
    @State private var confirmDelete = false

    private var english: Bool { store.isEnglish }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    CHCField(title: CHCCopy.t("Nombre / vitola", "Name / vitola", english: english), text: $name)
                    CHCField(
                        title: kind == .cigars
                            ? CHCCopy.t("Origen / categoría", "Origin / category", english: english)
                            : CHCCopy.t("Categoría", "Category", english: english),
                        text: $category
                    )
                    CHCField(title: CHCCopy.t("Cantidad (opcional)", "Quantity (optional)", english: english), text: $quantity, keyboard: .numberPad)
                    CHCField(title: CHCCopy.t("Intensidad (1–10)", "Intensity (1–10)", english: english), text: $intensity, keyboard: .decimalPad)
                    CHCField(title: CHCCopy.t("Cuerpo (1–10)", "Body (1–10)", english: english), text: $bodyScore, keyboard: .decimalPad)
                    if kind == .drinks {
                        CHCField(title: CHCCopy.t("ABV (%) opcional", "ABV (%) optional", english: english), text: $abv, keyboard: .decimalPad)
                    }
                    Toggle(CHCCopy.t("Disponible en mi colección", "Available in my collection", english: english), isOn: $active)
                        .tint(CHCTheme.gold)
                        .foregroundStyle(CHCTheme.text)
                    Text(CHCCopy.t("Notas sensoriales", "Flavor notes", english: english))
                        .font(HumidorFont.body(14))
                        .foregroundStyle(CHCTheme.muted)
                    CHCFlow(spacing: 6) {
                        ForEach(CHCCopy.flavorTags, id: \.self) { tag in
                            Button {
                                if tags.contains(tag) { tags.remove(tag) } else { tags.insert(tag) }
                            } label: {
                                Text(CHCCopy.tag(tag, english: english))
                                    .font(HumidorFont.body(13, weight: .medium))
                                    .foregroundStyle(tags.contains(tag) ? CHCTheme.goldInk : CHCTheme.tagText)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .background(tags.contains(tag) ? CHCTheme.gold : CHCTheme.tag)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(CHCCopy.t("Notas personales y añejamiento", "Personal notes and aging", english: english))
                            .font(HumidorFont.body(14))
                            .foregroundStyle(CHCTheme.muted)
                        TextEditor(text: $notes)
                            .frame(minHeight: 84)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(CHCTheme.field)
                            .foregroundStyle(CHCTheme.text)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(CHCTheme.line, lineWidth: 1))
                    }
                    if item != nil {
                        CHCButton(title: CHCCopy.t("Eliminar", "Delete", english: english), kind: .danger) {
                            confirmDelete = true
                        }
                    }
                }
                .padding(16)
            }
            .background(CHCTheme.panel.ignoresSafeArea())
            .navigationTitle(CHCCopy.t(item == nil ? "Nueva referencia" : "Editar referencia", item == nil ? "New reference" : "Edit reference", english: english))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(CHCCopy.t("Cerrar", "Close", english: english), action: onClose)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(CHCCopy.t("Guardar", "Save", english: english), action: save)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert(
                CHCCopy.t("¿Eliminar esta referencia?", "Delete this entry?", english: english),
                isPresented: $confirmDelete
            ) {
                Button(CHCCopy.t("Eliminar", "Delete", english: english), role: .destructive) {
                    if let item { store.deleteItem(id: item.id, kind: kind) }
                    onClose()
                }
                Button(CHCCopy.t("Cancelar", "Cancel", english: english), role: .cancel) {}
            } message: {
                Text(CHCCopy.t("¿Eliminar esta referencia? El diario conservará el nombre.", "Delete this entry? Journal names will be retained.", english: english))
            }
        }
        .onAppear(perform: load)
        .preferredColorScheme(.dark)
    }

    private func load() {
        guard let item else { return }
        name = item.name
        category = item.category
        quantity = item.quantity
        intensity = item.intensity.map(Self.format) ?? ""
        bodyScore = item.body.map(Self.format) ?? ""
        abv = item.abv ?? ""
        active = item.active
        tags = Set(item.tags)
        notes = item.notes
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let next = CHCNotebookItem(
            id: item?.id ?? UUID().uuidString.lowercased(),
            name: trimmed,
            category: category.trimmingCharacters(in: .whitespacesAndNewlines),
            intensity: Double(intensity),
            body: Double(bodyScore),
            tags: CHCCopy.flavorTags.filter { tags.contains($0) },
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            active: quantity == "0" ? false : active,
            quantity: quantity,
            source: item?.source ?? "new",
            profile: "user",
            abv: kind == .drinks ? abv : nil
        )
        store.upsert(next, kind: kind)
        onSaved()
        onClose()
    }

    private static func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }
}
