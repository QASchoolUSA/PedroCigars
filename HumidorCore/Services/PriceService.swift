import Foundation
import SwiftData

public actor PriceService {
    public static let shared = PriceService()

    private var memoryCache: [UUID: MarketPrice] = [:]
    private let catalog: CatalogService

    public init(catalog: CatalogService = .shared) {
        self.catalog = catalog
        self.memoryCache = Self.seedPrices(catalog: catalog)
    }

    public func priceMap() -> [UUID: MarketPrice] {
        memoryCache
    }

    public func price(for cigarId: UUID) -> MarketPrice? {
        memoryCache[cigarId]
    }

    public func refreshFromRemote(baseURL: URL?, anonKey: String?) async {
        guard let baseURL, let anonKey, !anonKey.contains("demo") else {
            // Demo / offline: keep seeded estimates.
            return
        }

        var request = URLRequest(url: baseURL.appendingPathComponent("functions/v1/refresh-prices"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
            let decoded = try JSONDecoder().decode(PriceRefreshResponse.self, from: data)
            for item in decoded.prices {
                memoryCache[item.cigarId] = item
            }
        } catch {
            // Keep local cache on failure.
        }
    }

    public func syncToSwiftData(modelContext: ModelContext) {
        for price in memoryCache.values {
            let cigarId = price.cigarId
            var descriptor = FetchDescriptor<CachedPriceEntity>(
                predicate: #Predicate { $0.cigarId == cigarId }
            )
            descriptor.fetchLimit = 1
            if let existing = try? modelContext.fetch(descriptor).first {
                existing.priceCents = price.priceCents
                existing.source = price.source
                existing.confidence = price.confidence
                existing.observedAt = price.observedAt
            } else {
                modelContext.insert(CachedPriceEntity(from: price))
            }
        }
        try? modelContext.save()
    }

    public func loadFromSwiftData(modelContext: ModelContext) {
        let descriptor = FetchDescriptor<CachedPriceEntity>()
        let cached = (try? modelContext.fetch(descriptor)) ?? []
        for item in cached {
            memoryCache[item.cigarId] = item.asMarketPrice
        }
        if memoryCache.isEmpty {
            memoryCache = Self.seedPrices(catalog: catalog)
        }
    }

    private struct PriceRefreshResponse: Decodable {
        let prices: [MarketPrice]
    }

    private static func seedPrices(catalog: CatalogService) -> [UUID: MarketPrice] {
        // Deterministic demo market estimates so Worth/Ranks work offline.
        var map: [UUID: MarketPrice] = [:]
        for (index, cigar) in catalog.all.enumerated() {
            let base: Int
            switch cigar.country {
            case "Cuba": base = 1800 + (index % 12) * 175
            default: base = 750 + (index % 15) * 95
            }
            if cigar.line.localizedCaseInsensitiveContains("Behike") { map[cigar.id] = MarketPrice(cigarId: cigar.id, priceCents: 6500, source: "ringgauge", confidence: 0.75); continue }
            if cigar.line.localizedCaseInsensitiveContains("OpusX") { map[cigar.id] = MarketPrice(cigarId: cigar.id, priceCents: 2800, source: "cigarfinder", confidence: 0.85); continue }
            if cigar.line.localizedCaseInsensitiveContains("1964") { map[cigar.id] = MarketPrice(cigarId: cigar.id, priceCents: 2200, source: "cigarfinder", confidence: 0.9); continue }
            map[cigar.id] = MarketPrice(
                cigarId: cigar.id,
                priceCents: base,
                source: cigar.country == "Cuba" ? "ringgauge" : "cigarfinder",
                confidence: 0.7 + Double(index % 3) * 0.08
            )
        }
        return map
    }
}
