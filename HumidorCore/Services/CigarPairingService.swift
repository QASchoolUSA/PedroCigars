import Foundation

public struct CigarPairing: Identifiable, Hashable, Sendable {
    public var id: String
    public var drink: String
    public var category: String
    public var format: String?
    public var score: Double?
    public var scale: Double?
    public var note: String
    public var sourceLabel: String
    public var isArchiveMatch: Bool

    public init(
        id: String,
        drink: String,
        category: String,
        format: String? = nil,
        score: Double? = nil,
        scale: Double? = nil,
        note: String,
        sourceLabel: String,
        isArchiveMatch: Bool
    ) {
        self.id = id
        self.drink = drink
        self.category = category
        self.format = format
        self.score = score
        self.scale = scale
        self.note = note
        self.sourceLabel = sourceLabel
        self.isArchiveMatch = isArchiveMatch
    }
}

public struct PairingBarDrink: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public var name: String
    public var category: String
    public var intensity: Int?
    public var body: Int?
    public var tags: [String]

    public var isScorable: Bool {
        intensity != nil && body != nil && !tags.isEmpty
    }
}

public struct PairingHumidorCigar: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public var name: String
    public var origin: String
    public var intensity: Int?
    public var body: Int?
    public var tags: [String]
    public var notes: String

    public var isScorable: Bool {
        intensity != nil && body != nil && !tags.isEmpty
    }
}

public struct CHCArchivePairing: Identifiable, Hashable, Sendable {
    public var id: String
    public var cigar: String
    public var drink: String
    public var category: String
    public var format: String?
    public var season: String?
    public var status: String
    public var score: Double?
    public var scale: Double?
    public var note: String
    public var sourceLabel: String
}

public struct CHCArchiveRecord: Identifiable, Hashable, Sendable {
    public var id: String
    public var cigar: String
    public var drink: String
    public var format: String?
    public var season: String?
    public var week: String?
    public var status: String
    public var score: Double?
    public var scale: Double?
    public var note: String
    public var noteEN: String?
    public var rating: String?
    public var abv: String?
    public var source: String?
}

public struct DrinkCigarMatch: Identifiable, Hashable, Sendable {
    public var id: String
    public var cigar: String
    public var score: Double?
    public var note: String
    public var sourceLabel: String
}

/// Loads CHC pairing archive + seed profiles and recommends drinks for a cigar.
public final class CigarPairingService: @unchecked Sendable {
    public static let shared = CigarPairingService()

    private let records: [ArchiveRecord]
    private let seedCigars: [SeedCigar]
    private let seedDrinks: [SeedDrink]
    private let drinksByName: [String: SeedDrink]

    public init(bundle: Bundle? = nil) {
        let bundle = bundle ?? Bundle(for: BundleToken.self)
        let archive = Self.loadArchive(bundle: bundle)
        let seeds = Self.loadSeeds(bundle: bundle)
        self.records = archive
        self.seedCigars = seeds.cigars
        self.seedDrinks = seeds.drinks
        var map: [String: SeedDrink] = [:]
        for drink in seeds.drinks {
            map[Self.normalize(drink.name)] = drink
        }
        self.drinksByName = map
    }

    public func pairings(
        brand: String,
        line: String,
        vitola: String,
        wrapper: String?,
        country: String?,
        strength: String?,
        limit: Int = 4
    ) -> [CigarPairing] {
        let query = [brand, line, vitola].joined(separator: " ")
        var matched = archiveMatches(for: query)
        if matched.isEmpty {
            matched = archiveMatches(for: [brand, line].joined(separator: " "))
        }

        var results = matched.prefix(limit).map { record in
            pairing(from: record, archiveMatch: true)
        }

        if results.count < limit {
            let extras = estimatedPairings(
                query: query,
                wrapper: wrapper,
                country: country,
                strength: strength,
                excluding: Set(results.map { Self.normalize($0.drink) })
            )
            for extra in extras where results.count < limit {
                results.append(extra)
            }
        }

        if results.isEmpty {
            results = fallbackPairings(strength: strength, wrapper: wrapper, limit: limit)
        }

        if !results.contains(where: { $0.category == "Cognac" || $0.drink.localizedCaseInsensitiveContains("cognac") || $0.drink.localizedCaseInsensitiveContains("remy") || $0.drink.localizedCaseInsensitiveContains("rémy") }) {
            let cognac = fallbackPairings(strength: strength, wrapper: wrapper, limit: 4)
                .first { $0.category == "Cognac" }
            if let cognac {
                if results.count >= limit {
                    results[results.count - 1] = cognac
                } else {
                    results.append(cognac)
                }
            }
        }
        return Array(results.prefix(limit))
    }

    public var barDrinks: [PairingBarDrink] {
        seedDrinks.map {
            PairingBarDrink(
                name: $0.name,
                category: $0.category,
                intensity: $0.intensity,
                body: $0.body,
                tags: $0.tags
            )
        }
    }

    public var humidorReferences: [PairingHumidorCigar] {
        seedCigars.map {
            PairingHumidorCigar(
                name: $0.name,
                origin: $0.origin,
                intensity: $0.intensity,
                body: $0.body,
                tags: $0.tags,
                notes: $0.notes
            )
        }
    }

    public var archivePairings: [CHCArchivePairing] {
        records.map(archivePairing(from:))
    }

    /// Original CHC rows, including the Spanish season, week, source, and untranslated note.
    public var archiveRecords: [CHCArchiveRecord] {
        records.enumerated().map { index, record in
            CHCArchiveRecord(
                id: "record-\(index)",
                cigar: record.cigar,
                drink: record.drink,
                format: record.format,
                season: record.season,
                week: record.week,
                status: record.status,
                score: record.score,
                scale: record.scale,
                note: record.note,
                noteEN: record.noteEN,
                rating: record.rating,
                abv: record.abv,
                source: record.source
            )
        }
    }

    public var bookPairings: [CHCArchivePairing] {
        archivePairings.filter { $0.status == "book" }
    }

    public var calendarPairings: [CHCArchivePairing] {
        archivePairings.filter { $0.status != "book" }
    }

    public func drink(named name: String) -> PairingBarDrink? {
        let key = Self.normalize(name)
        return barDrinks.first { Self.normalize($0.name) == key }
            ?? barDrinks.first { Self.normalize($0.name).contains(key) || key.contains(Self.normalize($0.name)) }
    }

    /// Closest seeded humidor profile for a catalog, barcode, or band-photo name.
    public func reference(matching query: String) -> PairingHumidorCigar? {
        let tokens = Self.tokens(query)
        guard !tokens.isEmpty else { return nil }
        return humidorReferences
            .map { ($0, Self.matchScore(queryTokens: tokens, candidate: $0.name)) }
            .filter { $0.1 >= 2 }
            .max(by: { $0.1 < $1.1 })?
            .0
    }

    public func cigars(forDrink drinkName: String, limit: Int = 6) -> [DrinkCigarMatch] {
        let key = Self.normalize(drinkName)
        var matches: [DrinkCigarMatch] = records.compactMap { record in
            let drinkKey = Self.normalize(record.drink)
            guard drinkKey == key || drinkKey.contains(key) || key.contains(drinkKey) else { return nil }
            let archive = archivePairing(from: record)
            return DrinkCigarMatch(
                id: archive.id,
                cigar: record.cigar,
                score: record.score,
                note: archive.note,
                sourceLabel: archive.sourceLabel
            )
        }
        .uniqued(by: { Self.normalize($0.cigar) })

        if matches.count < limit, let drink = seedDrinks.first(where: { Self.normalize($0.name) == key || Self.normalize($0.name).contains(key) }) {
            let estimated: [DrinkCigarMatch] = seedCigars.compactMap { cigar in
                guard let estimate = Self.estimate(cigar, drink) else { return nil }
                let complementText = estimate.complements.isEmpty
                    ? "Balance first: structure with structure, sweetness as a tool."
                    : "Shared structure with \(estimate.complements.joined(separator: ", "))."
                return DrinkCigarMatch(
                    id: "estimate-\(Self.normalize(cigar.name))",
                    cigar: cigar.name,
                    score: (estimate.score * 10).rounded() / 10,
                    note: complementText,
                    sourceLabel: estimate.score >= 8.5 ? "CHC estimate · undisputed range" : "CHC estimate"
                )
            }
            .sorted { ($0.score ?? 0) > ($1.score ?? 0) }

            let seen = Set(matches.map { Self.normalize($0.cigar) })
            for match in estimated where matches.count < limit {
                if seen.contains(Self.normalize(match.cigar)) { continue }
                matches.append(match)
            }
        }

        return Array(matches.prefix(limit))
    }

    // MARK: - Matching

    private func archiveMatches(for query: String) -> [ArchiveRecord] {
        let tokens = Self.tokens(query)
        guard !tokens.isEmpty else { return [] }

        let scored: [(ArchiveRecord, Int)] = records.compactMap { record in
            let score = Self.matchScore(queryTokens: tokens, candidate: record.cigar)
            return score >= 2 ? (record, score) : nil
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.0.status == "book" && rhs.0.status != "book" { return true }
                if rhs.0.status == "book" && lhs.0.status != "book" { return false }
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return (lhs.0.score ?? 0) > (rhs.0.score ?? 0)
            }
            .map(\.0)
            .uniqued(by: { Self.normalize($0.drink) })
    }

    private func estimatedPairings(
        query: String,
        wrapper: String?,
        country: String?,
        strength: String?,
        excluding: Set<String>
    ) -> [CigarPairing] {
        guard let profile = resolvedCigarProfile(query: query, wrapper: wrapper, strength: strength) else {
            return []
        }

        let scored: [(SeedDrink, Double, [String])] = seedDrinks.compactMap { drink in
            guard drink.intensity != nil, drink.body != nil, !drink.tags.isEmpty else { return nil }
            guard !excluding.contains(Self.normalize(drink.name)) else { return nil }
            guard let estimate = Self.estimate(profile, drink) else { return nil }
            return (drink, estimate.score, estimate.complements)
        }
        .sorted { $0.1 > $1.1 }

        return scored.prefix(4).map { drink, score, complements in
            let complementText = complements.isEmpty
                ? "Balance first: structure with structure, sweetness as a tool."
                : "Shared structure with \(complements.joined(separator: ", "))."
            return CigarPairing(
                id: "estimate-\(Self.normalize(drink.name))",
                drink: drink.name,
                category: drink.category,
                format: "Neat",
                score: (score * 10).rounded() / 10,
                scale: 10,
                note: complementText,
                sourceLabel: score >= 8.5 ? "CHC estimate · undisputed range" : "CHC estimate",
                isArchiveMatch: false
            )
        }
    }

    private func resolvedCigarProfile(query: String, wrapper: String?, strength: String?) -> SeedCigar? {
        let tokens = Self.tokens(query)
        if let match = seedCigars
            .map({ ($0, Self.matchScore(queryTokens: tokens, candidate: $0.name)) })
            .filter({ $0.1 >= 2 && $0.0.intensity != nil && !$0.0.tags.isEmpty })
            .max(by: { $0.1 < $1.1 })?
            .0 {
            return match
        }

        let intensity = Self.intensity(from: strength)
        let tags = Self.tags(from: wrapper)
        guard !tags.isEmpty else { return nil }
        return SeedCigar(
            name: query,
            origin: "",
            intensity: intensity,
            body: intensity,
            tags: tags,
            notes: ""
        )
    }

    private func fallbackPairings(strength: String?, wrapper: String?, limit: Int) -> [CigarPairing] {
        let mild = (strength ?? "").localizedCaseInsensitiveContains("mild")
            || (wrapper ?? "").localizedCaseInsensitiveContains("connecticut")
        let picks: [(String, String, String)]
        if mild {
            picks = [
                ("Glenmorangie 18", "Single Malt", "Honey, citrus, and nuts sit with a mild Connecticut wrapper."),
                ("Rémy Martin XO", "Cognac", "Fruit and light spice keep a mild cigar from being covered."),
                ("Weller Special Reserve", "Bourbon", "Vanilla and honey match a creamy, lighter smoke."),
                ("Zacapa 23", "Rum", "Soft caramel and raisin for an easy evening pairing.")
            ]
        } else {
            picks = [
                ("Macallan 12 Sherry Oak", "Single Malt", "Sherry fruit and cocoa line up with a fuller cigar."),
                ("Rémy Martin XO", "Cognac", "Spice and elegance for medium-full to full cigars."),
                ("Lagavulin 16", "Single Malt", "Peat and smoke for darker, earthier cigars."),
                ("Zacapa XO", "Rum", "Caramel, cocoa, and oak for a round finish.")
            ]
        }
        return picks.prefix(limit).map { drink, category, note in
            CigarPairing(
                id: "fallback-\(Self.normalize(drink))",
                drink: drink,
                category: category,
                format: "Neat",
                note: note,
                sourceLabel: "House pairing",
                isArchiveMatch: false
            )
        }
    }

    private func archivePairing(from record: ArchiveRecord) -> CHCArchivePairing {
        let pairing = pairing(from: record, archiveMatch: true)
        return CHCArchivePairing(
            id: pairing.id,
            cigar: record.cigar,
            drink: record.drink,
            category: pairing.category,
            format: record.format,
            season: record.season.map(Self.englishSeason),
            status: record.status,
            score: record.score,
            scale: record.scale,
            note: pairing.note,
            sourceLabel: pairing.sourceLabel
        )
    }

    private func pairing(from record: ArchiveRecord, archiveMatch: Bool) -> CigarPairing {
        let category = drinksByName[Self.normalize(record.drink)]?.category
            ?? Self.inferredCategory(record.drink)
        let note: String = {
            if let english = record.noteEN, !english.isEmpty { return english }
            if record.status == "book" {
                return record.rating ?? "CHC master-book pairing."
            }
            if let season = record.season, !season.isEmpty {
                return "CHC seasonal recommendation. The drink should accompany the smoke without covering it."
            }
            return "CHC pairing recommendation."
        }()
        let source: String = {
            if record.status == "book" { return "CHC master book" }
            if let season = record.season { return "CHC \(Self.englishSeason(season)) calendar" }
            return "CHC archive"
        }()
        return CigarPairing(
            id: "archive-\(Self.normalize(record.cigar))-\(Self.normalize(record.drink))",
            drink: record.drink,
            category: category,
            format: record.format,
            score: record.score,
            scale: record.scale,
            note: note,
            sourceLabel: source,
            isArchiveMatch: archiveMatch
        )
    }

    // MARK: - CHC 40/30/20/10 model

    private static func estimate(_ cigar: SeedCigar, _ drink: SeedDrink) -> (score: Double, complements: [String])? {
        guard let cIntensity = cigar.intensity, let cBody = cigar.body,
              let dIntensity = drink.intensity, let dBody = drink.body,
              !cigar.tags.isEmpty, !drink.tags.isEmpty else { return nil }

        let synergy: [(String, String)] = [
            ("cream", "honey"), ("cream", "vanilla"), ("cocoa", "caramel"), ("cocoa", "fruit"),
            ("coffee", "caramel"), ("cedar", "wood"), ("nuts", "honey"), ("pepper", "sweet"),
            ("spice", "vanilla"), ("earth", "wood"), ("leather", "wood"), ("smoke", "peat"),
            ("cocoa", "vanilla"), ("coffee", "cocoa"), ("nuts", "vanilla")
        ]
        let common = cigar.tags.filter { drink.tags.contains($0) }
        let complements = synergy.compactMap { left, right -> String? in
            let hit = (cigar.tags.contains(left) && drink.tags.contains(right))
                || (cigar.tags.contains(right) && drink.tags.contains(left))
            return hit ? "\(left) + \(right)" : nil
        }
        let balance = clamp(9.8 - abs(Double(cBody - dBody)) * 1.25 - abs(Double(cIntensity - dIntensity)) * 0.55)
        let flavor = clamp(6 + Double(common.count) * 0.9 + Double(complements.count) * 0.5)
        let intensity = clamp(10 - abs(Double(cIntensity - dIntensity)) * 1.4)
        let finish = clamp(9 - abs(Double(cBody - dBody)) * 1.0)
        let score = balance * 0.4 + flavor * 0.3 + intensity * 0.2 + finish * 0.1
        return (score, complements)
    }

    private static func clamp(_ value: Double) -> Double {
        min(10, max(1, value))
    }

    // MARK: - Helpers

    static func normalize(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "opusx", with: "opus x")
            .replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func tokens(_ value: String) -> [String] {
        // Keep single-letter vitola marks such as the X in Opus X.
        normalize(value).split(separator: " ").map(String.init).filter { !$0.isEmpty }
    }

    static func matchScore(queryTokens: [String], candidate: String) -> Int {
        let candidateTokens = tokens(candidate)
        let candidateSet = Set(candidateTokens)
        return queryTokens.reduce(0) { partial, token in
            partial + (candidateSet.contains(token) || candidateTokens.contains(where: { $0.contains(token) || token.contains($0) }) ? 1 : 0)
        }
    }

    private static func intensity(from strength: String?) -> Int {
        let value = (strength ?? "").lowercased()
        if value.contains("full") && value.contains("medium") { return 7 }
        if value.contains("full") { return 8 }
        if value.contains("mild") { return 4 }
        return 6
    }

    private static func tags(from wrapper: String?) -> [String] {
        let value = (wrapper ?? "").lowercased()
        if value.contains("maduro") || value.contains("oscuro") || value.contains("broadleaf") {
            return ["cocoa", "earth", "coffee"]
        }
        if value.contains("connecticut") {
            return ["cream", "cedar", "nuts"]
        }
        if value.contains("habano") || value.contains("corojo") || value.contains("sun") {
            return ["cedar", "spice", "pepper"]
        }
        if value.isEmpty { return ["cedar", "wood"] }
        return ["cedar", "wood", "spice"]
    }

    private static func inferredCategory(_ drink: String) -> String {
        let value = drink.lowercased()
        if value.contains("remy") || value.contains("rémy") || value.contains("cognac") { return "Cognac" }
        if value.contains("zacapa") || value.contains("brugal") || value.contains("rum") || value.contains("ron ") { return "Rum" }
        if value.contains("tequila") || value.contains("herradura") || value.contains("1800") { return "Tequila" }
        if value.contains("weller") || value.contains("bourbon") || value.contains("turkey") || value.contains("elijah") { return "Bourbon" }
        if value.contains("espresso") || value.contains("coffee") { return "Coffee" }
        return "Spirit"
    }

    private static func englishSeason(_ season: String) -> String {
        switch season {
        case "Primavera": return "spring"
        case "Verano": return "summer"
        case "Otoño": return "autumn"
        case "Invierno": return "winter"
        default: return season.lowercased()
        }
    }

    private static func loadArchive(bundle: Bundle) -> [ArchiveRecord] {
        guard let url = bundle.url(forResource: "chc_pairing_archive", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(ArchiveFile.self, from: data) else {
            return []
        }
        return file.records
    }

    private static func loadSeeds(bundle: Bundle) -> SeedFile {
        guard let url = bundle.url(forResource: "chc_pairing_seeds", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(SeedFile.self, from: data) else {
            return SeedFile(cigars: [], drinks: [])
        }
        return file
    }
}

final class BundleToken {}

private struct ArchiveFile: Codable {
    var records: [ArchiveRecord]
}

private struct ArchiveRecord: Codable {
    var cigar: String
    var drink: String
    var format: String?
    var season: String?
    var week: String?
    var status: String
    var score: Double?
    var scale: Double?
    var note: String
    var noteEN: String?
    var rating: String?
    var abv: String?
    var source: String?
}

private struct SeedFile: Codable {
    var cigars: [SeedCigar]
    var drinks: [SeedDrink]
}

private struct SeedCigar: Codable {
    var name: String
    var origin: String
    var intensity: Int?
    var body: Int?
    var tags: [String]
    var notes: String
}

private struct SeedDrink: Codable {
    var name: String
    var category: String
    var intensity: Int?
    var body: Int?
    var tags: [String]
}

private extension Array {
    func uniqued(by key: (Element) -> String) -> [Element] {
        var seen = Set<String>()
        return filter { seen.insert(key($0)).inserted }
    }
}
