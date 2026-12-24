import Foundation

public struct CHCNotebookItem: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var category: String
    public var intensity: Double?
    public var body: Double?
    public var tags: [String]
    public var notes: String
    public var active: Bool
    public var quantity: String
    public var source: String
    public var profile: String
    public var abv: String?

    public var isScorable: Bool {
        intensity != nil && body != nil && !tags.isEmpty
    }
}

public struct CHCJournalEntry: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var cigar: String
    public var drink: String
    public var date: String
    public var format: String
    public var ratings: [Double]
    public var thirds: [String]
    public var notes: String
    public var verified: Bool
    public var source: String?
    public var updated: String?

    public var score: Double {
        CHCPairingEngine.weightedScore(ratings)
    }
}

public struct CHCNotebook: Codable, Hashable, Sendable {
    public var version: Int
    public var lang: String
    public var cigars: [CHCNotebookItem]
    public var drinks: [CHCNotebookItem]
    public var journal: [CHCJournalEntry]
}

public struct CHCEstimate: Hashable, Sendable {
    public var ratings: [Double]
    public var common: [String]
    public var complements: [[String]]
    public var score: Double
}

public enum CHCPairingEngine {
    public static let weights = [0.4, 0.3, 0.2, 0.1]
    public static let undisputedThreshold = 8.5

    private static let synergy: [(String, String)] = [
        ("cream", "honey"), ("cream", "vanilla"), ("cocoa", "caramel"), ("cocoa", "fruit"),
        ("coffee", "caramel"), ("cedar", "wood"), ("nuts", "honey"), ("pepper", "sweet"),
        ("spice", "vanilla"), ("earth", "wood"), ("leather", "wood"), ("smoke", "peat"),
        ("cocoa", "vanilla"), ("coffee", "cocoa"), ("nuts", "vanilla")
    ]

    public static func weightedScore(_ ratings: [Double]) -> Double {
        zip(ratings, weights).reduce(0) { $0 + $1.0 * $1.1 }
    }

    public static func estimate(_ cigar: CHCNotebookItem, _ drink: CHCNotebookItem) -> CHCEstimate? {
        guard let cIntensity = cigar.intensity, let cBody = cigar.body,
              let dIntensity = drink.intensity, let dBody = drink.body,
              !cigar.tags.isEmpty, !drink.tags.isEmpty else { return nil }

        let common = cigar.tags.filter { drink.tags.contains($0) }
        let complements = synergy.compactMap { left, right -> [String]? in
            let hit = (cigar.tags.contains(left) && drink.tags.contains(right))
                || (cigar.tags.contains(right) && drink.tags.contains(left))
            return hit ? [left, right] : nil
        }
        let balance = round1(clamp(9.8 - abs(cBody - dBody) * 1.25 - abs(cIntensity - dIntensity) * 0.55))
        let flavor = round1(clamp(6 + Double(common.count) * 0.9 + Double(complements.count) * 0.5))
        let intensity = round1(clamp(10 - abs(cIntensity - dIntensity) * 1.4))
        let finish = round1(clamp(9 - abs(cBody - dBody)))
        let ratings = [balance, flavor, intensity, finish]
        return CHCEstimate(
            ratings: ratings,
            common: common,
            complements: complements,
            score: weightedScore(ratings)
        )
    }

    private static func clamp(_ value: Double) -> Double {
        min(10, max(1, value))
    }

    private static func round1(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }
}

public enum CHCNotebookError: Error {
    case invalidBackup
}

/// Local CHC notebook. Pairing seeds stay in the app bundle; edits persist on device.
@MainActor
public final class CHCNotebookStore: ObservableObject {
    public static let shared = CHCNotebookStore()

    @Published public private(set) var notebook: CHCNotebook
    @Published public private(set) var saveFailed = false

    private let fileURL: URL
    private let pairingService: CigarPairingService

    public init(
        directory: URL? = nil,
        pairingService: CigarPairingService = .shared
    ) {
        self.pairingService = pairingService
        let folder = directory ?? Self.defaultDirectory()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.fileURL = folder.appendingPathComponent("chc-pairing-v2.json")
        if let loaded = Self.load(from: fileURL) {
            notebook = loaded
        } else {
            notebook = Self.seeded(from: pairingService)
            save()
        }
    }

    public var isEnglish: Bool { notebook.lang == "en" }

    public func setLanguage(_ lang: String) {
        guard lang == "es" || lang == "en" else { return }
        notebook.lang = lang
        save()
    }

    public func items(_ kind: CHCInventoryKind) -> [CHCNotebookItem] {
        kind == .cigars ? notebook.cigars : notebook.drinks
    }

    public func upsert(_ item: CHCNotebookItem, kind: CHCInventoryKind) {
        var next = item
        if next.quantity == "0" { next.active = false }
        switch kind {
        case .cigars:
            if let index = notebook.cigars.firstIndex(where: { $0.id == next.id }) {
                notebook.cigars[index] = next
            } else {
                notebook.cigars.append(next)
            }
        case .drinks:
            if let index = notebook.drinks.firstIndex(where: { $0.id == next.id }) {
                notebook.drinks[index] = next
            } else {
                notebook.drinks.append(next)
            }
        }
        save()
    }

    /// Adds a cigar from barcode, band photo, catalog search, or manual entry.
    /// An existing name is marked available and its quantity is increased.
    @discardableResult
    public func addCigar(
        name: String,
        category: String = "",
        quantity: Int = 1,
        notes: String = "",
        pairingService: CigarPairingService = .shared
    ) -> (item: CHCNotebookItem, incremented: Bool) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = pairingService.reference(matching: trimmed)
        let resolvedName = profile?.name ?? trimmed
        let key = CigarPairingService.normalize(resolvedName)

        if let index = notebook.cigars.firstIndex(where: { CigarPairingService.normalize($0.name) == key }) {
            var existing = notebook.cigars[index]
            let current = Int(existing.quantity) ?? 0
            existing.quantity = String(max(1, current + max(1, quantity)))
            existing.active = true
            notebook.cigars[index] = existing
            save()
            return (existing, true)
        }

        let item = CHCNotebookItem(
            id: UUID().uuidString.lowercased(),
            name: resolvedName,
            category: {
                let fromProfile = profile?.origin.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !fromProfile.isEmpty { return fromProfile }
                return category.trimmingCharacters(in: .whitespacesAndNewlines)
            }(),
            intensity: profile?.intensity.map(Double.init),
            body: profile?.body.map(Double.init),
            tags: profile?.tags ?? [],
            notes: {
                let extra = notes.trimmingCharacters(in: .whitespacesAndNewlines)
                if !extra.isEmpty { return extra }
                return profile?.notes ?? ""
            }(),
            active: true,
            quantity: String(max(1, quantity)),
            source: "new",
            profile: profile == nil ? "user" : "estimate",
            abv: nil
        )
        notebook.cigars.append(item)
        save()
        return (item, false)
    }

    public func deleteItem(id: String, kind: CHCInventoryKind) {
        switch kind {
        case .cigars:
            notebook.cigars.removeAll { $0.id == id }
        case .drinks:
            notebook.drinks.removeAll { $0.id == id }
        }
        save()
    }

    public func upsertJournal(_ entry: CHCJournalEntry) {
        notebook.journal.removeAll { $0.id == entry.id }
        notebook.journal.insert(entry, at: 0)
        save()
    }

    public func deleteJournal(id: String) {
        notebook.journal.removeAll { $0.id == id }
        save()
    }

    public func exportData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(notebook)
    }

    public func importData(_ data: Data) throws {
        let decoded = try JSONDecoder().decode(CHCNotebook.self, from: data)
        guard Self.isValid(decoded) else { throw CHCNotebookError.invalidBackup }
        notebook = decoded
        save()
    }

    public func restoreSeeds() {
        let lang = notebook.lang
        notebook = Self.seeded(from: pairingService)
        notebook.lang = lang
        save()
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(notebook)
            try data.write(to: fileURL, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    public static func seeded(from service: CigarPairingService) -> CHCNotebook {
        let cigars = service.humidorReferences.enumerated().map { index, cigar in
            CHCNotebookItem(
                id: "c\(index)",
                name: cigar.name,
                category: cigar.origin,
                intensity: cigar.intensity.map(Double.init),
                body: cigar.body.map(Double.init),
                tags: cigar.tags,
                notes: cigar.notes,
                active: true,
                quantity: "",
                source: "memory",
                profile: "estimate",
                abv: nil
            )
        }
        let drinks = service.barDrinks.enumerated().map { index, drink in
            CHCNotebookItem(
                id: "d\(index)",
                name: drink.name,
                category: drink.category,
                intensity: drink.intensity.map(Double.init),
                body: drink.body.map(Double.init),
                tags: drink.tags,
                notes: "",
                active: true,
                quantity: "",
                source: "memory",
                profile: "estimate",
                abv: nil
            )
        }
        return CHCNotebook(version: 2, lang: "en", cigars: cigars, drinks: drinks, journal: [])
    }

    public static func isValid(_ notebook: CHCNotebook) -> Bool {
        notebook.version == 2
            && (notebook.lang == "es" || notebook.lang == "en")
            && notebook.cigars.allSatisfy(isValidItem)
            && notebook.drinks.allSatisfy(isValidItem)
            && notebook.journal.allSatisfy(isValidJournal)
    }

    private static func isValidItem(_ item: CHCNotebookItem) -> Bool {
        let idOK = item.id.range(of: "^[A-Za-z0-9-]+$", options: .regularExpression) != nil
        let intensityOK = item.intensity.map { (1...10).contains($0) } ?? true
        let bodyOK = item.body.map { (1...10).contains($0) } ?? true
        return idOK && intensityOK && bodyOK
    }

    private static func isValidJournal(_ entry: CHCJournalEntry) -> Bool {
        let idOK = entry.id.range(of: "^[A-Za-z0-9-]+$", options: .regularExpression) != nil
        return idOK
            && entry.ratings.count == 4
            && entry.ratings.allSatisfy { (0...10).contains($0) }
    }

    private static func load(from url: URL) -> CHCNotebook? {
        guard let data = try? Data(contentsOf: url),
              let notebook = try? JSONDecoder().decode(CHCNotebook.self, from: data),
              isValid(notebook) else { return nil }
        return notebook
    }

    private static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("CHCNotebook", isDirectory: true)
    }
}

public enum CHCInventoryKind: String, Sendable {
    case cigars
    case drinks
}
