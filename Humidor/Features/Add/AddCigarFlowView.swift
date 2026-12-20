import SwiftUI
import SwiftData
import UIKit

enum AddStep: Equatable {
    case capture
    case confirm
    case place
    case success
}

struct AddCigarFlowView: View {
    var presentedAsSheet: Bool = false

    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \HumidorEntity.name) private var humidors: [HumidorEntity]

    @State private var step: AddStep = .capture
    @State private var method: CaptureMethod? = nil
    @State private var candidates: [CigarMatchCandidate] = []
    @State private var selected: CatalogCigar?
    @State private var ocrHint: String = ""
    @State private var bandImage: UIImage?
    @State private var cutoutImage: UIImage?
    @State private var isCuttingOut = false
    @State private var searchText = ""
    @State private var quantity = 1
    @State private var selectedHumidorId: UUID?
    @State private var purchasePriceText = ""
    @State private var showScanner = false
    @State private var showCamera = false
    @State private var manualBrand = ""
    @State private var manualLine = ""
    @State private var manualVitola = ""
    @State private var placedHumidorName = ""
    @State private var placedName = ""
    @State private var placedQuantity = 1
    @State private var placedBrand = ""
    @State private var placedPhotoData: Data?

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                        if step != .success {
                            stepHeader
                        }

                        stepContent
                            .id(step)
                            .transition(stepTransition)
                    }
                    .padding(HumidorTheme.pagePadding)
                    .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: step)
                }
            }
            .navigationTitle("Add")
            .navigationBarTitleDisplayMode(.inline)
            .humidorPrincipalTitle("Add")
            .humidorNavigationChrome()
            .toolbar {
                if presentedAsSheet {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") {
                            resetFlow()
                            appState.closeAdd()
                            dismiss()
                        }
                        .foregroundStyle(HumidorTheme.mist)
                    }
                }
            }
            .sheet(isPresented: $showScanner) {
                BarcodeScannerView.supported { code in
                    showScanner = false
                    handleBarcode(code)
                }
            }
            .sheet(isPresented: $showCamera) {
                BandPhotoCaptureView { result in
                    showCamera = false
                    handleBandPhoto(result)
                }
            }
            .onAppear {
                if selectedHumidorId == nil {
                    selectedHumidorId = appState.addPreferredHumidorId ?? humidors.first?.id
                }
            }
        }
    }

    private var stepTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        )
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .capture:
            captureSection
        case .confirm:
            confirmSection
        case .place:
            placeSection
        case .success:
            successSection
        }
    }

    private var stepHeader: some View {
        HStack(spacing: 0) {
            stepLabel("Capture", active: step == .capture, done: step != .capture)
            stepDivider(done: step != .capture)
            stepLabel("Confirm", active: step == .confirm, done: step == .place || step == .success)
            stepDivider(done: step == .place || step == .success)
            stepLabel("Place", active: step == .place, done: step == .success)
        }
        .font(HumidorFont.body(.subheadline, weight: .medium))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(stepAccessibility), of three")
    }

    private var stepAccessibility: String {
        switch step {
        case .capture: return "Capture"
        case .confirm: return "Confirm"
        case .place, .success: return "Place"
        }
    }

    private func stepLabel(_ title: String, active: Bool, done: Bool) -> some View {
        Text(title)
            .foregroundStyle(active ? HumidorTheme.ash : (done ? HumidorTheme.mist : HumidorTheme.muted))
            .padding(.vertical, 4)
    }

    private func stepDivider(done: Bool) -> some View {
        Rectangle()
            .fill(done ? HumidorTheme.brass.opacity(0.5) : HumidorTheme.hairline)
            .frame(height: 1)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
    }

    private var captureSection: some View {
        VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
            Text("How are you adding this stick?")
                .font(HumidorFont.display(.title2, weight: .medium))
                .foregroundStyle(HumidorTheme.ash)

            VStack(spacing: HumidorTheme.rowGap) {
                captureRow(
                    title: "Scan barcode",
                    subtitle: "Box or sleeve UPC",
                    icon: "barcode.viewfinder",
                    method: .barcode
                ) { showScanner = true }

                captureRow(
                    title: "Photo band",
                    subtitle: "Identify from the band",
                    icon: "camera",
                    method: .photo
                ) { showCamera = true }

                captureRow(
                    title: "Search catalog",
                    subtitle: "Brand, line, or vitola",
                    icon: "magnifyingglass",
                    method: .search
                ) { method = .search }

                captureRow(
                    title: "Enter manually",
                    subtitle: "When nothing matches",
                    icon: "square.and.pencil",
                    method: .manual
                ) { method = .manual }
            }

            if method == .search {
                TextField("Brand, line, vitola", text: $searchText)
                    .humidorField()
                    .onChange(of: searchText) { _, value in
                        candidates = appState.identity.resolveSearch(value)
                    }

                candidateList
            }

            if method == .manual {
                manualForm
            }
        }
    }

    private var confirmSection: some View {
        VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
            Text("Confirm the match")
                .font(HumidorFont.display(.title2, weight: .medium))
                .foregroundStyle(HumidorTheme.ash)
            Text("Accuracy comes from your confirmation — never assigned silently.")
                .font(HumidorFont.body(.subheadline))
                .foregroundStyle(HumidorTheme.mist)

            if method == .photo {
                photoPreview(height: 120, caption: nil)
                if isCuttingOut {
                    Text("Lifting stick from background…")
                        .font(HumidorFont.body(.caption))
                        .foregroundStyle(HumidorTheme.muted)
                }
                if !ocrHint.isEmpty {
                    Text("OCR: \(ocrHint)")
                        .font(HumidorFont.body(.caption))
                        .foregroundStyle(HumidorTheme.muted)
                        .lineLimit(2)
                }
            }

            if candidates.isEmpty {
                EmptyStateView(
                    title: "No matches",
                    message: "Try another photo, barcode, or search — or enter it by hand.",
                    glyph: .empty,
                    actionTitle: "Back to capture"
                ) { goTo(.capture) }
            } else {
                candidateList
            }

            Button("Back") { goTo(.capture) }
                .buttonStyle(SecondaryButtonStyle())
        }
    }

    private var placeSection: some View {
        VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
            if let selected {
                VStack(alignment: .leading, spacing: 8) {
                    Text(selected.displayName)
                        .font(HumidorFont.display(.title2, weight: .medium))
                        .foregroundStyle(HumidorTheme.ash)
                    Text(selected.subtitle)
                        .font(HumidorFont.body(.subheadline))
                        .foregroundStyle(HumidorTheme.mist)

                    if method == .photo {
                        if bandImage != nil || cutoutImage != nil {
                            photoPreview(height: 72, caption: cutoutImage != nil ? "Cutout ready" : "Band confirmed")
                        } else {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(HumidorTheme.brass, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                                .frame(height: 56)
                                .overlay {
                                    Text("Band confirmed")
                                        .font(HumidorFont.body(.subheadline, weight: .medium))
                                        .foregroundStyle(HumidorTheme.brass)
                                }
                        }
                    }

                    if let price = appState.prices[selected.id] {
                        HStack(spacing: 10) {
                            Text("Est. \(MoneyFormat.dollars(price.priceCents, precise: true))/stick")
                                .font(HumidorFont.mono(.subheadline))
                                .foregroundStyle(HumidorTheme.brass)
                            ConfidenceBadge(confidence: price.confidence)
                        }
                    }
                }
            }

            if humidors.isEmpty {
                EmptyStateView(
                    title: "Create a humidor first",
                    message: "Every stick needs a home.",
                    glyph: .cabinet,
                    actionTitle: "Open Cabinet"
                ) {
                    finishAndGoCabinet()
                }
            } else {
                formRow("Humidor") {
                    Picker("Humidor", selection: Binding(
                        get: { selectedHumidorId ?? humidors[0].id },
                        set: { selectedHumidorId = $0 }
                    )) {
                        ForEach(humidors, id: \.id) { humidor in
                            Text(humidor.name).tag(humidor.id)
                        }
                    }
                    .labelsHidden()
                    .tint(HumidorTheme.brass)
                }

                formRow("Quantity") {
                    QuantityEditor(value: $quantity, range: 1...100)
                }

                TextField("Purchase price / stick (optional)", text: $purchasePriceText)
                    .keyboardType(.decimalPad)
                    .humidorField()

                Button("Add to humidor") {
                    HumidorHaptics.light()
                    placeCigar()
                }
                .buttonStyle(BrassButtonStyle())
                .disabled(selected == nil)
            }
        }
    }

    private func formRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title)
                .font(HumidorFont.body(.body))
                .foregroundStyle(HumidorTheme.ash)
            Spacer()
            content()
        }
        .padding(HumidorTheme.cardPadding)
        .background(HumidorCardBackground())
    }

    private var successSection: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 24)

            PlacedCigarShowcase(
                brand: placedBrand.isEmpty ? placedName : placedBrand,
                photoData: placedPhotoData
            )

            VStack(spacing: 12) {
                Text("Placed")
                    .font(HumidorFont.display(.largeTitle, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)

                Rectangle()
                    .fill(HumidorTheme.brass)
                    .frame(width: HumidorTheme.brassRuleWidth, height: HumidorTheme.brassRuleHeight)
                    .clipShape(Capsule())

                Text(placedName)
                    .font(HumidorFont.body(.body, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                    .multilineTextAlignment(.center)

                Text("\(placedQuantity) pcs · \(placedHumidorName)")
                    .font(HumidorFont.body(.subheadline))
                    .foregroundStyle(HumidorTheme.mist)
            }

            Button("Back to cabinet") {
                HumidorHaptics.success()
                finishAndGoCabinet()
            }
            .buttonStyle(BrassButtonStyle())

            Button("Add another") {
                HumidorHaptics.light()
                resetFlow()
            }
            .buttonStyle(SecondaryButtonStyle())

            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity)
    }

    private var candidateList: some View {
        VStack(spacing: HumidorTheme.rowGap) {
            ForEach(candidates.prefix(8)) { candidate in
                Button {
                    selected = candidate.cigar
                    if !ocrHint.isEmpty {
                        appState.identity.learnAlias(ocrHint, cigarId: candidate.cigar.id, modelContext: modelContext)
                    }
                    goTo(.place)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(candidate.cigar.displayName)
                                .font(HumidorFont.body(.subheadline, weight: .medium))
                                .foregroundStyle(HumidorTheme.ash)
                            Text(candidate.cigar.subtitle)
                                .font(HumidorFont.body(.caption))
                                .foregroundStyle(HumidorTheme.muted)
                            MatchReasonChips(reason: candidate.reason)
                        }
                        Spacer(minLength: 8)
                        Text(String(format: "%.0f%%", min(candidate.score, 1) * 100))
                            .font(HumidorFont.mono(.subheadline))
                            .foregroundStyle(HumidorTheme.mist)
                            .monospacedDigit()
                    }
                    .padding(HumidorTheme.cardPadding)
                    .background(HumidorCardBackground())
                }
                .buttonStyle(HumidorPressStyle())
            }
        }
    }

    private var manualForm: some View {
        VStack(spacing: 10) {
            field("Brand", text: $manualBrand)
            field("Line / blend", text: $manualLine)
            field("Vitola", text: $manualVitola)
            Button("Continue") {
                let cigar = CatalogCigar(
                    brand: manualBrand.trimmingCharacters(in: .whitespacesAndNewlines),
                    line: manualLine.trimmingCharacters(in: .whitespacesAndNewlines),
                    vitola: manualVitola.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "Custom"
                        : manualVitola.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                selected = cigar
                method = .manual
                goTo(.place)
            }
            .buttonStyle(BrassButtonStyle())
            .disabled(manualBrand.isEmpty || manualLine.isEmpty)
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .humidorField()
    }

    private func captureRow(
        title: String,
        subtitle: String,
        icon: String,
        method: CaptureMethod,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            self.method = method
            HumidorHaptics.selection()
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(self.method == method ? HumidorTheme.brass : HumidorTheme.mist)
                    .frame(width: 28, alignment: .center)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(HumidorTheme.ash)
                    Text(subtitle)
                        .font(HumidorFont.body(.caption))
                        .foregroundStyle(HumidorTheme.muted)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(HumidorTheme.muted)
            }
            .padding(HumidorTheme.cardPadding)
            .background(HumidorCardBackground(raised: self.method == method))
            .overlay(
                RoundedRectangle(cornerRadius: HumidorTheme.cardRadius, style: .continuous)
                    .stroke(
                        self.method == method ? HumidorTheme.brass.opacity(0.4) : .clear,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(HumidorPressStyle())
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }

    private func goTo(_ next: AddStep) {
        withAnimation(HumidorMotion.page(reduceMotion: reduceMotion)) {
            step = next
        }
    }

    private func handleBarcode(_ code: String) {
        method = .barcode
        candidates = appState.identity.resolveBarcode(code)
        // Always confirm when more than one hit; single hit can place after confirm-less skip only when unambiguous.
        if candidates.count == 1 {
            selected = candidates[0].cigar
            goTo(.place)
        } else {
            goTo(.confirm)
        }
    }

    private func handleBandPhoto(_ result: BandPhotoCaptureResult) {
        method = .photo
        bandImage = result.image
        cutoutImage = nil
        ocrHint = result.texts.joined(separator: " ")
        candidates = appState.identity.resolveBandPhoto(
            texts: result.texts,
            image: result.image,
            modelContext: modelContext
        )
        startCutoutIfNeeded()
        goTo(.confirm)
    }

    private func startCutoutIfNeeded() {
        guard let bandImage else { return }
        isCuttingOut = true
        cutoutImage = nil
        Task {
            let prepared = await CigarCutoutService.prepareDisplayPhoto(from: bandImage)
            await MainActor.run {
                // Only keep a distinct cutout when Vision actually lifted a subject (alpha).
                if CigarPhotoStore.hasTransparency(prepared) {
                    cutoutImage = prepared
                } else {
                    cutoutImage = nil
                }
                isCuttingOut = false
            }
        }
    }

    @ViewBuilder
    private func photoPreview(height: CGFloat, caption: String?) -> some View {
        let display = cutoutImage ?? bandImage
        let isCutout = cutoutImage != nil
        ZStack {
            RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [HumidorTheme.smoke, HumidorTheme.walnut],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let display {
                if isCutout {
                    Image(uiImage: display)
                        .resizable()
                        .scaledToFit()
                        .padding(10)
                        .shadow(color: Color.black.opacity(0.4), radius: 6, y: 2)
                } else {
                    Image(uiImage: display)
                        .resizable()
                        .scaledToFill()
                }
            }

            if isCuttingOut {
                ProgressView()
                    .tint(HumidorTheme.brass)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                .stroke(
                    caption != nil ? HumidorTheme.brass.opacity(0.45) : HumidorTheme.hairline,
                    lineWidth: 1
                )
        )
        .overlay(alignment: .bottomLeading) {
            if let caption {
                Text(caption)
                    .font(HumidorFont.body(.caption, weight: .medium))
                    .foregroundStyle(HumidorTheme.brass)
                    .padding(8)
                    .background(HumidorTheme.ink.opacity(0.72))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(8)
            }
        }
    }

    private func placeCigar() {
        guard let selected,
              let humidorId = selectedHumidorId ?? humidors.first?.id,
              let humidor = humidors.first(where: { $0.id == humidorId })
        else { return }

        let purchaseCents: Int? = {
            guard let value = Double(purchasePriceText), value > 0 else { return nil }
            return Int((value * 100).rounded())
        }()

        let cigar = selected
        let qty = quantity
        let capture = method ?? .manual
        let rawPhoto = bandImage
        let readyCutout = cutoutImage
        let stillCutting = isCuttingOut && readyCutout == nil

        Task {
            var photoSource = readyCutout ?? rawPhoto
            if stillCutting, let rawPhoto {
                let prepared = await CigarCutoutService.prepareDisplayPhoto(from: rawPhoto)
                if CigarPhotoStore.hasTransparency(prepared) {
                    photoSource = prepared
                }
            }
            let photoData = photoSource.flatMap { CigarPhotoStore.storageData(from: $0) }

            await MainActor.run {
                let item = InventoryItemEntity(
                    cigar: cigar,
                    quantity: qty,
                    purchasePriceCents: purchaseCents,
                    photoData: photoData,
                    captureMethod: capture,
                    humidor: humidor
                )
                modelContext.insert(item)
                humidor.updatedAt = .now
                try? modelContext.save()

                placedName = cigar.displayName
                placedBrand = cigar.brand
                placedHumidorName = humidor.name
                placedQuantity = qty
                placedPhotoData = photoData
                HumidorHaptics.success()
                goTo(.success)
            }
        }
    }

    private func finishAndGoCabinet() {
        resetFlow()
        appState.closeAdd()
        appState.selectedTab = .cabinet
        if presentedAsSheet {
            dismiss()
        }
    }

    private func resetFlow() {
        step = .capture
        candidates = []
        selected = nil
        searchText = ""
        quantity = 1
        purchasePriceText = ""
        manualBrand = ""
        manualLine = ""
        manualVitola = ""
        ocrHint = ""
        bandImage = nil
        cutoutImage = nil
        isCuttingOut = false
        method = nil
        placedName = ""
        placedBrand = ""
        placedHumidorName = ""
        placedQuantity = 1
        placedPhotoData = nil
    }
}

/// Premium placed-stick hero: cutout or photo on walnut, sealed with the H mark.
private struct PlacedCigarShowcase: View {
    let brand: String
    var photoData: Data?

    private var cutout: Bool {
        CigarPhotoStore.hasTransparency(data: photoData)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            HumidorTheme.smoke,
                            HumidorTheme.walnut,
                            HumidorTheme.smoke.opacity(0.92)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let image = CigarPhotoStore.image(from: photoData) {
                if cutout {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(28)
                        .shadow(color: Color.black.opacity(0.5), radius: 14, y: 6)
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            } else {
                Text(String(brand.prefix(1)).uppercased())
                    .font(HumidorFont.display(56, weight: .medium))
                    .foregroundStyle(HumidorTheme.brass.opacity(0.85))
            }

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    ReadySealIllustration()
                        .scaleEffect(0.42)
                        .frame(width: 52, height: 52)
                        .padding(16)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                .stroke(HumidorTheme.brass.opacity(0.28), lineWidth: 1)
        )
        .accessibilityLabel("Placed cigar photo")
    }
}

private struct MatchReasonChips: View {
    let reason: String

    var body: some View {
        let parts = reason
            .split(separator: "+")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        HStack(spacing: 6) {
            ForEach(parts, id: \.self) { part in
                Text(part)
                    .font(HumidorFont.mono(.caption2))
                    .foregroundStyle(HumidorTheme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(HumidorTheme.smoke)
                    )
            }
        }
    }
}
