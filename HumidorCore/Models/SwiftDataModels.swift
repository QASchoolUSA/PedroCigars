import Foundation
import SwiftData

@Model
public final class HumidorEntity {
    @Attribute(.unique) public var id: UUID
    public var name: String
    public var typeRaw: String
    public var capacity: Int
    public var targetRH: Double
    public var locationLabel: String = ""
    public var notes: String
    public var photoData: Data?
    public var createdAt: Date
    public var updatedAt: Date
    public var remoteSynced: Bool

    // BLE climate sensor (Govee H5074)
    public var sensorKind: String?
    public var sensorPeripheralId: String?
    public var sensorDisplayName: String?
    public var rhOffset: Double = 0
    public var tempOffsetF: Double = 0
    public var lastRH: Double?
    public var lastTempF: Double?
    public var lastBatteryPercent: Int?
    public var lastReadingAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \InventoryItemEntity.humidor)
    public var items: [InventoryItemEntity]

    public var type: HumidorType {
        get { HumidorType.migrated(from: typeRaw) }
        set { typeRaw = newValue.rawValue }
    }

    /// Preset location name, or the custom label when type is `.custom`.
    public var locationDisplayName: String {
        if type == .custom {
            let trimmed = locationLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? HumidorType.custom.displayName : trimmed
        }
        return type.displayName
    }

    public var hasLinkedSensor: Bool {
        sensorPeripheralId != nil && !(sensorPeripheralId?.isEmpty ?? true)
    }

    public var adjustedRH: Double? {
        guard let lastRH else { return nil }
        return lastRH + rhOffset
    }

    public var adjustedTempF: Double? {
        guard let lastTempF else { return nil }
        return lastTempF + tempOffsetF
    }

    public init(
        id: UUID = UUID(),
        name: String,
        type: HumidorType = .home,
        capacity: Int = 50,
        targetRH: Double = 69,
        locationLabel: String = "",
        notes: String = "",
        photoData: Data? = nil
    ) {
        self.id = id
        self.name = name
        self.typeRaw = type.rawValue
        self.capacity = capacity
        self.targetRH = targetRH
        self.locationLabel = locationLabel
        self.notes = notes
        self.photoData = photoData
        self.createdAt = .now
        self.updatedAt = .now
        self.remoteSynced = false
        self.items = []
        self.sensorKind = nil
        self.sensorPeripheralId = nil
        self.sensorDisplayName = nil
        self.rhOffset = 0
        self.tempOffsetF = 0
        self.lastRH = nil
        self.lastTempF = nil
        self.lastBatteryPercent = nil
        self.lastReadingAt = nil
    }

    public func linkSensor(kind: String, peripheralId: String, displayName: String) {
        sensorKind = kind
        sensorPeripheralId = peripheralId
        sensorDisplayName = displayName
        updatedAt = .now
        remoteSynced = false
    }

    public func unlinkSensor() {
        sensorKind = nil
        sensorPeripheralId = nil
        sensorDisplayName = nil
        lastRH = nil
        lastTempF = nil
        lastBatteryPercent = nil
        lastReadingAt = nil
        updatedAt = .now
        remoteSynced = false
    }

    public func applyReading(rh: Double, tempF: Double, batteryPercent: Int?, at date: Date = .now) {
        lastRH = rh
        lastTempF = tempF
        lastBatteryPercent = batteryPercent
        lastReadingAt = date
        updatedAt = date
    }

    public var stickCount: Int {
        items.reduce(0) { $0 + $1.quantity }
    }

    /// Lifetime sticks marked smoked across all inventory rows in this humidor.
    public var totalSmoked: Int {
        items.reduce(0) { $0 + $1.smokedCount }
    }

    public var locationDisplay: String? {
        let trimmed = locationLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Market basis: override ?? market ?? purchase (same as InventoryItemEntity.unitValueCents)
    public func marketValueCents(prices: [UUID: MarketPrice]) -> Int {
        items.reduce(0) { partial, item in
            partial + item.unitValueCents(prices: prices, basis: .market) * item.quantity
        }
    }

    /// Cost basis: purchase ?? override ?? 0 (same as InventoryItemEntity.unitValueCents)
    public func costBasisCents() -> Int {
        items.reduce(0) { partial, item in
            partial + item.unitValueCents(prices: [:], basis: .cost) * item.quantity
        }
    }
}

@Model
public final class InventoryItemEntity {
    @Attribute(.unique) public var id: UUID
    public var cigarId: UUID
    public var brand: String
    public var line: String
    public var vitola: String
    public var wrapper: String?
    public var country: String?
    public var lengthInches: Double?
    public var ringGauge: Int?
    public var quantity: Int
    public var purchasePriceCents: Int?
    public var overridePriceCents: Int?
    public var notes: String
    public var photoData: Data?
    public var captureMethodRaw: String
    public var dateAdded: Date
    public var updatedAt: Date
    public var remoteSynced: Bool
    public var smokedCount: Int

    public var humidor: HumidorEntity?

    public var captureMethod: CaptureMethod {
        get { CaptureMethod(rawValue: captureMethodRaw) ?? .manual }
        set { captureMethodRaw = newValue.rawValue }
    }

    public var displayName: String { "\(brand) \(line)" }

    /// Vitola + size only — never includes quantity (avoids “6×48 · ×6” confusion).
    public var subtitle: String {
        [vitola, sizeLabel].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Clear size: `6″ · 48 RG` instead of `6×48` (which reads like a count).
    public var sizeLabel: String? {
        guard let lengthInches, let ringGauge else { return nil }
        let length = lengthInches.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f″", lengthInches)
            : String(format: "%.2g″", lengthInches)
        return "\(length) · \(ringGauge) RG"
    }

    public var quantityLabel: String {
        "\(quantity) pcs"
    }

    public var onHandLabel: String {
        quantity == 1 ? "1 on hand" : "\(quantity) on hand"
    }

    public var smokedLabel: String {
        smokedCount == 1 ? "1 smoked" : "\(smokedCount) smoked"
    }

    /// Decrements on-hand by one and increments lifetime smoked. Returns false when already at 0.
    @discardableResult
    public func markSmoked() -> Bool {
        guard quantity > 0 else { return false }
        smokedCount += 1
        quantity -= 1
        updatedAt = .now
        remoteSynced = false
        return true
    }

    public init(
        id: UUID = UUID(),
        cigar: CatalogCigar,
        quantity: Int = 1,
        purchasePriceCents: Int? = nil,
        overridePriceCents: Int? = nil,
        notes: String = "",
        photoData: Data? = nil,
        captureMethod: CaptureMethod = .manual,
        humidor: HumidorEntity? = nil
    ) {
        self.id = id
        self.cigarId = cigar.id
        self.brand = cigar.brand
        self.line = cigar.line
        self.vitola = cigar.vitola
        self.wrapper = cigar.wrapper
        self.country = cigar.country
        self.lengthInches = cigar.lengthInches
        self.ringGauge = cigar.ringGauge
        self.quantity = quantity
        self.purchasePriceCents = purchasePriceCents
        self.overridePriceCents = overridePriceCents
        self.notes = notes
        self.photoData = photoData
        self.captureMethodRaw = captureMethod.rawValue
        self.dateAdded = .now
        self.updatedAt = .now
        self.remoteSynced = false
        self.smokedCount = 0
        self.humidor = humidor
    }

    public func unitValueCents(prices: [UUID: MarketPrice], basis: ValuationBasis) -> Int {
        switch basis {
        case .market:
            return overridePriceCents ?? prices[cigarId]?.priceCents ?? purchasePriceCents ?? 0
        case .cost:
            return purchasePriceCents ?? overridePriceCents ?? 0
        }
    }
}

@Model
public final class AliasEntity {
    @Attribute(.unique) public var id: UUID
    public var rawText: String
    public var cigarId: UUID
    public var createdAt: Date

    public init(rawText: String, cigarId: UUID) {
        self.id = UUID()
        self.rawText = rawText.lowercased()
        self.cigarId = cigarId
        self.createdAt = .now
    }
}

@Model
public final class CachedPriceEntity {
    @Attribute(.unique) public var id: UUID
    public var cigarId: UUID
    public var priceCents: Int
    public var source: String
    public var confidence: Double
    public var observedAt: Date

    public init(from price: MarketPrice) {
        self.id = price.id
        self.cigarId = price.cigarId
        self.priceCents = price.priceCents
        self.source = price.source
        self.confidence = price.confidence
        self.observedAt = price.observedAt
    }

    public var asMarketPrice: MarketPrice {
        MarketPrice(
            id: id,
            cigarId: cigarId,
            priceCents: priceCents,
            source: source,
            confidence: confidence,
            observedAt: observedAt
        )
    }
}

@Model
public final class ProfileEntity {
    @Attribute(.unique) public var id: UUID
    public var displayName: String
    public var avatarURL: String?
    public var leaderboardOptIn: Bool
    public var showAnonymizedRank: Bool
    public var city: String?
    public var createdAt: Date

    public init(from profile: Profile) {
        self.id = profile.id
        self.displayName = profile.displayName
        self.avatarURL = profile.avatarURL
        self.leaderboardOptIn = profile.leaderboardOptIn
        self.showAnonymizedRank = profile.showAnonymizedRank
        self.city = profile.city
        self.createdAt = profile.createdAt
    }

    public var asProfile: Profile {
        Profile(
            id: id,
            displayName: displayName,
            avatarURL: avatarURL,
            leaderboardOptIn: leaderboardOptIn,
            showAnonymizedRank: showAnonymizedRank,
            city: city,
            createdAt: createdAt
        )
    }
}
