import SwiftUI
import SwiftData

struct HumidorDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \HumidorEntity.createdAt) private var allHumidors: [HumidorEntity]
    @Bindable var humidor: HumidorEntity
    @State private var showEdit = false
    @State private var showSensorSettings = false
    @State private var showSensorPairing = false
    @State private var selectedItem: InventoryItemEntity?
    @State private var appear = false
    @State private var confirmDeleteItem: InventoryItemEntity?

    private var sortedItems: [InventoryItemEntity] {
        humidor.items.sorted(by: { $0.dateAdded > $1.dateAdded })
    }

    var body: some View {
        ZStack {
            HumidorBackground()
            List {
                Section {
                    PortfolioHero(
                        title: "Humidor worth",
                        valueCents: valueCents,
                        stickCount: humidor.stickCount,
                        subtitle: detailSubtitle,
                        smokedCount: humidor.totalSmoked
                    )
                    .humidorStaggerAppear(index: 0, appear: appear, reduceMotion: reduceMotion)
                    .listRowInsets(EdgeInsets(
                        top: HumidorTheme.pagePadding,
                        leading: HumidorTheme.pagePadding,
                        bottom: HumidorTheme.sectionGap / 2,
                        trailing: HumidorTheme.pagePadding
                    ))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                    if !humidor.hasLinkedSensor {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Climate")
                                .font(HumidorFont.body(.subheadline, weight: .medium))
                                .foregroundStyle(HumidorTheme.muted)
                            Text("Link a nearby Govee sensor to show temperature and humidity here.")
                                .font(HumidorFont.body(.subheadline))
                                .foregroundStyle(HumidorTheme.mist)
                            Button("Link sensor") {
                                HumidorHaptics.light()
                                showSensorPairing = true
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                        .padding(HumidorTheme.cardPadding)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius, material: true))
                        .listRowInsets(EdgeInsets(
                            top: HumidorTheme.sectionGap / 2,
                            leading: HumidorTheme.pagePadding,
                            bottom: HumidorTheme.sectionGap / 2,
                            trailing: HumidorTheme.pagePadding
                        ))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }

                    if humidor.hasLinkedSensor {
                        ClimateCard(
                            humidor: humidor,
                            isLive: isLiveReading,
                            onRescan: {
                                appState.bleClimate.startScanning(pairingMode: false)
                            },
                            onManageSensor: { showSensorSettings = true }
                        )
                        .humidorStaggerAppear(index: 1, appear: appear, reduceMotion: reduceMotion)
                        .listRowInsets(EdgeInsets(
                            top: HumidorTheme.sectionGap / 2,
                            leading: HumidorTheme.pagePadding,
                            bottom: HumidorTheme.sectionGap / 2,
                            trailing: HumidorTheme.pagePadding
                        ))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }

                Section {
                    if humidor.items.isEmpty {
                        EmptyStateView(
                            title: "No sticks yet",
                            message: "Add by scan, photo, or search.",
                            glyph: .add,
                            actionTitle: "Add a stick"
                        ) {
                            appState.openAdd(preferredHumidorId: humidor.id)
                        }
                        .listRowInsets(EdgeInsets(
                            top: HumidorTheme.groupGap,
                            leading: HumidorTheme.pagePadding,
                            bottom: HumidorTheme.pagePadding,
                            trailing: HumidorTheme.pagePadding
                        ))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(Array(sortedItems.enumerated()), id: \.element.id) { index, item in
                            Button {
                                selectedItem = item
                            } label: {
                                InventoryRow(
                                    item: item,
                                    unitCents: item.unitValueCents(
                                        prices: appState.prices,
                                        basis: appState.valuationBasis
                                    )
                                )
                            }
                            .buttonStyle(HumidorPressStyle())
                            .listRowInsets(EdgeInsets(
                                top: HumidorTheme.rowGap / 2,
                                leading: HumidorTheme.pagePadding,
                                bottom: HumidorTheme.rowGap / 2,
                                trailing: HumidorTheme.pagePadding
                            ))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                if item.quantity > 0 {
                                    Button("Smoked") {
                                        markItemSmoked(item)
                                    }
                                    .tint(HumidorTheme.brass)
                                }
                                Button("Delete", role: .destructive) {
                                    confirmDeleteItem = item
                                }
                            }
                            .contextMenu {
                                if item.quantity > 0 {
                                    Button("Mark smoked") {
                                        markItemSmoked(item)
                                    }
                                }
                                Button("Delete", role: .destructive) {
                                    confirmDeleteItem = item
                                }
                            }
                            .humidorStaggerAppear(index: index + 2, appear: appear, reduceMotion: reduceMotion)
                        }
                    }
                } header: {
                    SectionHeader(title: "Sticks", actionTitle: humidor.items.isEmpty ? nil : "Add") {
                        appState.openAdd(preferredHumidorId: humidor.id)
                    }
                    .textCase(nil)
                    .padding(.horizontal, HumidorTheme.pagePadding)
                    .padding(.top, HumidorTheme.sectionGap / 2)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(humidor.name)
        .navigationBarTitleDisplayMode(.inline)
        .humidorNavigationChrome()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") {
                    HumidorHaptics.light()
                    showEdit = true
                }
                .foregroundStyle(HumidorTheme.brass)
            }
        }
        .sheet(isPresented: $showEdit) {
            HumidorEditorView(existing: humidor)
                .environmentObject(appState)
        }
        .sheet(isPresented: $showSensorSettings) {
            SensorSettingsView(humidor: humidor)
                .environmentObject(appState)
        }
        .sheet(isPresented: $showSensorPairing) {
            SensorPairingView(humidor: humidor)
                .environmentObject(appState)
        }
        .sheet(item: $selectedItem) { item in
            CigarDetailView(item: item)
        }
        .confirmationDialog(
            "Delete this stick?",
            isPresented: Binding(
                get: { confirmDeleteItem != nil },
                set: { if !$0 { confirmDeleteItem = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let item = confirmDeleteItem {
                    modelContext.delete(item)
                    try? modelContext.save()
                }
                confirmDeleteItem = nil
            }
            Button("Cancel", role: .cancel) {
                confirmDeleteItem = nil
            }
        } message: {
            Text("This removes the stick from \(humidor.name). You can’t undo.")
        }
        .onAppear {
            withAnimation(HumidorMotion.appear(reduceMotion: reduceMotion)) { appear = true }
            appState.refreshBLEWatchList(from: allHumidors)
            appState.applyBLEUpdates(to: allHumidors, modelContext: modelContext)
        }
        .onChange(of: appState.bleClimate.latestByPeripheral) { _, _ in
            withAnimation(HumidorMotion.appear(reduceMotion: reduceMotion)) {
                appState.applyBLEUpdates(to: allHumidors, modelContext: modelContext)
            }
        }
        .onChange(of: allHumidors.map(\.sensorPeripheralId)) { _, _ in
            appState.refreshBLEWatchList(from: allHumidors)
        }
    }

    private func markItemSmoked(_ item: InventoryItemEntity) {
        guard item.markSmoked() else { return }
        try? modelContext.save()
        let detail = [item.line, item.vitola]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        appState.celebrateSmoke(
            displayName: item.brand.isEmpty ? item.displayName : item.brand,
            detail: detail.isEmpty ? nil : detail
        )
    }

    private var isLiveReading: Bool {
        guard let at = humidor.lastReadingAt else { return false }
        return Date().timeIntervalSince(at) < 120
    }

    private var detailSubtitle: String {
        var parts = [humidor.locationDisplayName]
        if humidor.hasLinkedSensor, let rh = humidor.adjustedRH {
            parts.append("\(Int(rh.rounded()))% RH")
        } else {
            parts.append("Target \(Int(humidor.targetRH))%")
        }
        return parts.joined(separator: " · ")
    }

    private var valueCents: Int {
        switch appState.valuationBasis {
        case .market: return humidor.marketValueCents(prices: appState.prices)
        case .cost: return humidor.costBasisCents()
        }
    }
}

struct InventoryRow: View {
    let item: InventoryItemEntity
    let unitCents: Int

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            CigarThumbnail(brand: item.brand, photoData: item.photoData, size: 52)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayName)
                    .font(HumidorFont.body(.body, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                    .lineLimit(2)

                if !item.vitola.isEmpty {
                    Text(item.vitola)
                        .font(HumidorFont.body(.subheadline))
                        .foregroundStyle(HumidorTheme.mist)
                        .lineLimit(1)
                }

                if let size = item.sizeLabel {
                    Text(size)
                        .font(HumidorFont.mono(.caption))
                        .foregroundStyle(HumidorTheme.muted)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                Text(item.onHandLabel)
                    .font(HumidorFont.body(.subheadline, weight: .medium))
                    .foregroundStyle(item.quantity == 0 ? HumidorTheme.muted : HumidorTheme.ash)
                    .monospacedDigit()

                if item.smokedCount > 0 {
                    Text(item.smokedLabel)
                        .font(HumidorFont.body(.caption))
                        .foregroundStyle(HumidorTheme.mist)
                        .monospacedDigit()
                }

                Text(MoneyFormat.dollars(unitCents * item.quantity))
                    .font(HumidorFont.mono(.caption))
                    .foregroundStyle(HumidorTheme.mist)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text("\(MoneyFormat.dollars(unitCents, precise: true))/pc")
                    .font(HumidorFont.body(.caption2))
                    .foregroundStyle(HumidorTheme.muted)
                    .monospacedDigit()
            }
        }
        .padding(HumidorTheme.cardPadding)
        .background(HumidorCardBackground())
        .opacity(item.quantity == 0 ? 0.72 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        var parts = [item.displayName, item.subtitle, item.onHandLabel]
        if item.smokedCount > 0 {
            parts.append(item.smokedLabel)
        }
        parts.append(MoneyFormat.dollars(unitCents * item.quantity))
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
