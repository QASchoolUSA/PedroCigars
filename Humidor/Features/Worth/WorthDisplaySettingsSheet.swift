import SwiftUI

/// Calm toggle sheet — choose which Worth sections appear.
struct WorthDisplaySettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage(WorthLayoutKey.showPulse) private var showPulse = true
    @AppStorage(WorthLayoutKey.showMix) private var showMix = true
    @AppStorage(WorthLayoutKey.showHoldings) private var showHoldings = true
    @AppStorage(WorthLayoutKey.showHumidors) private var showHumidors = true

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Display")
                                .font(HumidorFont.display(.title3, weight: .medium))
                                .foregroundStyle(HumidorTheme.ash)
                            Text("Portfolio stays at the top. Turn sections on or off to keep Worth focused.")
                                .font(HumidorFont.body(.subheadline))
                                .foregroundStyle(HumidorTheme.mist)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        VStack(spacing: 0) {
                            toggleRow(
                                title: "Pulse",
                                subtitle: "Quick collection signals",
                                isOn: $showPulse
                            )
                            rowDivider
                            toggleRow(
                                title: "Mix",
                                subtitle: "Value by brand, origin, or band",
                                isOn: $showMix
                            )
                            rowDivider
                            toggleRow(
                                title: "Holdings",
                                subtitle: "Top sticks by lot or unit",
                                isOn: $showHoldings
                            )
                            rowDivider
                            toggleRow(
                                title: "Humidors",
                                subtitle: "Where value lives",
                                isOn: $showHumidors
                            )
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 4)
                        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius, material: true))

                        Button {
                            HumidorHaptics.light()
                            showPulse = true
                            showMix = true
                            showHoldings = true
                            showHumidors = true
                        } label: {
                            Text("Reset to defaults")
                                .font(HumidorFont.body(.subheadline, weight: .medium))
                                .foregroundStyle(HumidorTheme.brass)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(HumidorTheme.pagePadding)
                }
            }
            .navigationTitle("Worth layout")
            .navigationBarTitleDisplayMode(.inline)
            .humidorPrincipalTitle("Worth layout")
            .humidorNavigationChrome()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        HumidorHaptics.light()
                        dismiss()
                    }
                    .foregroundStyle(HumidorTheme.brass)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var rowDivider: some View {
        Divider().background(HumidorTheme.hairline)
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(HumidorFont.body(.body, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                Text(subtitle)
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(HumidorTheme.muted)
            }
            .padding(.vertical, 12)
        }
        .tint(HumidorTheme.brass)
        .padding(.horizontal, 12)
        .sensoryFeedback(.selection, trigger: isOn.wrappedValue)
    }
}
