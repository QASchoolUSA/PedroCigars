import SwiftUI
import SwiftData

struct WorthView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \HumidorEntity.name) private var humidors: [HumidorEntity]

    @AppStorage(WorthLayoutKey.showPulse) private var showPulse = true
    @AppStorage(WorthLayoutKey.showMix) private var showMix = true
    @AppStorage(WorthLayoutKey.showHoldings) private var showHoldings = true
    @AppStorage(WorthLayoutKey.showHumidors) private var showHumidors = true
    @AppStorage(WorthLayoutKey.mixDimension) private var mixDimensionRaw = WorthMixDimension.brand.rawValue
    @AppStorage(WorthLayoutKey.holdingsMode) private var holdingsModeRaw = WorthHoldingsMode.lot.rawValue

    @State private var appear = false
    @State private var barsReady = false
    @State private var selectedItem: InventoryItemEntity?
    @State private var showDisplaySettings = false

    private var mixDimension: WorthMixDimension {
        get { WorthMixDimension(rawValue: mixDimensionRaw) ?? .brand }
        nonmutating set { mixDimensionRaw = newValue.rawValue }
    }

    private var holdingsMode: WorthHoldingsMode {
        get { WorthHoldingsMode(rawValue: holdingsModeRaw) ?? .lot }
        nonmutating set { holdingsModeRaw = newValue.rawValue }
    }

    private var snapshot: WorthSnapshot {
        WorthAnalytics.snapshot(
            humidors: humidors,
            prices: appState.prices,
            basis: appState.valuationBasis
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                        heroSection
                            .humidorStaggerAppear(index: 0, appear: appear, reduceMotion: reduceMotion)

                        basisControl
                            .humidorStaggerAppear(index: 1, appear: appear, reduceMotion: reduceMotion)

                        if humidors.isEmpty || snapshot.stickCount == 0 {
                            emptyCollection
                                .humidorStaggerAppear(index: 2, appear: appear, reduceMotion: reduceMotion)
                        } else {
                            if showPulse, !snapshot.pulse.isEmpty {
                                pulseSection
                                    .humidorStaggerAppear(index: 2, appear: appear, reduceMotion: reduceMotion)
                            }
                            if showMix {
                                mixSection
                                    .humidorStaggerAppear(index: 3, appear: appear, reduceMotion: reduceMotion)
                            }
                            if showHoldings {
                                holdingsSection
                                    .humidorStaggerAppear(index: 4, appear: appear, reduceMotion: reduceMotion)
                            }
                            if showHumidors {
                                humidorsSection
                                    .humidorStaggerAppear(index: 5, appear: appear, reduceMotion: reduceMotion)
                            }
                        }

                        Text("Market figures come from cached retail and auction data. Override a stick on its detail screen.")
                            .font(HumidorFont.body(.caption))
                            .foregroundStyle(HumidorTheme.muted)
                    }
                    .padding(HumidorTheme.pagePadding)
                    .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: showPulse)
                    .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: showMix)
                    .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: showHoldings)
                    .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: showHumidors)
                }
            }
            .navigationTitle("Worth")
            .navigationBarTitleDisplayMode(.inline)
            .humidorPrincipalTitle("Worth")
            .humidorNavigationChrome()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        HumidorHaptics.light()
                        showDisplaySettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .foregroundStyle(HumidorTheme.mist)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Display options")
                }
            }
            .sheet(item: $selectedItem) { item in
                CigarDetailView(item: item)
            }
            .sheet(isPresented: $showDisplaySettings) {
                WorthDisplaySettingsSheet()
            }
            .onAppear {
                withAnimation(HumidorMotion.appear(reduceMotion: reduceMotion)) { appear = true }
                armBars()
            }
            .onChange(of: appState.valuationBasis) { _, _ in
                armBars()
            }
            .onChange(of: mixDimensionRaw) { _, _ in
                armBars()
            }
        }
    }

    // MARK: - Hero

    private var heroSection: some View {
        let snap = snapshot
        return VStack(alignment: .leading, spacing: 16) {
            PortfolioHero(
                title: "Portfolio",
                valueCents: snap.displayCents,
                stickCount: snap.stickCount,
                subtitle: appState.valuationBasis.displayName,
                smokedCount: snap.smokedCount
            )

            if snap.stickCount > 0 {
                HStack(spacing: 0) {
                    heroMetric(
                        label: "Avg / stick",
                        value: MoneyFormat.dollars(snap.averageUnitCents)
                    )
                    heroDivider
                    heroMetric(
                        label: "Coverage",
                        value: snap.coverageLabel
                    )
                    if let gain = snap.gainLossLabel {
                        heroDivider
                        heroMetric(
                            label: "Vs cost",
                            value: gain,
                            tone: snap.gainLossTone
                        )
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
                .background(HumidorCardBackground())
                .animation(HumidorMotion.appear(reduceMotion: reduceMotion), value: appState.valuationBasis)
            }
        }
    }

    private func heroMetric(
        label: String,
        value: String,
        tone: WorthSnapshot.GainTone = .neutral
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(HumidorFont.body(.caption))
                .foregroundStyle(HumidorTheme.muted)
            Text(value)
                .font(HumidorFont.mono(.subheadline))
                .foregroundStyle(toneColor(tone))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private var heroDivider: some View {
        Rectangle()
            .fill(HumidorTheme.hairline)
            .frame(width: 1)
            .padding(.vertical, 12)
    }

    private func toneColor(_ tone: WorthSnapshot.GainTone) -> Color {
        switch tone {
        case .up: return HumidorTheme.success
        case .down: return HumidorTheme.danger
        case .neutral: return HumidorTheme.ash
        }
    }

    // MARK: - Basis

    private var basisControl: some View {
        HumidorSegmentedControl(
            options: [
                (.market, "Market"),
                (.cost, "Cost")
            ],
            selection: $appState.valuationBasis
        )
    }

    private var emptyCollection: some View {
        EmptyStateView(
            title: "Nothing to value yet",
            message: "Add humidors and sticks to see portfolio estimates, mix, and holdings.",
            glyph: .worth,
            actionTitle: "Open Cabinet"
        ) {
            appState.selectedTab = .cabinet
        }
    }

    // MARK: - Pulse

    private var pulseSection: some View {
        VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
            SectionHeader(title: "Pulse")

            HStack(spacing: 0) {
                ForEach(Array(snapshot.pulse.enumerated()), id: \.element.id) { index, insight in
                    if index > 0 {
                        Rectangle()
                            .fill(HumidorTheme.hairline)
                            .frame(width: 1)
                            .padding(.vertical, 16)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(insight.label)
                            .font(HumidorFont.body(.caption))
                            .foregroundStyle(HumidorTheme.muted)
                        Text(insight.value)
                            .font(HumidorFont.mono(.title3, weight: .medium))
                            .foregroundStyle(HumidorTheme.ash)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(insight.detail)
                            .font(HumidorFont.body(.caption))
                            .foregroundStyle(HumidorTheme.mist)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                    .accessibilityElement(children: .combine)
                }
            }
            .background(HumidorCardBackground(radius: HumidorTheme.panelRadius, material: true))
        }
    }

    // MARK: - Mix

    private var mixSection: some View {
        let slices = WorthAnalytics.slices(for: mixDimension, in: snapshot)

        return VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
            SectionHeader(title: "Mix")

            HumidorSegmentedControl(
                options: WorthMixDimension.allCases.map { ($0, $0.title) },
                selection: Binding(
                    get: { mixDimension },
                    set: { mixDimension = $0 }
                )
            )

            if slices.isEmpty {
                Text("Add sticks to see how value is distributed.")
                    .font(HumidorFont.body(.subheadline))
                    .foregroundStyle(HumidorTheme.mist)
                    .padding(HumidorTheme.cardPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HumidorCardBackground())
            } else {
                VStack(spacing: HumidorTheme.rowGap) {
                    ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                        mixRow(slice, index: index)
                    }
                }
            }
        }
    }

    private func mixRow(_ slice: WorthSnapshot.Slice, index: Int) -> some View {
        let fraction = barsReady ? CGFloat(slice.fraction) : 0
        let pct = Int((slice.fraction * 100).rounded())

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(slice.title)
                    .font(HumidorFont.body(.subheadline, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(MoneyFormat.dollars(slice.valueCents))
                    .font(HumidorFont.mono(.subheadline))
                    .foregroundStyle(HumidorTheme.ash)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(HumidorTheme.smoke)
                    Capsule()
                        .fill(HumidorTheme.brass.opacity(index == 0 ? 1 : 0.72))
                        .frame(width: max(barsReady ? 8 : 0, geo.size.width * fraction))
                }
            }
            .frame(height: 6)

            HStack {
                Text(slice.stickCount == 1 ? "1 stick" : "\(slice.stickCount) sticks")
                Spacer()
                Text("\(pct)%")
            }
            .font(HumidorFont.body(.caption))
            .foregroundStyle(HumidorTheme.muted)
            .monospacedDigit()
        }
        .padding(HumidorTheme.cardPadding)
        .background(HumidorCardBackground())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(slice.title), \(MoneyFormat.dollars(slice.valueCents)), \(pct) percent")
    }

    // MARK: - Holdings

    private var holdingsSection: some View {
        let rows = holdingsMode == .lot ? snapshot.topByLot : snapshot.topByUnit

        return VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
            SectionHeader(title: "Holdings")

            HumidorSegmentedControl(
                options: WorthHoldingsMode.allCases.map { ($0, $0.title) },
                selection: Binding(
                    get: { holdingsMode },
                    set: { holdingsMode = $0 }
                )
            )

            if rows.isEmpty {
                EmptyStateView(
                    title: "No sticks yet",
                    message: "Add cigars to see per-stick estimates here.",
                    glyph: .add,
                    actionTitle: "Add a stick"
                ) {
                    appState.openAdd()
                }
            } else {
                VStack(spacing: HumidorTheme.rowGap) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, entry in
                        holdingRow(entry, index: index)
                    }
                }
                .animation(HumidorMotion.appear(reduceMotion: reduceMotion), value: appState.valuationBasis)
                .animation(HumidorMotion.appear(reduceMotion: reduceMotion), value: holdingsModeRaw)
            }
        }
    }

    private func holdingRow(_ entry: WorthSnapshot.Holding, index: Int) -> some View {
        let primary = holdingsMode == .lot
            ? MoneyFormat.dollars(entry.lotCents)
            : MoneyFormat.dollars(entry.unitCents)
        let secondary: String = {
            if holdingsMode == .lot {
                return "\(entry.item.quantityLabel) · \(MoneyFormat.dollars(entry.unitCents))/pc"
            }
            return "\(entry.item.quantityLabel) · \(entry.item.humidor?.name ?? "")"
        }()

        return Button {
            selectedItem = entry.item
        } label: {
            HStack(spacing: 12) {
                CigarThumbnail(
                    brand: entry.item.brand,
                    photoData: entry.item.photoData,
                    size: 44
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.item.displayName)
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(HumidorTheme.ash)
                        .lineLimit(1)
                    Text(secondary)
                        .font(HumidorFont.body(.caption))
                        .foregroundStyle(HumidorTheme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(primary)
                    .font(HumidorFont.mono(.subheadline))
                    .foregroundStyle(HumidorTheme.ash)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .padding(HumidorTheme.cardPadding)
            .background(HumidorCardBackground())
        }
        .buttonStyle(HumidorPressStyle())
        .humidorStaggerAppear(index: index, appear: appear, reduceMotion: reduceMotion)
    }

    // MARK: - Humidors

    private var humidorsSection: some View {
        VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
            SectionHeader(title: "Humidors", actionTitle: "Refresh") {
                Task { await appState.refreshPrices(modelContext: modelContext) }
            }

            if snapshot.humidors.isEmpty {
                EmptyStateView(
                    title: "No humidors",
                    message: "Add a humidor in Cabinet to place value by box.",
                    glyph: .worth,
                    actionTitle: "Open Cabinet"
                ) {
                    appState.selectedTab = .cabinet
                }
            } else {
                VStack(spacing: HumidorTheme.rowGap) {
                    ForEach(Array(snapshot.humidors.enumerated()), id: \.element.id) { index, slice in
                        humidorWorthRow(slice, index: index)
                    }
                }
                .animation(HumidorMotion.appear(reduceMotion: reduceMotion), value: appState.valuationBasis)
            }
        }
    }

    private func humidorWorthRow(_ slice: WorthSnapshot.HumidorSlice, index: Int) -> some View {
        let fraction = barsReady ? CGFloat(slice.fraction) : 0

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(slice.name)
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(HumidorTheme.ash)
                    Text(slice.stickCount == 1 ? "1 stick" : "\(slice.stickCount) sticks")
                        .font(HumidorFont.body(.caption))
                        .foregroundStyle(HumidorTheme.muted)
                }
                Spacer(minLength: 8)
                Text(MoneyFormat.dollars(slice.valueCents))
                    .font(HumidorFont.mono(.subheadline))
                    .foregroundStyle(HumidorTheme.ash)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(HumidorTheme.smoke)
                    Capsule()
                        .fill(HumidorTheme.brass)
                        .frame(width: max(barsReady ? 8 : 0, geo.size.width * fraction))
                }
            }
            .frame(height: 6)
            .accessibilityLabel("\(slice.name) share of portfolio")
        }
        .padding(HumidorTheme.cardPadding)
        .background(HumidorCardBackground())
        .humidorStaggerAppear(index: index, appear: appear, reduceMotion: reduceMotion)
    }

    // MARK: - Motion

    private func armBars() {
        barsReady = false
        DispatchQueue.main.async {
            withAnimation(HumidorMotion.bar(reduceMotion: reduceMotion)) {
                barsReady = true
            }
        }
    }
}
