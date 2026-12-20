import Foundation
import CoreML
import UIKit
import Vision

/// On-device visual matching for cigar bands.
/// Prefers a bundled `CigarBandEmbedding` Core ML model (Create ML image classifier
/// or embedding multi-array). Falls back to OCR-token re-ranking when absent.
public struct VisualFingerprintService: Sendable {
    public struct GalleryEntry: Codable, Sendable {
        public var cigarId: UUID
        public var brand: String
        public var line: String
        public var vitola: String
        public var imageCount: Int?
        public var embeddings: [[Double]]
    }

    public struct GalleryFile: Codable, Sendable {
        public var version: Int
        public var modelName: String?
        public var embeddingDim: Int?
        public var note: String?
        public var entries: [GalleryEntry]
    }

    private let gallery: GalleryFile
    private let hasCoreMLModel: Bool

    public init() {
        self.gallery = Self.loadGallery()
        self.hasCoreMLModel = Self.bundledModelURL() != nil
    }

    public var modelAvailabilityMessage: String {
        if hasCoreMLModel {
            return "Core ML band embedding loaded"
        }
        if !gallery.entries.isEmpty {
            return "Gallery ready (\(gallery.entries.count) SKUs) — add CigarBandEmbedding.mlmodel to enable visual match"
        }
        return "Heuristic visual assist active — train & add CigarBandEmbedding.mlmodel for production embeddings"
    }

    public func embeddingHint(fromOCRTexts texts: [String]) -> String {
        texts.joined(separator: " ")
    }

    public func reRank(
        candidates: [CigarMatchCandidate],
        hint: String?
    ) -> [CigarMatchCandidate] {
        guard let hint = hint?.lowercased(), !hint.isEmpty else { return candidates }

        let tokens = Set(hint.split { !$0.isLetter }.map { String($0).lowercased() }.filter { $0.count > 2 })
        return candidates.map { candidate in
            let brandTokens = Set(candidate.cigar.brand.lowercased().split(separator: " ").map(String.init))
            let lineTokens = Set(candidate.cigar.line.lowercased().split(separator: " ").map(String.init))
            let overlap = tokens.intersection(brandTokens.union(lineTokens)).count
            let boost = Double(overlap) * 0.15
            return CigarMatchCandidate(
                cigar: candidate.cigar,
                score: min(1.0, candidate.score + boost),
                reason: overlap > 0 ? combinedReason(candidate.reason, "OCR assist") : candidate.reason
            )
        }
        .sorted { $0.score > $1.score }
    }

    /// Rank catalog cigars from a band photo using Core ML (classifier and/or embedding).
    public func matchImage(
        _ image: UIImage,
        catalog: CatalogService,
        limit: Int = 8
    ) -> [CigarMatchCandidate] {
        guard let cgImage = image.cgImage else { return [] }

        var byID: [UUID: CigarMatchCandidate] = [:]

        for candidate in classifyWithCoreML(cgImage: cgImage, catalog: catalog, limit: limit) {
            byID[candidate.cigar.id] = candidate
        }

        if let embedding = embedWithCoreML(cgImage: cgImage) {
            for entry in gallery.entries {
                guard let cigar = catalog.cigar(id: entry.cigarId) else { continue }
                let sims = entry.embeddings.map { cosineSimilarity(embedding, $0) }
                guard let best = sims.max(), best > 0.35 else { continue }
                let visual = CigarMatchCandidate(
                    cigar: cigar,
                    score: min(0.99, best),
                    reason: "Visual match"
                )
                if let existing = byID[cigar.id] {
                    byID[cigar.id] = CigarMatchCandidate(
                        cigar: cigar,
                        score: min(1.0, max(existing.score, visual.score)),
                        reason: combinedReason(existing.reason, visual.reason)
                    )
                } else {
                    byID[cigar.id] = visual
                }
            }
        }

        return byID.values.sorted { $0.score > $1.score }.prefix(limit).map { $0 }
    }

    public func mergeCandidates(
        ocr: [CigarMatchCandidate],
        visual: [CigarMatchCandidate],
        ocrHint: String?
    ) -> [CigarMatchCandidate] {
        var map: [UUID: CigarMatchCandidate] = [:]

        for candidate in ocr {
            map[candidate.cigar.id] = candidate
        }

        for candidate in visual {
            if let existing = map[candidate.cigar.id] {
                let score = min(1.0, max(existing.score, candidate.score) + 0.08)
                map[candidate.cigar.id] = CigarMatchCandidate(
                    cigar: candidate.cigar,
                    score: score,
                    reason: combinedReason(existing.reason, candidate.reason)
                )
            } else {
                map[candidate.cigar.id] = candidate
            }
        }

        var merged = Array(map.values)
        if let ocrHint, !ocrHint.isEmpty {
            merged = reRank(candidates: merged, hint: ocrHint)
        }
        return merged.sorted { $0.score > $1.score }
    }

    // MARK: - Core ML

    private func classifyWithCoreML(
        cgImage: CGImage,
        catalog: CatalogService,
        limit: Int
    ) -> [CigarMatchCandidate] {
        guard let request = makeVisionRequest() else { return [] }
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }

        let observations = (request.results as? [VNClassificationObservation]) ?? []
        var results: [CigarMatchCandidate] = []

        for obs in observations.prefix(limit) where obs.confidence > 0.05 {
            if let cigar = resolveLabel(obs.identifier, catalog: catalog) {
                results.append(
                    CigarMatchCandidate(
                        cigar: cigar,
                        score: Double(obs.confidence),
                        reason: "Visual match"
                    )
                )
            }
        }
        return results
    }

    private func embedWithCoreML(cgImage: CGImage) -> [Double]? {
        guard let request = makeVisionRequest() else { return nil }
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            guard let feature = request.results?.first as? VNCoreMLFeatureValueObservation,
                  let multi = feature.featureValue.multiArrayValue
            else { return nil }
            return multiArrayToVector(multi)
        } catch {
            return nil
        }
    }

    private func makeVisionRequest() -> VNCoreMLRequest? {
        guard let url = Self.bundledModelURL() else { return nil }
        do {
            let config = MLModelConfiguration()
            config.computeUnits = .all
            let model = try MLModel(contentsOf: url, configuration: config)
            let vnModel = try VNCoreMLModel(for: model)
            let request = VNCoreMLRequest(model: vnModel)
            request.imageCropAndScaleOption = .centerCrop
            return request
        } catch {
            return nil
        }
    }

    private func resolveLabel(_ identifier: String, catalog: CatalogService) -> CatalogCigar? {
        let slugKey = identifier
        if let entry = gallery.entries.first(where: {
            slug($0.brand, $0.line, $0.vitola).caseInsensitiveCompare(slugKey) == .orderedSame
        }) {
            return catalog.cigar(id: entry.cigarId)
        }

        let spaced = identifier.replacingOccurrences(of: "_", with: " ")
        if let entry = gallery.entries.first(where: {
            "\($0.brand) \($0.line) \($0.vitola)".caseInsensitiveCompare(spaced) == .orderedSame
                || "\($0.brand) \($0.line)".caseInsensitiveCompare(spaced) == .orderedSame
        }) {
            return catalog.cigar(id: entry.cigarId)
        }

        return catalog.search(spaced, limit: 1).first?.cigar
    }

    // MARK: - Helpers

    private func cosineSimilarity(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot = 0.0
        var na = 0.0
        var nb = 0.0
        for i in 0..<a.count {
            dot += a[i] * b[i]
            na += a[i] * a[i]
            nb += b[i] * b[i]
        }
        let denom = sqrt(na) * sqrt(nb)
        guard denom > 0 else { return 0 }
        return dot / denom
    }

    private func multiArrayToVector(_ multi: MLMultiArray) -> [Double] {
        let count = multi.count
        var values = [Double](repeating: 0, count: count)
        for i in 0..<count {
            values[i] = multi[i].doubleValue
        }
        return values
    }

    private func combinedReason(_ a: String, _ b: String) -> String {
        let parts = [a, b].flatMap {
            $0.split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        var seen = Set<String>()
        var ordered: [String] = []
        for part in parts where !part.isEmpty {
            let key = part.lowercased()
            if seen.insert(key).inserted {
                ordered.append(part)
            }
        }
        return ordered.joined(separator: " + ")
    }

    private func slug(_ brand: String, _ line: String, _ vitola: String) -> String {
        let raw = "\(brand)_\(line)_\(vitola)"
        let allowed = CharacterSet.alphanumerics
        return String(raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
            .split(separator: "_", omittingEmptySubsequences: true)
            .joined(separator: "_")
    }

    private static func bundledModelURL() -> URL? {
        Bundle.main.url(forResource: "CigarBandEmbedding", withExtension: "mlmodelc")
            ?? Bundle.main.url(forResource: "CigarBandEmbedding", withExtension: "mlmodel")
    }

    private static func loadGallery() -> GalleryFile {
        guard let url = Bundle.main.url(forResource: "CigarBandGallery", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(GalleryFile.self, from: data)
        else {
            return GalleryFile(version: 1, modelName: nil, embeddingDim: nil, note: nil, entries: [])
        }
        return decoded
    }
}
