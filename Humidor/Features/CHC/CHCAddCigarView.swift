import SwiftUI
import SwiftData
import UIKit
import Vision
import VisionKit

struct CHCAddCigarView: View {
    @ObservedObject var store: CHCNotebookStore
    var onClose: () -> Void

    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext

    @State private var step: Step = .choose
    @State private var method: CaptureMethod?
    @State private var candidates: [CigarMatchCandidate] = []
    @State private var selected: CatalogCigar?
    @State private var searchText = ""
    @State private var quantity = 1
    @State private var bandImage: UIImage?
    @State private var ocrHint = ""
    @State private var showScanner = false
    @State private var showBandCamera = false
    @State private var showLibrary = false
    @State private var libraryImage: UIImage?
    @State private var isReadingPhoto = false
    @State private var manualName = ""
    @State private var manualCategory = ""
    @State private var typedBarcode = ""
    @State private var placedName = ""
    @State private var placedQuantity = 1
    @State private var incremented = false
    @State private var errorMessage: String?
    @State private var showLiveScan = false

    private var english: Bool { store.isEnglish }

    private enum Step {
        case choose, confirm, place, success
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CHCTheme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        content
                    }
                    .padding(16)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .chcNavigationChrome()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(CHCCopy.t("Cerrar", "Close", english: english), action: onClose)
                }
            }
            .sheet(isPresented: $showScanner) {
                BarcodeScannerView.supported { code in
                    showScanner = false
                    handleBarcode(code)
                }
            }
            .sheet(isPresented: $showBandCamera) {
                BandPhotoCaptureView { result in
                    showBandCamera = false
                    handleBandPhoto(result)
                }
            }
            .sheet(isPresented: $showLibrary) {
                ImagePicker(image: $libraryImage, sourceType: .photoLibrary)
            }
            .onChange(of: libraryImage) { _, image in
                guard let image else { return }
                Task { await readLibraryPhoto(image) }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var title: String {
        switch step {
        case .choose: return CHCCopy.t("Añadir cigarro", "Add cigar", english: english)
        case .confirm: return CHCCopy.t("Confirmar", "Confirm", english: english)
        case .place: return CHCCopy.t("Cantidad", "Quantity", english: english)
        case .success: return CHCCopy.t("Añadido", "Added", english: english)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .choose: chooseSection
        case .confirm: confirmSection
        case .place: placeSection
        case .success: successSection
        }
    }

    private var chooseSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(CHCCopy.t(
                "Escanea el código, fotografía la anilla o busca el nombre. Confirmas cada coincidencia.",
                "Scan the barcode, photograph the ring, or search the name. You confirm every match.",
                english: english
            ))
            .font(HumidorFont.body(.body))
            .foregroundStyle(CHCTheme.muted)

            methodRow(
                title: CHCCopy.t("Escanear código", "Scan barcode", english: english),
                subtitle: CHCCopy.t("UPC de la caja o el celofán", "Box or sleeve UPC", english: english),
                icon: "barcode.viewfinder"
            ) { showScanner = true }

            methodRow(
                title: CHCCopy.t("Fotografiar la anilla", "Photograph the ring", english: english),
                subtitle: CHCCopy.t("Cámara, con la anilla de frente", "Camera, band facing the lens", english: english),
                icon: "camera.viewfinder"
            ) { showBandCamera = true }

            methodRow(
                title: CHCCopy.t("Elegir foto de la anilla", "Choose a ring photo", english: english),
                subtitle: CHCCopy.t("Desde la fototeca", "From your photo library", english: english),
                icon: "photo.on.rectangle"
            ) { showLibrary = true }

            if LiveCaptureScanner.isSupported {
                methodRow(
                    title: CHCCopy.t("Leer anilla o código en vivo", "Live ring or barcode", english: english),
                    subtitle: CHCCopy.t("Toca el texto o el código detectado", "Tap detected text or a barcode", english: english),
                    icon: "text.viewfinder"
                ) { showLiveScan = true }
            }

            methodRow(
                title: CHCCopy.t("Buscar en el catálogo", "Search catalog", english: english),
                subtitle: CHCCopy.t("Marca, línea o vitola", "Brand, line, or vitola", english: english),
                icon: "magnifyingglass"
            ) {
                method = .search
            }

            methodRow(
                title: CHCCopy.t("Escribir a mano", "Enter manually", english: english),
                subtitle: CHCCopy.t("Cuando nada coincide", "When nothing matches", english: english),
                icon: "square.and.pencil"
            ) {
                method = .manual
            }

            CHCField(
                title: CHCCopy.t("O escribe el código", "Or type the barcode", english: english),
                text: $typedBarcode,
                keyboard: .numberPad
            )
            CHCButton(title: CHCCopy.t("Buscar código", "Look up barcode", english: english)) {
                handleBarcode(typedBarcode)
            }
            .disabled(typedBarcode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if method == .search {
                CHCField(
                    title: CHCCopy.t("Marca, línea, vitola", "Brand, line, vitola", english: english),
                    text: $searchText
                )
                .onChange(of: searchText) { _, value in
                    candidates = appState.identity.resolveSearch(value)
                }
                candidateList
            }

            if method == .manual {
                CHCField(title: CHCCopy.t("Nombre / vitola", "Name / vitola", english: english), text: $manualName)
                CHCField(
                    title: CHCCopy.t("Origen / categoría", "Origin / category", english: english),
                    text: $manualCategory
                )
                CHCButton(title: CHCCopy.t("Continuar", "Continue", english: english), kind: .primary) {
                    selected = CatalogCigar(
                        brand: manualName.trimmingCharacters(in: .whitespacesAndNewlines),
                        line: "",
                        vitola: ""
                    )
                    method = .manual
                    step = .place
                }
                .disabled(manualName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if isReadingPhoto {
                ProgressView(CHCCopy.t("Leyendo la anilla…", "Reading the ring…", english: english))
                    .tint(CHCTheme.gold)
            }
            if let errorMessage {
                CHCNotice(text: errorMessage)
            }
        }
        .fullScreenCover(isPresented: $showLiveScan) {
            LiveCaptureScanner { payload in
                showLiveScan = false
                handleLiveCapture(payload)
            } onCancel: {
                showLiveScan = false
            }
        }
    }

    private var confirmSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(CHCCopy.t(
                "La precisión sale de tu confirmación.",
                "Accuracy comes from your confirmation.",
                english: english
            ))
            .font(HumidorFont.body(.body))
            .foregroundStyle(CHCTheme.muted)

            if let bandImage {
                Image(uiImage: bandImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel(CHCCopy.t("Foto de la anilla", "Ring photo", english: english))
            }
            if !ocrHint.isEmpty {
                Text(ocrHint)
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(CHCTheme.muted)
            }
            if candidates.isEmpty {
                CHCEmpty(text: CHCCopy.t(
                    "Sin coincidencias. Prueba otra foto, código o búsqueda.",
                    "No matches. Try another photo, barcode, or search.",
                    english: english
                ))
            } else {
                candidateList
            }
            CHCButton(title: CHCCopy.t("Atrás", "Back", english: english)) {
                step = .choose
            }
        }
    }

    private var placeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(selectedName)
                .font(HumidorFont.display(.title2, weight: .regular))
                .foregroundStyle(CHCTheme.text)
            if let selected, method != .manual {
                Text(selected.subtitle)
                    .font(HumidorFont.body(.subheadline))
                    .foregroundStyle(CHCTheme.muted)
            }
            Stepper(value: $quantity, in: 1...100) {
                Text("\(CHCCopy.t("Cantidad", "Quantity", english: english)): \(quantity)")
                    .font(HumidorFont.body(.body, weight: .medium))
                    .foregroundStyle(CHCTheme.text)
            }
            .tint(CHCTheme.gold)
            CHCButton(title: CHCCopy.t("Añadir al humidor", "Add to humidor", english: english), kind: .primary) {
                placeCigar()
            }
            CHCButton(title: CHCCopy.t("Atrás", "Back", english: english)) {
                step = method == .manual ? .choose : .confirm
            }
        }
    }

    private var successSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(CHCTheme.gold)
                .accessibilityHidden(true)
            Text(placedName)
                .font(HumidorFont.display(.title, weight: .regular))
                .foregroundStyle(CHCTheme.text)
            Text(
                incremented
                    ? CHCCopy.t("Cantidad actualizada · \(placedQuantity)", "Quantity updated · \(placedQuantity)", english: english)
                    : CHCCopy.t("\(placedQuantity) en el humidor", "\(placedQuantity) in the humidor", english: english)
            )
            .font(HumidorFont.body(.body))
            .foregroundStyle(CHCTheme.muted)
            CHCButton(title: CHCCopy.t("Listo", "Done", english: english), kind: .primary, action: onClose)
            CHCButton(title: CHCCopy.t("Añadir otro", "Add another", english: english)) {
                reset()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
    }

    private var candidateList: some View {
        VStack(spacing: 8) {
            ForEach(candidates.prefix(8)) { candidate in
                Button {
                    selected = candidate.cigar
                    if !ocrHint.isEmpty {
                        appState.identity.learnAlias(ocrHint, cigarId: candidate.cigar.id, modelContext: modelContext)
                    }
                    step = .place
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(candidate.cigar.displayName)
                                .font(HumidorFont.body(.body, weight: .semibold))
                                .foregroundStyle(CHCTheme.text)
                            Text(candidate.cigar.subtitle)
                                .font(HumidorFont.body(.caption))
                                .foregroundStyle(CHCTheme.muted)
                            Text(candidate.reason)
                                .font(HumidorFont.body(.caption2))
                                .foregroundStyle(CHCTheme.gold)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(CHCTheme.muted)
                    }
                    .padding(14)
                    .background(CHCTheme.panel)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(CHCTheme.line, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var selectedName: String {
        if method == .manual {
            return manualName.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let selected else { return "" }
        let vitola = selected.vitola.trimmingCharacters(in: .whitespacesAndNewlines)
        if vitola.isEmpty { return selected.displayName }
        return "\(selected.displayName) \(vitola)"
    }

    private func methodRow(title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundStyle(CHCTheme.gold)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(HumidorFont.body(.body, weight: .semibold))
                        .foregroundStyle(CHCTheme.text)
                    Text(subtitle)
                        .font(HumidorFont.body(.caption))
                        .foregroundStyle(CHCTheme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CHCTheme.muted)
            }
            .padding(14)
            .frame(minHeight: 44)
            .background(CHCTheme.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(CHCTheme.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }

    private func handleBarcode(_ code: String) {
        let cleaned = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        method = .barcode
        errorMessage = nil
        candidates = appState.identity.resolveBarcode(cleaned)
        if candidates.isEmpty {
            errorMessage = CHCCopy.t(
                "Ese código no está en el catálogo. Busca el nombre o escríbelo.",
                "That barcode is not in the catalog. Search the name or enter it by hand.",
                english: english
            )
            step = .confirm
        } else {
            step = .confirm
        }
    }

    private func handleBandPhoto(_ result: BandPhotoCaptureResult) {
        method = .photo
        bandImage = result.image
        ocrHint = result.texts.joined(separator: " ")
        candidates = appState.identity.resolveBandPhoto(
            texts: result.texts,
            image: result.image,
            modelContext: modelContext
        )
        if result.texts.isEmpty {
            errorMessage = CHCCopy.t(
                "No se leyó texto; se usó la coincidencia visual.",
                "No text was read; visual match was used.",
                english: english
            )
        } else {
            errorMessage = nil
        }
        step = .confirm
    }

    private func handleLiveCapture(_ payload: LiveCapturePayload) {
        switch payload {
        case .barcode(let code):
            handleBarcode(code)
        case .text(let texts):
            method = .photo
            ocrHint = texts.joined(separator: " ")
            candidates = appState.identity.resolvePhotoOCR(texts, modelContext: modelContext)
            step = .confirm
        }
    }

    @MainActor
    private func readLibraryPhoto(_ image: UIImage) async {
        isReadingPhoto = true
        defer {
            isReadingPhoto = false
            libraryImage = nil
        }
        guard let cgImage = image.cgImage else { return }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            let texts = (request.results ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .filter { $0.count >= 2 }
            handleBandPhoto(BandPhotoCaptureResult(texts: texts, image: image))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func placeCigar() {
        let name = selectedName
        guard !name.isEmpty else { return }
        let category = method == .manual
            ? manualCategory
            : (selected?.country ?? "")
        let result = store.addCigar(name: name, category: category, quantity: quantity)
        placedName = result.item.name
        placedQuantity = Int(result.item.quantity) ?? quantity
        incremented = result.incremented
        step = .success
    }

    private func reset() {
        step = .choose
        method = nil
        candidates = []
        selected = nil
        searchText = ""
        quantity = 1
        bandImage = nil
        ocrHint = ""
        manualName = ""
        manualCategory = ""
        typedBarcode = ""
        placedName = ""
        placedQuantity = 1
        incremented = false
        errorMessage = nil
    }
}

enum LiveCapturePayload {
    case barcode(String)
    case text([String])
}

/// Live camera that can read a cigar barcode or ring text. Simulator uses the photo and barcode fallbacks.
struct LiveCaptureScanner: View {
    var onCapture: (LiveCapturePayload) -> Void
    var onCancel: () -> Void

    static var isSupported: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        LiveCaptureScannerController(onCapture: onCapture, onCancel: onCancel)
            .ignoresSafeArea()
    }
}

private struct LiveCaptureScannerController: UIViewControllerRepresentable {
    var onCapture: (LiveCapturePayload) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> UINavigationController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(), .text()],
            qualityLevel: .balanced,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        scanner.title = "Scan"
        let nav = UINavigationController(rootViewController: scanner)
        nav.navigationBar.prefersLargeTitles = false
        scanner.navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { _ in
                context.coordinator.cancel()
            }
        )
        scanner.navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Use text",
            primaryAction: UIAction { _ in
                context.coordinator.useCollectedText()
            }
        )
        return nav
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {
        guard let scanner = uiViewController.topViewController as? DataScannerViewController else { return }
        if !scanner.isScanning {
            try? scanner.startScanning()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture, onCancel: onCancel)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCapture: (LiveCapturePayload) -> Void
        let onCancel: () -> Void
        private var handled = false
        private var texts: [String] = []

        init(onCapture: @escaping (LiveCapturePayload) -> Void, onCancel: @escaping () -> Void) {
            self.onCapture = onCapture
            self.onCancel = onCancel
        }

        func cancel() {
            onCancel()
        }

        func useCollectedText() {
            guard !handled, !texts.isEmpty else { return }
            handled = true
            onCapture(.text(texts))
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            handle(item)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .text(let text) = item {
                    let value = text.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                    if value.count >= 2, !texts.contains(value) {
                        texts.append(value)
                    }
                }
                if case .barcode = item {
                    handle(item)
                    return
                }
            }
        }

        private func handle(_ item: RecognizedItem) {
            guard !handled else { return }
            switch item {
            case .barcode(let barcode):
                guard let payload = barcode.payloadStringValue else { return }
                handled = true
                onCapture(.barcode(payload))
            case .text(let text):
                let value = text.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                guard value.count >= 2 else { return }
                handled = true
                onCapture(.text([value]))
            @unknown default:
                break
            }
        }
    }
}
