import SwiftUI

/// Shown only when a BLE sensor is already linked to the humidor.
struct ClimateCard: View {
    let humidor: HumidorEntity
    let isLive: Bool
    var onRescan: () -> Void
    var onManageSensor: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Climate")
                    .font(HumidorFont.body(.subheadline, weight: .medium))
                    .foregroundStyle(HumidorTheme.muted)
                Spacer()
                Button {
                    HumidorHaptics.light()
                    onManageSensor()
                } label: {
                    Text("Manage")
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(HumidorTheme.brass)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if humidor.adjustedRH != nil || humidor.adjustedTempF != nil {
                HStack(alignment: .center, spacing: 20) {
                    if let rh = humidor.adjustedRH {
                        RHArcGauge(rh: rh, target: humidor.targetRH)
                            .frame(width: 72, height: 72)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 24) {
                        if let rh = humidor.adjustedRH {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(Int(rh.rounded()))%")
                                    .font(HumidorFont.display(.title, weight: .medium))
                                    .foregroundStyle(HumidorTheme.ash)
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                Text("RH")
                                    .font(HumidorFont.body(.caption))
                                    .foregroundStyle(HumidorTheme.muted)
                            }
                        }
                        if let temp = humidor.adjustedTempF {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(String(format: "%.0f°F", temp))
                                    .font(HumidorFont.display(.title, weight: .medium))
                                    .foregroundStyle(HumidorTheme.ash)
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                Text("Temp")
                                    .font(HumidorFont.body(.caption))
                                    .foregroundStyle(HumidorTheme.muted)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 8, height: 8)
                            .scaleEffect(shouldPulse ? (pulse ? 1.25 : 1) : 1)
                            .opacity(shouldPulse ? (pulse ? 1 : 0.65) : 1)
                        Text(statusHeadline)
                            .font(HumidorFont.body(.subheadline, weight: .medium))
                            .foregroundStyle(HumidorTheme.ash)
                    }
                    Text(statusDetail)
                        .font(HumidorFont.body(.caption))
                        .foregroundStyle(HumidorTheme.mist)

                    if let battery = humidor.lastBatteryPercent {
                        Text("Battery \(battery)%")
                            .font(HumidorFont.mono(.caption2))
                            .foregroundStyle(battery <= 20 ? HumidorTheme.warning : HumidorTheme.muted)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Waiting for a reading")
                        .font(HumidorFont.body(.body, weight: .medium))
                        .foregroundStyle(HumidorTheme.ash)
                    Text("Keep your phone near the humidor. Target \(Int(humidor.targetRH))% RH.")
                        .font(HumidorFont.body(.subheadline))
                        .foregroundStyle(HumidorTheme.mist)
                    Button("Scan now") {
                        HumidorHaptics.light()
                        onRescan()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
        .padding(HumidorTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius, material: true))
        .accessibilityElement(children: .combine)
        .onAppear { startPulseIfNeeded() }
        .onChange(of: isLive) { _, _ in startPulseIfNeeded() }
        .onChange(of: humidor.adjustedRH) { _, _ in
            withAnimation(HumidorMotion.appear(reduceMotion: reduceMotion)) {}
        }
    }

    private var shouldPulse: Bool {
        guard isLive, !reduceMotion, let rh = humidor.adjustedRH else { return false }
        return abs(rh - humidor.targetRH) <= 2
    }

    private func startPulseIfNeeded() {
        guard shouldPulse else {
            pulse = false
            return
        }
        withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
            pulse = true
        }
    }

    private var statusColor: Color {
        guard let rh = humidor.adjustedRH else { return HumidorTheme.muted }
        let delta = abs(rh - humidor.targetRH)
        if !isLive { return HumidorTheme.warning }
        if delta <= 2 { return HumidorTheme.success }
        if delta <= 5 { return HumidorTheme.warning }
        return HumidorTheme.danger
    }

    private var statusHeadline: String {
        if !isLive { return "Signal quiet" }
        guard let rh = humidor.adjustedRH else { return "Climate" }
        let delta = abs(rh - humidor.targetRH)
        return delta <= 2 ? "In range" : "Off target"
    }

    private var statusDetail: String {
        let target = "Target \(Int(humidor.targetRH))% RH"
        if let at = humidor.lastReadingAt {
            let freshness = relativeTime(at)
            if isLive {
                return "\(target) · Updated \(freshness)"
            }
            return "Last seen \(freshness) · Open app near humidor"
        }
        return target
    }

    private func relativeTime(_ date: Date) -> String {
        let seconds = Date().timeIntervalSince(date)
        if seconds < 45 { return "just now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m ago" }
        if seconds < 86_400 { return "\(Int(seconds / 3600))h ago" }
        return "\(Int(seconds / 86_400))d ago"
    }
}
