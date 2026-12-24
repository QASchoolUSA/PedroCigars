import SwiftUI
import VisionKit

struct BarcodeScannerView: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    func makeUIViewController(context: Context) -> UINavigationController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode()],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        scanner.title = "Scan barcode"

        let nav = UINavigationController(rootViewController: scanner)
        nav.navigationBar.prefersLargeTitles = false
        let close = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak scanner] _ in
                scanner?.dismiss(animated: true)
            }
        )
        scanner.navigationItem.leftBarButtonItem = close
        return nav
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {
        guard let scanner = uiViewController.topViewController as? DataScannerViewController else { return }
        if !scanner.isScanning {
            try? scanner.startScanning()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var handled = false

        init(onCode: @escaping (String) -> Void) {
            self.onCode = onCode
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            guard case .barcode(let barcode) = item, let payload = barcode.payloadStringValue, !handled else { return }
            handled = true
            onCode(payload)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !handled else { return }
            for item in addedItems {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                    handled = true
                    onCode(payload)
                    return
                }
            }
        }
    }
}

/// Simulator / unsupported-device fallback with demo UPCs.
struct BarcodeScannerView_Fallback: View {
    var onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private let demos = [
        ("081470201145", "Padron 1964"),
        ("089830210011", "Arturo Fuente OpusX"),
        ("076650123463", "Liga Privada No. 9"),
        ("076650123500", "Plasencia Alma Fuerte")
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                CHCTheme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Choose a demo barcode")
                            .font(HumidorFont.body(.subheadline))
                            .foregroundStyle(CHCTheme.muted)

                        VStack(spacing: HumidorTheme.rowGap) {
                            ForEach(demos, id: \.0) { code, label in
                                Button {
                                    onCode(code)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(label)
                                                .font(HumidorFont.body(.subheadline, weight: .medium))
                                                .foregroundStyle(CHCTheme.text)
                                            Text(code)
                                                .font(HumidorFont.mono(.caption))
                                                .foregroundStyle(CHCTheme.muted)
                                        }
                                        Spacer()
                                        Image(systemName: "barcode")
                                            .foregroundStyle(CHCTheme.gold)
                                    }
                                    .padding(14)
                                    .background(CHCTheme.panel)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(CHCTheme.line, lineWidth: 1)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(HumidorPressStyle())
                            }
                        }
                    }
                    .padding(HumidorTheme.pagePadding)
                }
            }
            .navigationTitle("Scan")
            .navigationBarTitleDisplayMode(.inline)
            .chcNavigationChrome()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

extension BarcodeScannerView {
    @ViewBuilder
    static func supported(onCode: @escaping (String) -> Void) -> some View {
        if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
            BarcodeScannerView(onCode: onCode)
        } else {
            BarcodeScannerView_Fallback(onCode: onCode)
        }
    }
}
