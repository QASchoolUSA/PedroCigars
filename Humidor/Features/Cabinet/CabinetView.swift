import SwiftUI
import SwiftData

struct CabinetView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var auth: AuthService
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \HumidorEntity.createdAt) private var humidors: [HumidorEntity]
    @State private var showCreate = false
    @State private var appear = false
    @State private var pendingDelete: HumidorEntity?

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                        if !humidors.isEmpty {
                            PortfolioHero(
                                title: "Collection worth",
                                valueCents: appState.portfolioValueCents(humidors: humidors),
                                stickCount: appState.stickCount(humidors: humidors),
                                subtitle: appState.valuationBasis.displayName
                            )
                            .humidorStaggerAppear(index: 0, appear: appear, reduceMotion: reduceMotion)
                        }

                        VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
                            SectionHeader(title: "Humidors", actionTitle: "New") {
                                showCreate = true
                            }

                            if humidors.isEmpty {
                                EmptyStateView(
                                    title: "Cabinet is empty",
                                    message: "Create a humidor, then add sticks by scan, photo, or search.",
                                    glyph: .cabinet,
                                    actionTitle: "Create humidor"
                                ) {
                                    HumidorHaptics.light()
                                    showCreate = true
                                }
                            } else {
                                LazyVStack(spacing: HumidorTheme.rowGap) {
                                    ForEach(Array(humidors.enumerated()), id: \.element.id) { index, humidor in
                                        NavigationLink {
                                            HumidorDetailView(humidor: humidor)
                                        } label: {
                                            HumidorRow(humidor: humidor)
                                        }
                                        .buttonStyle(HumidorPressStyle())
                                        .contextMenu {
                                            Button("Delete", role: .destructive) {
                                                pendingDelete = humidor
                                            }
                                        }
                                        .humidorStaggerAppear(index: index + 1, appear: appear, reduceMotion: reduceMotion)
                                    }
                                }
                            }
                        }

                        NavigationLink {
                            PairingsView()
                        } label: {
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Pairings")
                                        .font(HumidorFont.body(.subheadline, weight: .medium))
                                        .foregroundStyle(HumidorTheme.ash)
                                    Text("CHC bar, book pairings, and calendar recommendations")
                                        .font(HumidorFont.body(.caption))
                                        .foregroundStyle(HumidorTheme.muted)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(HumidorTheme.muted)
                            }
                            .padding(HumidorTheme.cardPadding)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(HumidorCardBackground(radius: HumidorTheme.panelRadius))
                        }
                        .buttonStyle(HumidorPressStyle())
                    }
                    .padding(HumidorTheme.pagePadding)
                }
            }
            .navigationTitle("Cabinet")
            .navigationBarTitleDisplayMode(.inline)
            .humidorPrincipalTitle("Cabinet")
            .humidorNavigationChrome()
            .sheet(isPresented: $showCreate) {
                HumidorEditorView()
            }
            .confirmationDialog(
                "Delete this humidor?",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete humidor", role: .destructive) {
                    if let humidor = pendingDelete {
                        modelContext.delete(humidor)
                        try? modelContext.save()
                        appState.refreshBLEWatchList(from: humidors.filter { $0.id != humidor.id })
                    }
                    pendingDelete = nil
                }
                Button("Cancel", role: .cancel) {
                    pendingDelete = nil
                }
            } message: {
                Text("All sticks inside will be removed. This can’t be undone.")
            }
            .onAppear {
                withAnimation(HumidorMotion.appear(reduceMotion: reduceMotion)) { appear = true }
                appState.refreshBLEWatchList(from: humidors)
            }
            .onChange(of: humidors.map(\.sensorPeripheralId)) { _, _ in
                appState.refreshBLEWatchList(from: humidors)
            }
        }
    }

}

struct HumidorRow: View {
    let humidor: HumidorEntity

    var body: some View {
        HStack(spacing: 12) {
            HumidorTypeGlyph(type: humidor.type, size: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text(humidor.name)
                    .font(HumidorFont.body(.body, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                HStack(spacing: 6) {
                    Text(rowSubtitle)
                        .font(HumidorFont.body(.subheadline))
                        .foregroundStyle(HumidorTheme.muted)
                        .lineLimit(1)
                    if climateOffTarget {
                        Circle()
                            .fill(HumidorTheme.warning)
                            .frame(width: 7, height: 7)
                            .accessibilityLabel("Climate off target")
                    }
                }
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(HumidorTheme.muted)
                .accessibilityHidden(true)
        }
        .padding(HumidorTheme.cardPadding)
        .background(HumidorCardBackground())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(humidor.name), \(rowSubtitle)")
    }

    private var climateOffTarget: Bool {
        guard humidor.hasLinkedSensor, let rh = humidor.adjustedRH else { return false }
        return abs(rh - humidor.targetRH) > 2
    }

    private var rowSubtitle: String {
        let count = humidor.stickCount == 1 ? "1 pc" : "\(humidor.stickCount) pcs"
        var parts = [count, humidor.locationDisplayName]
        if humidor.hasLinkedSensor, let rh = humidor.adjustedRH {
            parts.append("\(Int(rh.rounded()))% RH")
        }
        if humidor.hasLinkedSensor, let temp = humidor.adjustedTempF {
            parts.append(String(format: "%.0f°F", temp))
        }
        return parts.joined(separator: " · ")
    }
}
