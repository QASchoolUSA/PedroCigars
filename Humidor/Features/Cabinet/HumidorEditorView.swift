import SwiftUI
import SwiftData

struct HumidorEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var appState: AppState

    var existing: HumidorEntity?

    @State private var name = ""
    @State private var location: HumidorType = .home
    @State private var customLocation = ""
    @State private var capacity = 50
    @State private var targetRH = 69.0
    @State private var notes = ""
    @State private var showPairSensor = false
    @State private var showSensorSettings = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                        detailsBlock

                        if let existing {
                            climateBlock(for: existing)
                            deleteBlock
                        }
                    }
                    .padding(HumidorTheme.pagePadding)
                }
            }
            .navigationTitle(existing == nil ? "New humidor" : "Edit humidor")
            .navigationBarTitleDisplayMode(.inline)
            .humidorNavigationChrome()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        HumidorHaptics.light()
                        save()
                    }
                    .disabled(!canSave)
                    .foregroundStyle(HumidorTheme.brass)
                }
            }
            .sheet(isPresented: $showPairSensor) {
                if let existing {
                    SensorPairingView(humidor: existing)
                        .environmentObject(appState)
                }
            }
            .sheet(isPresented: $showSensorSettings) {
                if let existing {
                    SensorSettingsView(humidor: existing)
                        .environmentObject(appState)
                }
            }
            .confirmationDialog(
                "Delete this humidor?",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button("Delete humidor", role: .destructive) {
                    deleteHumidor()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("All sticks inside will be removed. This can’t be undone.")
            }
            .onAppear {
                if let existing {
                    name = existing.name
                    location = existing.type
                    customLocation = existing.locationLabel
                    capacity = existing.capacity
                    targetRH = existing.targetRH
                    notes = existing.notes
                }
            }
        }
    }

    private var canSave: Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return false }
        if location == .custom {
            return !customLocation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
    }

    private var detailsBlock: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Details")
                .font(HumidorFont.body(.subheadline, weight: .medium))
                .foregroundStyle(HumidorTheme.muted)

            TextField("Name", text: $name)
                .humidorField()

            VStack(alignment: .leading, spacing: 10) {
                Text("Location")
                    .font(HumidorFont.body(.body))
                    .foregroundStyle(HumidorTheme.ash)

                Picker("Location", selection: $location) {
                    ForEach(HumidorType.allCases) { item in
                        Label(item.displayName, systemImage: item.systemImage)
                            .tag(item)
                    }
                }
                .pickerStyle(.menu)
                .tint(HumidorTheme.brass)
                .frame(maxWidth: .infinity, alignment: .leading)

                if location == .custom {
                    TextField("Where is it? e.g. Study shelf, Cabin", text: $customLocation)
                        .humidorField()
                }
            }

            editorRow("Capacity") {
                HStack(spacing: 12) {
                    Text("\(capacity)")
                        .font(HumidorFont.mono(.body, weight: .medium))
                        .foregroundStyle(HumidorTheme.ash)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .frame(minWidth: 36, alignment: .trailing)
                        .accessibilityHidden(true)
                    Stepper("Capacity", value: $capacity, in: 5...1000, step: 5)
                        .labelsHidden()
                        .tint(HumidorTheme.brass)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue("\(capacity)")
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Target RH")
                        .font(HumidorFont.body(.body))
                        .foregroundStyle(HumidorTheme.ash)
                    Spacer()
                    Text("\(Int(targetRH))%")
                        .font(HumidorFont.mono(.subheadline))
                        .foregroundStyle(HumidorTheme.mist)
                        .monospacedDigit()
                }
                Slider(value: $targetRH, in: 60...75, step: 1)
                    .tint(HumidorTheme.brass)
            }

            TextField("Notes", text: $notes, axis: .vertical)
                .lineLimit(3...6)
                .humidorField()
        }
        .padding(HumidorTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius))
    }

    private func editorRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title)
                .font(HumidorFont.body(.body))
                .foregroundStyle(HumidorTheme.ash)
            Spacer()
            content()
        }
        .frame(minHeight: 44)
    }

    private func climateBlock(for existing: HumidorEntity) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Climate (optional)")
                .font(HumidorFont.body(.subheadline, weight: .medium))
                .foregroundStyle(HumidorTheme.muted)

            if existing.hasLinkedSensor {
                Button {
                    showSensorSettings = true
                } label: {
                    HStack {
                        Text("Climate sensor")
                            .font(HumidorFont.body(.subheadline))
                            .foregroundStyle(HumidorTheme.ash)
                        Spacer()
                        Text(existing.sensorDisplayName ?? "Linked")
                            .font(HumidorFont.body(.subheadline))
                            .foregroundStyle(HumidorTheme.mist)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(HumidorTheme.muted)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            } else {
                Button("Link optional sensor") {
                    showPairSensor = true
                }
                .font(HumidorFont.body(.subheadline, weight: .medium))
                .foregroundStyle(HumidorTheme.brass)
                .frame(minHeight: 44)

                Text("Optional. Works with common Govee hygrometers such as H5074, H5075, and H5100.")
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(HumidorTheme.muted)
            }
        }
        .padding(HumidorTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius))
    }

    private var deleteBlock: some View {
        Button("Delete humidor", role: .destructive) {
            confirmDelete = true
        }
        .font(HumidorFont.body(.subheadline, weight: .medium))
        .foregroundStyle(HumidorTheme.danger)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 44)
        .padding(.vertical, 8)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let custom = customLocation.trimmingCharacters(in: .whitespacesAndNewlines)
        let storedCustom = location == .custom ? custom : ""

        if let existing {
            existing.name = trimmed
            existing.type = location
            existing.locationLabel = storedCustom
            existing.capacity = capacity
            existing.targetRH = targetRH
            existing.notes = notes
            existing.updatedAt = .now
        } else {
            let humidor = HumidorEntity(
                name: trimmed,
                type: location,
                capacity: capacity,
                targetRH: targetRH,
                locationLabel: storedCustom,
                notes: notes
            )
            modelContext.insert(humidor)
        }
        try? modelContext.save()

        if let profile = auth.profile {
            Task {
                let descriptor = FetchDescriptor<HumidorEntity>()
                let all = (try? modelContext.fetch(descriptor)) ?? []
                await appState.sync.pushAll(humidors: all, userId: profile.id)
            }
        }
        dismiss()
    }

    private func deleteHumidor() {
        guard let existing else { return }
        modelContext.delete(existing)
        try? modelContext.save()
        HumidorHaptics.light()
        dismiss()
    }
}
