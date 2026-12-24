import Foundation

enum CHCPage: String, CaseIterable, Identifiable {
    case home, pair, cigars, drinks, journal, archive, settings
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "square.grid.2x2"
        case .pair: return "magnifyingglass"
        case .cigars: return "archivebox"
        case .drinks: return "wineglass"
        case .journal: return "book"
        case .archive: return "tray.full"
        case .settings: return "plus.circle"
        }
    }

    func label(english: Bool) -> String {
        switch self {
        case .home: return english ? "Home" : "Inicio"
        case .pair: return english ? "Pairings" : "Maridajes"
        case .cigars: return english ? "My humidor" : "Mi humidor"
        case .drinks: return english ? "My bar" : "Mi bar"
        case .journal: return english ? "Journal" : "Diario"
        case .archive: return english ? "CHC archive" : "Archivo CHC"
        case .settings: return english ? "Data" : "Datos"
        }
    }
}

enum CHCCopy {
    static let flavorTags = [
        "cream", "cedar", "cocoa", "coffee", "leather", "pepper", "earth", "spice",
        "wood", "nuts", "honey", "sweet", "fruit", "vanilla", "caramel", "citrus", "smoke", "peat"
    ]

    static func tag(_ key: String, english: Bool) -> String {
        let names: [String: (String, String)] = [
            "cream": ("Crema", "Cream"),
            "cedar": ("Cedro", "Cedar"),
            "cocoa": ("Cacao", "Cocoa"),
            "coffee": ("Café", "Coffee"),
            "leather": ("Cuero", "Leather"),
            "pepper": ("Pimienta", "Pepper"),
            "earth": ("Tierra", "Earth"),
            "spice": ("Especias", "Spice"),
            "wood": ("Madera", "Wood"),
            "nuts": ("Frutos secos", "Nuts"),
            "honey": ("Miel", "Honey"),
            "sweet": ("Dulzor", "Sweetness"),
            "fruit": ("Fruta", "Fruit"),
            "vanilla": ("Vainilla", "Vanilla"),
            "caramel": ("Caramelo", "Caramel"),
            "citrus": ("Cítricos", "Citrus"),
            "smoke": ("Humo", "Smoke"),
            "peat": ("Turba", "Peat")
        ]
        guard let pair = names[key] else { return key }
        return english ? pair.1 : pair.0
    }

    static func season(_ raw: String, english: Bool) -> String {
        guard english else { return raw }
        switch raw {
        case "Primavera": return "Spring"
        case "Verano": return "Summer"
        case "Otoño": return "Fall"
        case "Invierno": return "Winter"
        default: return raw
        }
    }

    static func t(_ spanish: String, _ englishText: String, english: Bool) -> String {
        english ? englishText : spanish
    }

    static func today() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}
