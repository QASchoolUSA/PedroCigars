import Foundation
import SwiftData
import UIKit

/// Hybrid ID pipeline: barcode → OCR + visual → search → confirm.
public struct CigarIdentityPipeline: Sendable {
    private let catalog: CatalogService
    private let visual: VisualFingerprintService

    public init(
        catalog: CatalogService = .shared,
        visual: VisualFingerprintService = VisualFingerprintService()
    ) {
        self.catalog = catalog
        self.visual = visual
    }

    public func resolveBarcode(_ code: String) -> [CigarMatchCandidate] {
        catalog.resolveBarcode(code)
    }

    public func resolvePhotoOCR(_ texts: [String], modelContext: ModelContext? = nil) -> [CigarMatchCandidate] {
        let aliases = loadAliases(modelContext: modelContext)
        return catalog.resolveOCRTexts(texts, aliases: aliases)
    }

    /// OCR + optional Core ML visual match from the same band photo.
    public func resolveBandPhoto(
        texts: [String],
        image: UIImage?,
        modelContext: ModelContext? = nil
    ) -> [CigarMatchCandidate] {
        let ocr = resolvePhotoOCR(texts, modelContext: modelContext)
        let visualMatches: [CigarMatchCandidate]
        if let image {
            visualMatches = visual.matchImage(image, catalog: catalog)
        } else {
            visualMatches = []
        }
        let hint = texts.joined(separator: " ")
        return visual.mergeCandidates(ocr: ocr, visual: visualMatches, ocrHint: hint)
    }

    public func resolveSearch(_ query: String) -> [CigarMatchCandidate] {
        catalog.search(query)
    }

    public func rankVisually(
        candidates: [CigarMatchCandidate],
        embeddingHint: String?
    ) -> [CigarMatchCandidate] {
        visual.reRank(candidates: candidates, hint: embeddingHint)
    }

    public var visualAssistStatus: String {
        visual.modelAvailabilityMessage
    }

    public func learnAlias(_ rawText: String, cigarId: UUID, modelContext: ModelContext) {
        let normalized = rawText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return }
        let alias = AliasEntity(rawText: normalized, cigarId: cigarId)
        modelContext.insert(alias)
        try? modelContext.save()
    }

    private func loadAliases(modelContext: ModelContext?) -> [String: UUID] {
        guard let modelContext else { return [:] }
        let descriptor = FetchDescriptor<AliasEntity>()
        let aliases = (try? modelContext.fetch(descriptor)) ?? []
        var map: [String: UUID] = [:]
        for alias in aliases {
            map[alias.rawText] = alias.cigarId
        }
        return map
    }
}
