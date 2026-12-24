import SwiftUI
import SwiftData
import UIKit

struct CigarDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @Query(sort: \HumidorEntity.name) private var humidors: [HumidorEntity]
    @Bindable var item: InventoryItemEntity

    @State private var purchaseText = ""
    @State private var notes = ""
    @State private var showPhotoSource = false
    @State private var showPicker = false
    @State private var pickerSource: UIImagePickerController.SourceType = .photoLibrary
    @State private var pickedImage: UIImage?
    @State private var isProcessingPhoto = false

    private var purchaseCents: Int? {
        cents(from: purchaseText) ?? item.purchasePriceCents
    }

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                        CigarHeroPhoto(
                            brand: item.brand,
                            photoData: item.photoData,
                            isProcessing: isProcessingPhoto
                        ) {
                            showPhotoSource = true
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text(item.displayName)
                                .font(HumidorFont.display(.title, weight: .medium))
                                .foregroundStyle(HumidorTheme.ash)
                            if !item.vitola.isEmpty {
                                Text(item.vitola)
                                    .font(HumidorFont.body(.body))
                                    .foregroundStyle(HumidorTheme.mist)
                            }
                            HStack(spacing: 8) {
                                if let size = item.sizeLabel {
                                    Text(size)
                                }
                                if let country = item.country {
                                    Text(country)
                                }
                            }
                            .font(HumidorFont.body(.subheadline))
                            .foregroundStyle(HumidorTheme.muted)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Your price")
                                .font(HumidorFont.body(.caption, weight: .medium))
                                .foregroundStyle(HumidorTheme.muted)

                            if let cents = purchaseCents, cents > 0 {
                                Text(MoneyFormat.dollars(cents, precise: true))
                                    .font(HumidorFont.display(.title, weight: .medium))
                                    .foregroundStyle(HumidorTheme.ash)
                                    .monospacedDigit()
                                    .contentTransition(.numericText())

                                Rectangle()
                                    .fill(HumidorTheme.brass)
                                    .frame(width: 32, height: 2)
                                    .clipShape(Capsule())

                                if item.quantity > 1 {
                                    Text("\(MoneyFormat.dollars(cents * item.quantity, precise: true)) for \(item.onHandLabel)")
                                        .font(HumidorFont.body(.subheadline))
                                        .foregroundStyle(HumidorTheme.mist)
                                        .monospacedDigit()
                                }
                            } else {
                                Text("Not set")
                                    .font(HumidorFont.display(.title3, weight: .medium))
                                    .foregroundStyle(HumidorTheme.muted)
                                Text("Add what you paid per stick below.")
                                    .font(HumidorFont.body(.subheadline))
                                    .foregroundStyle(HumidorTheme.mist)
                            }
                        }
                        .padding(HumidorTheme.cardPadding)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius, material: true))

                        pairingsBlock

                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("On hand")
                                    .font(HumidorFont.body(.body))
                                    .foregroundStyle(HumidorTheme.ash)
                                Spacer()
                                QuantityEditor(
                                    value: $item.quantity,
                                    range: 0...500,
                                    accessibilityLabel: "On hand"
                                )
                            }

                            HStack {
                                Text("Smoked")
                                    .font(HumidorFont.body(.body))
                                    .foregroundStyle(HumidorTheme.ash)
                                Spacer()
                                Text(item.smokedLabel)
                                    .font(HumidorFont.body(.subheadline, weight: .medium))
                                    .foregroundStyle(HumidorTheme.mist)
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityValue(item.smokedLabel)

                            TextField("Price / pc (USD)", text: $purchaseText)
                                .keyboardType(.decimalPad)
                                .humidorField()

                            TextField("Notes", text: $notes, axis: .vertical)
                                .lineLimit(3...6)
                                .humidorField()

                            if humidors.count > 1 {
                                Picker("Humidor", selection: Binding(
                                    get: { item.humidor?.id },
                                    set: { id in
                                        item.humidor = humidors.first { $0.id == id }
                                    }
                                )) {
                                    ForEach(humidors, id: \.id) { humidor in
                                        Text(humidor.name).tag(Optional(humidor.id))
                                    }
                                }
                                .tint(HumidorTheme.brass)
                            }
                        }

                        HStack(spacing: 12) {
                            Button("Mark smoked") {
                                guard item.markSmoked() else { return }
                                save()
                                let detail = [item.line, item.vitola]
                                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                    .filter { !$0.isEmpty }
                                    .joined(separator: " · ")
                                appState.celebrateSmoke(
                                    displayName: item.brand.isEmpty ? item.displayName : item.brand,
                                    detail: detail.isEmpty ? nil : detail
                                )
                            }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(item.quantity == 0)
                            .opacity(item.quantity == 0 ? 0.45 : 1)

                            Button("Save") { save(); dismiss() }
                                .buttonStyle(BrassButtonStyle())
                        }
                    }
                    .padding(HumidorTheme.pagePadding)
                }
            }
            .navigationTitle("Cigar")
            .navigationBarTitleDisplayMode(.inline)
            .humidorNavigationChrome()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .confirmationDialog("Cigar photo", isPresented: $showPhotoSource, titleVisibility: .visible) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Take photo") {
                        pickerSource = .camera
                        showPicker = true
                    }
                }
                Button("Choose from library") {
                    pickerSource = .photoLibrary
                    showPicker = true
                }
                if item.photoData != nil {
                    Button("Remove photo", role: .destructive) {
                        item.photoData = nil
                        try? modelContext.save()
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(isPresented: $showPicker) {
                ImagePicker(image: $pickedImage, sourceType: pickerSource)
            }
            .onChange(of: pickedImage) { _, image in
                guard let image else { return }
                pickedImage = nil
                isProcessingPhoto = true
                Task {
                    let data = await CigarPhotoStore.preparedStorageData(from: image)
                    await MainActor.run {
                        item.photoData = data
                        item.updatedAt = .now
                        item.remoteSynced = false
                        try? modelContext.save()
                        isProcessingPhoto = false
                    }
                }
            }
            .onAppear {
                notes = item.notes
                if let purchase = item.purchasePriceCents {
                    purchaseText = String(format: "%.2f", Double(purchase) / 100)
                }
                if item.overridePriceCents != nil {
                    item.overridePriceCents = nil
                    try? modelContext.save()
                }
            }
        }
    }

    private var pairingsBlock: some View {
        let catalog = CatalogService.shared.cigar(id: item.cigarId)
        let pairings = CigarPairingService.shared.pairings(
            brand: item.brand,
            line: item.line,
            vitola: item.vitola,
            wrapper: item.wrapper,
            country: item.country,
            strength: catalog?.strength,
            limit: 6
        )
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Pairings")
                    .font(HumidorFont.body(.caption, weight: .medium))
                    .foregroundStyle(HumidorTheme.muted)
                Spacer(minLength: 8)
                NavigationLink("CHC bar") {
                    PairingsView()
                }
                .font(HumidorFont.body(.caption, weight: .medium))
                .foregroundStyle(HumidorTheme.brass)
            }
            Text("Drinks that sit with this cigar — scotch, cognac, rum, and similar.")
                .font(HumidorFont.body(.subheadline))
                .foregroundStyle(HumidorTheme.mist)

            ForEach(pairings) { pairing in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(pairing.drink)
                            .font(HumidorFont.body(.subheadline, weight: .medium))
                            .foregroundStyle(HumidorTheme.ash)
                        Spacer(minLength: 8)
                        Text(pairing.category)
                            .font(HumidorFont.body(.caption))
                            .foregroundStyle(HumidorTheme.brass)
                    }
                    Text(pairing.note)
                        .font(HumidorFont.body(.caption))
                        .foregroundStyle(HumidorTheme.mist)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Text(pairing.sourceLabel)
                        if let score = pairing.score, let scale = pairing.scale {
                            Text(String(format: "%.1f / %.0f", score, scale))
                                .monospacedDigit()
                        }
                        if let format = pairing.format, !format.isEmpty {
                            Text(format)
                        }
                    }
                    .font(HumidorFont.body(.caption2))
                    .foregroundStyle(HumidorTheme.muted)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(HumidorTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius))
    }

    private func save() {
        item.notes = notes
        item.purchasePriceCents = cents(from: purchaseText)
        item.overridePriceCents = nil
        item.updatedAt = .now
        try? modelContext.save()
    }

    private func cents(from text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Double(trimmed), value >= 0 else { return nil }
        return Int((value * 100).rounded())
    }
}
