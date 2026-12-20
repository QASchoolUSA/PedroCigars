import Foundation
import SwiftData

/// Pushes local humidors/inventory to Supabase when configured.
public actor SyncService {
    private let config: AppConfig
    private let rest: SupabaseREST?

    public init(config: AppConfig = .shared) {
        self.config = config
        if let url = config.supabaseURL, !config.isDemoMode {
            self.rest = SupabaseREST(baseURL: url, anonKey: config.supabaseAnonKey)
        } else {
            self.rest = nil
        }
    }

    public func pushAll(humidors: [HumidorEntity], userId: UUID) async {
        guard let rest else { return }

        for humidor in humidors {
            let remoteHumidor = RemoteHumidor(from: humidor, userId: userId)
            try? await rest.upsert(table: "humidors", row: remoteHumidor)

            for item in humidor.items {
                let remoteItem = RemoteInventoryItem(from: item, userId: userId, humidorId: humidor.id)
                try? await rest.upsert(table: "inventory_items", row: remoteItem)
            }
        }
    }

    public func pushProfile(_ profile: Profile) async {
        guard let rest else { return }
        let remote = RemoteProfilePayload(from: profile)
        try? await rest.upsert(table: "profiles", row: remote)
    }
}

private struct RemoteHumidor: Encodable {
    let id: UUID
    let user_id: UUID
    let name: String
    let type: String
    let capacity: Int
    let target_rh: Double
    let notes: String
    let updated_at: Date

    init(from humidor: HumidorEntity, userId: UUID) {
        id = humidor.id
        user_id = userId
        name = humidor.name
        type = humidor.typeRaw
        capacity = humidor.capacity
        target_rh = humidor.targetRH
        notes = humidor.notes
        updated_at = humidor.updatedAt
    }
}

private struct RemoteInventoryItem: Encodable {
    let id: UUID
    let user_id: UUID
    let humidor_id: UUID
    let cigar_id: UUID
    let brand: String
    let line: String
    let vitola: String
    let quantity: Int
    let smoked_count: Int
    let purchase_price_cents: Int?
    let override_price_cents: Int?
    let notes: String
    let capture_method: String
    let date_added: Date

    init(from item: InventoryItemEntity, userId: UUID, humidorId: UUID) {
        id = item.id
        user_id = userId
        humidor_id = humidorId
        cigar_id = item.cigarId
        brand = item.brand
        line = item.line
        vitola = item.vitola
        quantity = item.quantity
        smoked_count = item.smokedCount
        purchase_price_cents = item.purchasePriceCents
        override_price_cents = item.overridePriceCents
        notes = item.notes
        capture_method = item.captureMethodRaw
        date_added = item.dateAdded
    }
}

private struct RemoteProfilePayload: Encodable {
    let id: UUID
    let display_name: String
    let avatar_url: String?
    let leaderboard_opt_in: Bool
    let show_anonymized_rank: Bool
    let city: String?

    init(from profile: Profile) {
        id = profile.id
        display_name = profile.displayName
        avatar_url = profile.avatarURL
        leaderboard_opt_in = profile.leaderboardOptIn
        show_anonymized_rank = profile.showAnonymizedRank
        city = profile.city
    }
}
