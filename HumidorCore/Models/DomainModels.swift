import Foundation

/// Where a humidor lives — presets plus a freeform custom location.
public enum HumidorType: String, Codable, CaseIterable, Identifiable, Sendable {
    case home
    case office
    case livingRoom = "living_room"
    case basement
    case garage
    case patio
    case travel
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .home: return "Home"
        case .office: return "Office"
        case .livingRoom: return "Living room"
        case .basement: return "Basement"
        case .garage: return "Garage"
        case .patio: return "Patio / outdoor"
        case .travel: return "Travel"
        case .custom: return "Custom"
        }
    }

    public var systemImage: String {
        switch self {
        case .home: return "house.fill"
        case .office: return "building.2.fill"
        case .livingRoom: return "sofa.fill"
        case .basement: return "stairs"
        case .garage: return "car.fill"
        case .patio: return "sun.max.fill"
        case .travel: return "suitcase.fill"
        case .custom: return "mappin.and.ellipse"
        }
    }

    /// Maps legacy form-factor raw values and unknown strings.
    public static func migrated(from raw: String) -> HumidorType {
        if let match = HumidorType(rawValue: raw) { return match }
        switch raw {
        case "desktop": return .home
        case "cabinet": return .livingRoom
        case "cooler": return .garage
        default: return .custom
        }
    }
}

public struct Profile: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var displayName: String
    public var avatarURL: String?
    public var leaderboardOptIn: Bool
    public var showAnonymizedRank: Bool
    public var city: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        displayName: String,
        avatarURL: String? = nil,
        leaderboardOptIn: Bool = false,
        showAnonymizedRank: Bool = true,
        city: String? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.leaderboardOptIn = leaderboardOptIn
        self.showAnonymizedRank = showAnonymizedRank
        self.city = city
        self.createdAt = createdAt
    }
}

public struct CatalogCigar: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var brand: String
    public var line: String
    public var vitola: String
    public var lengthInches: Double?
    public var ringGauge: Int?
    public var wrapper: String?
    public var country: String?
    public var strength: String?
    public var imageURL: String?
    public var barcode: String?

    public init(
        id: UUID = UUID(),
        brand: String,
        line: String,
        vitola: String,
        lengthInches: Double? = nil,
        ringGauge: Int? = nil,
        wrapper: String? = nil,
        country: String? = nil,
        strength: String? = nil,
        imageURL: String? = nil,
        barcode: String? = nil
    ) {
        self.id = id
        self.brand = brand
        self.line = line
        self.vitola = vitola
        self.lengthInches = lengthInches
        self.ringGauge = ringGauge
        self.wrapper = wrapper
        self.country = country
        self.strength = strength
        self.imageURL = imageURL
        self.barcode = barcode
    }

    public var displayName: String {
        "\(brand) \(line)"
    }

    public var subtitle: String {
        var parts = [vitola]
        if let lengthInches, let ringGauge {
            let length = lengthInches.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0f″", lengthInches)
                : String(format: "%.2g″", lengthInches)
            parts.append("\(length) · \(ringGauge) RG")
        }
        if let country { parts.append(country) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    public var searchText: String {
        ([brand, line, vitola] + [wrapper, country, strength].compactMap { $0 })
            .map { $0.lowercased() }
            .joined(separator: " ")
    }
}

public struct MarketPrice: Codable, Hashable, Sendable {
    public var id: UUID
    public var cigarId: UUID
    public var priceCents: Int
    public var confidence: Double
    public var source: String
    public var observedAt: Date

    public init(
        id: UUID = UUID(),
        cigarId: UUID,
        priceCents: Int,
        source: String,
        confidence: Double,
        observedAt: Date = .now
    ) {
        self.id = id
        self.cigarId = cigarId
        self.priceCents = priceCents
        self.source = source
        self.confidence = confidence
        self.observedAt = observedAt
    }
}

public struct CigarMatchCandidate: Identifiable, Hashable, Sendable {
    public var id: UUID { cigar.id }
    public var cigar: CatalogCigar
    public var score: Double
    public var reason: String

    public init(cigar: CatalogCigar, score: Double, reason: String) {
        self.cigar = cigar
        self.score = score
        self.reason = reason
    }
}

public struct LeaderboardEntry: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var rank: Int
    public var displayName: String
    public var totalValueCents: Int
    public var stickCount: Int
    public var isCurrentUser: Bool
    public var isAnonymous: Bool

    public init(
        id: UUID = UUID(),
        rank: Int,
        displayName: String,
        totalValueCents: Int,
        stickCount: Int,
        isCurrentUser: Bool = false,
        isAnonymous: Bool = false
    ) {
        self.id = id
        self.rank = rank
        self.displayName = displayName
        self.totalValueCents = totalValueCents
        self.stickCount = stickCount
        self.isCurrentUser = isCurrentUser
        self.isAnonymous = isAnonymous
    }
}

public enum CaptureMethod: String, Codable, Sendable {
    case barcode
    case photo
    case search
    case manual
}

public enum ValuationBasis: String, CaseIterable, Identifiable, Sendable {
    case market
    case cost

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .market: return "Market estimate"
        case .cost: return "Cost basis"
        }
    }
}
