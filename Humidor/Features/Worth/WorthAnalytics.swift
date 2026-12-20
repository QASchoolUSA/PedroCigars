import Foundation

/// Pure snapshot of portfolio stats for the Worth tab.
struct WorthSnapshot {
    struct Slice: Identifiable {
        let id: String
        let title: String
        let valueCents: Int
        let stickCount: Int
        let fraction: Double
    }

    struct Holding: Identifiable {
        let id: UUID
        let item: InventoryItemEntity
        let lotCents: Int
        let unitCents: Int
    }

    struct HumidorSlice: Identifiable {
        let id: UUID
        let name: String
        let valueCents: Int
        let stickCount: Int
        let fraction: Double
    }

    struct PulseInsight: Identifiable {
        let id: String
        let label: String
        let value: String
        let detail: String
    }

    let stickCount: Int
    let smokedCount: Int
    let marketCents: Int
    let costCents: Int
    let displayCents: Int
    /// Market − cost for sticks that have both purchase and market unit prices.
    let gainLossCents: Int?
    let comparableStickCount: Int
    /// Sticks with override or cached market price / total sticks.
    let pricedStickCount: Int
    let coverage: Double
    let averageUnitCents: Int
    let brandSlices: [Slice]
    let originSlices: [Slice]
    let bandSlices: [Slice]
    let topByLot: [Holding]
    let topByUnit: [Holding]
    let humidors: [HumidorSlice]
    let pulse: [PulseInsight]

    var coverageLabel: String {
        guard stickCount > 0 else { return "No sticks" }
        let pct = Int((coverage * 100).rounded())
        return "\(pct)% priced"
    }

    var gainLossLabel: String? {
        guard let gainLossCents else { return nil }
        let abs = MoneyFormat.dollars(abs(gainLossCents))
        if gainLossCents > 0 { return "+\(abs)" }
        if gainLossCents < 0 { return "−\(abs)" }
        return MoneyFormat.dollars(0)
    }

    var gainLossTone: GainTone {
        guard let gainLossCents else { return .neutral }
        if gainLossCents > 0 { return .up }
        if gainLossCents < 0 { return .down }
        return .neutral
    }

    enum GainTone {
        case up, down, neutral
    }
}

enum WorthMixDimension: String, CaseIterable, Identifiable {
    case brand
    case origin
    case band

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brand: return "Brand"
        case .origin: return "Origin"
        case .band: return "Price band"
        }
    }
}

enum WorthHoldingsMode: String, CaseIterable, Identifiable {
    case lot
    case unit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lot: return "By lot"
        case .unit: return "By stick"
        }
    }
}

enum WorthAnalytics {
    private static let everydayMaxCents = 1_500
    private static let midMaxCents = 4_000
    private static let maxSlices = 5
    private static let maxHoldings = 6

    static func snapshot(
        humidors: [HumidorEntity],
        prices: [UUID: MarketPrice],
        basis: ValuationBasis
    ) -> WorthSnapshot {
        let items = humidors.flatMap(\.items).filter { $0.quantity > 0 }
        let stickCount = items.reduce(0) { $0 + $1.quantity }
        let smokedCount = humidors.reduce(0) { $0 + $1.totalSmoked }

        let marketCents = humidors.reduce(0) { $0 + $1.marketValueCents(prices: prices) }
        let costCents = humidors.reduce(0) { $0 + $1.costBasisCents() }
        let displayCents = basis == .market ? marketCents : costCents

        var gainLoss: Int?
        var comparable = 0
        var priced = 0
        var ageWeightedDays: Double = 0

        var brandTotals: [String: (cents: Int, sticks: Int)] = [:]
        var originTotals: [String: (cents: Int, sticks: Int)] = [:]
        var bandTotals: [String: (cents: Int, sticks: Int)] = [
            "Everyday": (0, 0),
            "Mid": (0, 0),
            "Premium": (0, 0)
        ]

        var holdings: [WorthSnapshot.Holding] = []
        var bestGain: (name: String, cents: Int)?

        let now = Date.now

        for item in items {
            let qty = item.quantity
            let unit = item.unitValueCents(prices: prices, basis: basis)
            let lot = unit * qty
            holdings.append(.init(id: item.id, item: item, lotCents: lot, unitCents: unit))

            let brand = normalizedBrand(item.brand)
            var brandEntry = brandTotals[brand, default: (0, 0)]
            brandEntry.cents += lot
            brandEntry.sticks += qty
            brandTotals[brand] = brandEntry

            let origin = normalizedOrigin(item.country)
            var originEntry = originTotals[origin, default: (0, 0)]
            originEntry.cents += lot
            originEntry.sticks += qty
            originTotals[origin] = originEntry

            let band = priceBand(unitCents: unit)
            var bandEntry = bandTotals[band, default: (0, 0)]
            bandEntry.cents += lot
            bandEntry.sticks += qty
            bandTotals[band] = bandEntry

            if hasMarketPrice(item, prices: prices) {
                priced += qty
            }

            let days = now.timeIntervalSince(item.dateAdded) / 86_400
            ageWeightedDays += max(0, days) * Double(qty)

            if let purchase = item.purchasePriceCents, purchase > 0,
               let marketUnit = marketUnitCents(item, prices: prices), marketUnit > 0 {
                let delta = (marketUnit - purchase) * qty
                comparable += qty
                gainLoss = (gainLoss ?? 0) + delta
                if bestGain == nil || delta > bestGain!.cents {
                    bestGain = (item.displayName, delta)
                }
            }
        }

        let coverage = stickCount > 0 ? Double(priced) / Double(stickCount) : 0
        let averageUnit = stickCount > 0 ? displayCents / stickCount : 0
        let avgAgeDays = stickCount > 0 ? ageWeightedDays / Double(stickCount) : 0

        let brandSlices = slices(from: brandTotals, totalCents: displayCents)
        let originSlices = slices(from: originTotals, totalCents: displayCents)
        let bandSlices = orderedBandSlices(from: bandTotals, totalCents: displayCents)

        let topByLot = holdings.sorted { $0.lotCents > $1.lotCents }.prefix(maxHoldings).map { $0 }
        let topByUnit = holdings.sorted { $0.unitCents > $1.unitCents }.prefix(maxHoldings).map { $0 }

        let humidorSlices: [WorthSnapshot.HumidorSlice] = humidors.map { humidor in
            let value: Int = {
                switch basis {
                case .market: return humidor.marketValueCents(prices: prices)
                case .cost: return humidor.costBasisCents()
                }
            }()
            let total = max(displayCents, 1)
            return .init(
                id: humidor.id,
                name: humidor.name,
                valueCents: value,
                stickCount: humidor.stickCount,
                fraction: Double(value) / Double(total)
            )
        }
        .sorted { $0.valueCents > $1.valueCents }

        let pulse = makePulse(
            bestGain: bestGain,
            brandSlices: brandSlices,
            avgAgeDays: avgAgeDays,
            coverage: coverage,
            stickCount: stickCount,
            gainLossCents: gainLoss,
            comparableStickCount: comparable
        )

        return WorthSnapshot(
            stickCount: stickCount,
            smokedCount: smokedCount,
            marketCents: marketCents,
            costCents: costCents,
            displayCents: displayCents,
            gainLossCents: gainLoss,
            comparableStickCount: comparable,
            pricedStickCount: priced,
            coverage: coverage,
            averageUnitCents: averageUnit,
            brandSlices: brandSlices,
            originSlices: originSlices,
            bandSlices: bandSlices,
            topByLot: Array(topByLot),
            topByUnit: Array(topByUnit),
            humidors: humidorSlices,
            pulse: pulse
        )
    }

    static func slices(
        for dimension: WorthMixDimension,
        in snapshot: WorthSnapshot
    ) -> [WorthSnapshot.Slice] {
        switch dimension {
        case .brand: return snapshot.brandSlices
        case .origin: return snapshot.originSlices
        case .band: return snapshot.bandSlices
        }
    }

    // MARK: - Private

    private static func hasMarketPrice(_ item: InventoryItemEntity, prices: [UUID: MarketPrice]) -> Bool {
        if let override = item.overridePriceCents, override > 0 { return true }
        if let price = prices[item.cigarId], price.priceCents > 0 { return true }
        return false
    }

    private static func marketUnitCents(_ item: InventoryItemEntity, prices: [UUID: MarketPrice]) -> Int? {
        if let override = item.overridePriceCents, override > 0 { return override }
        if let price = prices[item.cigarId], price.priceCents > 0 { return price.priceCents }
        return nil
    }

    private static func normalizedBrand(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Unknown" : trimmed
    }

    private static func normalizedOrigin(_ raw: String?) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Unspecified" : trimmed
    }

    private static func priceBand(unitCents: Int) -> String {
        if unitCents < everydayMaxCents { return "Everyday" }
        if unitCents < midMaxCents { return "Mid" }
        return "Premium"
    }

    private static func slices(
        from totals: [String: (cents: Int, sticks: Int)],
        totalCents: Int
    ) -> [WorthSnapshot.Slice] {
        let sorted = totals
            .map { (key: $0.key, cents: $0.value.cents, sticks: $0.value.sticks) }
            .filter { $0.cents > 0 || $0.sticks > 0 }
            .sorted { $0.cents > $1.cents }

        guard !sorted.isEmpty else { return [] }

        let head = Array(sorted.prefix(maxSlices))
        let tail = Array(sorted.dropFirst(maxSlices))
        let denom = max(totalCents, 1)

        var result = head.map {
            WorthSnapshot.Slice(
                id: $0.key,
                title: $0.key,
                valueCents: $0.cents,
                stickCount: $0.sticks,
                fraction: Double($0.cents) / Double(denom)
            )
        }

        if !tail.isEmpty {
            let otherCents = tail.reduce(0) { $0 + $1.cents }
            let otherSticks = tail.reduce(0) { $0 + $1.sticks }
            result.append(
                .init(
                    id: "other",
                    title: "Other",
                    valueCents: otherCents,
                    stickCount: otherSticks,
                    fraction: Double(otherCents) / Double(denom)
                )
            )
        }
        return result
    }

    private static func orderedBandSlices(
        from totals: [String: (cents: Int, sticks: Int)],
        totalCents: Int
    ) -> [WorthSnapshot.Slice] {
        let order = ["Everyday", "Mid", "Premium"]
        let denom = max(totalCents, 1)
        return order.compactMap { key in
            guard let entry = totals[key], entry.cents > 0 || entry.sticks > 0 else { return nil }
            let detail: String = {
                switch key {
                case "Everyday": return "Under $15"
                case "Mid": return "$15–40"
                default: return "$40+"
                }
            }()
            return .init(
                id: key,
                title: "\(key) · \(detail)",
                valueCents: entry.cents,
                stickCount: entry.sticks,
                fraction: Double(entry.cents) / Double(denom)
            )
        }
    }

    private static func makePulse(
        bestGain: (name: String, cents: Int)?,
        brandSlices: [WorthSnapshot.Slice],
        avgAgeDays: Double,
        coverage: Double,
        stickCount: Int,
        gainLossCents: Int?,
        comparableStickCount: Int
    ) -> [WorthSnapshot.PulseInsight] {
        var insights: [WorthSnapshot.PulseInsight] = []

        if let bestGain, bestGain.cents != 0 {
            let abs = MoneyFormat.dollars(abs(bestGain.cents))
            let signed = bestGain.cents > 0 ? "+\(abs)" : "−\(abs)"
            insights.append(
                .init(
                    id: "gain",
                    label: "Biggest move",
                    value: signed,
                    detail: bestGain.name
                )
            )
        } else if let gainLossCents, comparableStickCount > 0 {
            let abs = MoneyFormat.dollars(abs(gainLossCents))
            let signed = gainLossCents > 0 ? "+\(abs)" : (gainLossCents < 0 ? "−\(abs)" : MoneyFormat.dollars(0))
            insights.append(
                .init(
                    id: "gain",
                    label: "Vs cost",
                    value: signed,
                    detail: "\(comparableStickCount) priced sticks"
                )
            )
        }

        if let top = brandSlices.first, top.fraction > 0, stickCount > 0 {
            let pct = Int((top.fraction * 100).rounded())
            insights.append(
                .init(
                    id: "concentration",
                    label: "Concentration",
                    value: "\(pct)%",
                    detail: top.title
                )
            )
        }

        if stickCount > 0 {
            insights.append(
                .init(
                    id: "resting",
                    label: "Resting",
                    value: ageLabel(days: avgAgeDays),
                    detail: "Avg time in cabinet"
                )
            )
        }

        if insights.count < 3, stickCount > 0 {
            let pct = Int((coverage * 100).rounded())
            insights.append(
                .init(
                    id: "coverage",
                    label: "Coverage",
                    value: "\(pct)%",
                    detail: "Sticks with market price"
                )
            )
        }

        return Array(insights.prefix(3))
    }

    private static func ageLabel(days: Double) -> String {
        if days < 45 {
            let weeks = max(1, Int((days / 7).rounded()))
            return weeks == 1 ? "1 wk" : "\(weeks) wk"
        }
        if days < 365 {
            let months = max(1, Int((days / 30).rounded()))
            return months == 1 ? "1 mo" : "\(months) mo"
        }
        let years = days / 365
        if years < 1.5 { return "1 yr" }
        return String(format: "%.1f yr", years)
    }
}
