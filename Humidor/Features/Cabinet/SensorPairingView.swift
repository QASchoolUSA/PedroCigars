import SwiftUI
import SwiftData

struct SensorPairingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @Query(sort: \HumidorEntity.createdAt) private var allHumidors: [HumidorEntity]

    @Bindable var humidor: HumidorEntity
    @State private var scanTimedOut = false

    private var showEmptyResult: Bool {
        scanTimedOut && appState.bleClimate.discovered.isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()
                VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
                    Text("Stand near your humidor with Bluetooth on. Nearby Govee hygrometers (H5074, H5075, H5100 and similar) appear below even if the Govee app already sees them.")
                        .font(HumidorFont.body(.subheadline))
                        .foregroundStyle(HumidorTheme.mist)

                    if let message = appState.bleClimate.statusMessage, !message.isEmpty {
                        Text(message)
                            .font(HumidorFont.body(.subheadline, weight: .medium))
                            .foregroundStyle(HumidorTheme.warning)
                    }

                    if appState.bleClimate.discovered.isEmpty {
                        if showEmptyResult {
                            EmptyStateView(
                                title: "No sensors found",
                                message: "Move closer, check the battery, and scan again.",
                                systemImage: "antenna.radiowaves.left.and.right.slash",
                                actionTitle: "Scan again"
                            ) {
                                HumidorHaptics.light()
                                beginScan()
                            }
                        } else {
                            VStack(spacing: 12) {
                                ProgressView()
                                    .tint(HumidorTheme.brass)
                                Text(appState.bleClimate.isScanning ? "Scanning…" : "Starting Bluetooth…")
                                    .font(HumidorFont.body(.subheadline))
                                    .foregroundStyle(HumidorTheme.mist)
                            }
                            .frame(maxWidth: .infinity, minHeight: 180)
                        }
                    } else {
                        ScrollView {
                            LazyVStack(spacing: HumidorTheme.rowGap) {
                                ForEach(appState.bleClimate.discovered) { sensor in
                                    Button {
                                        link(sensor)
                                    } label: {
                                        sensorRow(sensor)
                                    }
                                    .buttonStyle(HumidorPressStyle())
                                }
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
                .padding(HumidorTheme.pagePadding)
            }
            .navigationTitle("Add sensor")
            .navigationBarTitleDisplayMode(.inline)
            .humidorNavigationChrome()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                beginScan()
            }
            .onChange(of: appState.bleClimate.discovered.count) { _, count in
                if count > 0 { scanTimedOut = false }
            }
            .onDisappear {
                appState.refreshBLEWatchList(from: allHumidors, stopIfEmpty: true)
            }
        }
    }

    private func beginScan() {
        scanTimedOut = false
        appState.bleClimate.startScanning(pairingMode: true)
        Task {
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if appState.bleClimate.discovered.isEmpty {
                scanTimedOut = true
            }
        }
    }

    private func sensorRow(_ sensor: DiscoveredGoveeSensor) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(sensor.name)
                    .font(HumidorFont.body(.subheadline, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                if let sample = sensor.sample {
                    Text(String(format: "%.0f%% RH · %.0f°F", sample.humidityPercent, sample.temperatureF))
                        .font(HumidorFont.mono(.subheadline))
                        .foregroundStyle(HumidorTheme.mist)
                        .monospacedDigit()
                } else {
                    Text("Signal \(sensor.rssi) dBm")
                        .font(HumidorFont.body(.subheadline))
                        .foregroundStyle(HumidorTheme.muted)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(HumidorTheme.muted)
        }
        .padding(HumidorTheme.cardPadding)
        .background(HumidorCardBackground())
    }

    private func link(_ sensor: DiscoveredGoveeSensor) {
        humidor.linkSensor(
            kind: "govee_h5074",
            peripheralId: sensor.peripheralId,
            displayName: sensor.name
        )
        if let sample = sensor.sample {
            humidor.applyReading(
                rh: sample.humidityPercent,
                tempF: sample.temperatureF,
                batteryPercent: sample.batteryPercent
            )
        }
        try? modelContext.save()
        appState.refreshBLEWatchList(from: allHumidors)
        dismiss()
    }
}

struct SensorSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @Query(sort: \HumidorEntity.createdAt) private var allHumidors: [HumidorEntity]

    @Bindable var humidor: HumidorEntity
    @State private var confirmUnlink = false

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                        settingsBlock(title: "Sensor") {
                            metaRow("Name", value: humidor.sensorDisplayName ?? "—")
                            metaRow("Type", value: humidor.sensorKind ?? "—")
                            if let battery = humidor.lastBatteryPercent {
                                metaRow("Battery", value: "\(battery)%")
                            }
                        }

                        settingsBlock(title: "Calibration") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("RH offset: \(humidor.rhOffset, format: .number.precision(.fractionLength(1)))%")
                                    .font(HumidorFont.body(.subheadline))
                                    .foregroundStyle(HumidorTheme.ash)
                                Slider(value: $humidor.rhOffset, in: -10...10, step: 0.5)
                                    .tint(HumidorTheme.brass)
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Temp offset: \(humidor.tempOffsetF, format: .number.precision(.fractionLength(1)))°F")
                                    .font(HumidorFont.body(.subheadline))
                                    .foregroundStyle(HumidorTheme.ash)
                                Slider(value: $humidor.tempOffsetF, in: -5...5, step: 0.5)
                                    .tint(HumidorTheme.brass)
                            }
                            Text("Use a Boveda calibration kit, then nudge these until the reading matches.")
                                .font(HumidorFont.body(.caption))
                                .foregroundStyle(HumidorTheme.muted)
                        }

                        Button("Unlink sensor", role: .destructive) {
                            confirmUnlink = true
                        }
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(HumidorTheme.danger)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .padding(.vertical, 8)
                    }
                    .padding(HumidorTheme.pagePadding)
                }
            }
            .navigationTitle("Sensor")
            .navigationBarTitleDisplayMode(.inline)
            .humidorNavigationChrome()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        humidor.updatedAt = .now
                        try? modelContext.save()
                        dismiss()
                    }
                    .foregroundStyle(HumidorTheme.brass)
                }
            }
            .confirmationDialog("Unlink this sensor?", isPresented: $confirmUnlink, titleVisibility: .visible) {
                Button("Unlink", role: .destructive) {
                    humidor.unlinkSensor()
                    try? modelContext.save()
                    appState.refreshBLEWatchList(from: allHumidors, stopIfEmpty: true)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Climate readings will stop until you link another sensor.")
            }
        }
    }

    private func settingsBlock<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(HumidorFont.body(.subheadline, weight: .medium))
                .foregroundStyle(HumidorTheme.muted)
            content()
        }
        .padding(HumidorTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius))
    }

    private func metaRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(HumidorFont.body(.subheadline))
                .foregroundStyle(HumidorTheme.mist)
            Spacer()
            Text(value)
                .font(HumidorFont.mono(.subheadline))
                .foregroundStyle(HumidorTheme.ash)
        }
    }
}
