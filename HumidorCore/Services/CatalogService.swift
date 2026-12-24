import Foundation

/// Seeded local cigar catalog + fuzzy search. Keeps ID cheap and offline-capable.
public final class CatalogService: @unchecked Sendable {
    public static let shared = CatalogService()

    private let cigars: [CatalogCigar]
    private let barcodeMap: [String: UUID]
    private let chcAliases: [String: [UUID]]

    public init(cigars: [CatalogCigar]? = nil) {
        let identity = cigars == nil ? Self.loadCHCIdentity() : CHCIdentityFile(cigars: [], aliases: [])
        var seeded = cigars ?? Self.seedCatalog()
        if cigars == nil {
            seeded = Self.merge(seeded, with: identity.cigars)
        }
        self.cigars = seeded
        var map: [String: UUID] = [:]
        for (code, cigar) in Self.seedBarcodes(catalog: seeded) {
            map[code] = cigar.id
        }
        self.barcodeMap = map
        self.chcAliases = Self.aliasMap(identity.aliases, catalog: seeded)
    }

    public var all: [CatalogCigar] { cigars }

    public func cigar(id: UUID) -> CatalogCigar? {
        cigars.first { $0.id == id }
    }

    public func search(_ query: String, limit: Int = 20) -> [CigarMatchCandidate] {
        let q = Self.normalize(query)
        guard !q.isEmpty else { return [] }

        var scored: [UUID: CigarMatchCandidate] = [:]
        if let aliasIDs = chcAliases[q] {
            for (index, id) in aliasIDs.enumerated() {
                guard let cigar = cigar(id: id) else { continue }
                scored[id] = CigarMatchCandidate(
                    cigar: cigar,
                    score: 4.0 - Double(index) * 0.01,
                    reason: "CHC name"
                )
            }
        }

        let tokens = q.split(separator: " ").map(String.init)
        for cigar in cigars {
            let hay = Self.normalize(
                [cigar.brand, cigar.line, cigar.vitola, cigar.wrapper, cigar.country, cigar.strength]
                    .compactMap { $0 }
                    .joined(separator: " ")
            )
            var score = 0.0
            var hits = 0
            for token in tokens {
                if hay.contains(token) {
                    hits += 1
                    score += token.count >= 4 ? 1.2 : 0.8
                }
                if Self.normalize(cigar.brand).hasPrefix(token) { score += 0.6 }
                if Self.normalize(cigar.line).hasPrefix(token) { score += 0.5 }
            }
            if hits == 0 { continue }
            score += Double(hits) / Double(tokens.count)
            if hay == q { score += 2 }
            if let existing = scored[cigar.id] {
                if score > existing.score {
                    scored[cigar.id] = CigarMatchCandidate(cigar: cigar, score: score, reason: existing.reason)
                }
            } else {
                scored[cigar.id] = CigarMatchCandidate(cigar: cigar, score: score, reason: "Catalog search")
            }
        }

        return scored.values.sorted { $0.score > $1.score }.prefix(limit).map { $0 }
    }

    public func resolveBarcode(_ code: String) -> [CigarMatchCandidate] {
        let cleaned = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = barcodeMap[cleaned], let cigar = cigar(id: id) else { return [] }
        return [CigarMatchCandidate(cigar: cigar, score: 1.0, reason: "Barcode match")]
    }

    public func resolveOCRTexts(_ texts: [String], aliases: [String: UUID] = [:]) -> [CigarMatchCandidate] {
        var results: [UUID: CigarMatchCandidate] = [:]
        let probes = texts + [texts.joined(separator: " ")]

        for text in probes {
            let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let aliasId = aliases[normalized], let cigar = cigar(id: aliasId) {
                results[cigar.id] = CigarMatchCandidate(cigar: cigar, score: 0.98, reason: "Learned alias")
                continue
            }
            let folded = Self.normalize(text)
            if let chcIDs = chcAliases[folded] {
                for id in chcIDs {
                    guard let cigar = cigar(id: id) else { continue }
                    let candidate = CigarMatchCandidate(cigar: cigar, score: 0.99, reason: "CHC name")
                    if let existing = results[cigar.id], existing.score >= candidate.score { continue }
                    results[cigar.id] = candidate
                }
                continue
            }
            for candidate in search(text, limit: 5) {
                let boosted = CigarMatchCandidate(
                    cigar: candidate.cigar,
                    score: candidate.score + 0.3,
                    reason: "Band OCR"
                )
                if let existing = results[candidate.cigar.id] {
                    if boosted.score > existing.score {
                        results[candidate.cigar.id] = boosted
                    }
                } else {
                    results[candidate.cigar.id] = boosted
                }
            }
        }

        return results.values.sorted { $0.score > $1.score }.prefix(8).map { $0 }
    }

    /// Fold accents, punctuation, and OpusX spelling so CHC names and band OCR share one key.
    public static func normalize(_ value: String) -> String {
        var folded = value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        folded = folded.replacingOccurrences(of: "’", with: "'")
        folded = folded.replacingOccurrences(of: "opusx", with: "opus x")
        folded = folded.replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
        return folded
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Seed data

    private static func seedCatalog() -> [CatalogCigar] {
        let rows: [(String, String, String, Double, Int, String, String, String)] = [
            ("Padron", "1964 Anniversary", "Diplomatico", 7.0, 50, "Maduro", "Nicaragua", "Full"),
            ("Padron", "1926 Serie", "No. 9", 5.25, 56, "Natural", "Nicaragua", "Full"),
            ("Padron", "Family Reserve", "No. 45", 6.0, 52, "Natural", "Nicaragua", "Full"),
            ("Arturo Fuente", "OpusX", "Perfecxion X", 6.25, 48, "Dominican", "Dominican Republic", "Full"),
            ("Arturo Fuente", "Hemingway", "Short Story", 4.0, 49, "Natural", "Dominican Republic", "Medium"),
            ("Arturo Fuente", "Don Carlos", "Robusto", 5.25, 52, "African Cameroon", "Dominican Republic", "Medium-Full"),
            ("Arturo Fuente", "8-5-8", "8-5-8", 6.0, 47, "Natural", "Dominican Republic", "Medium"),
            ("Oliva", "Serie V Melanio", "Figurado", 6.5, 52, "Sumatra", "Nicaragua", "Full"),
            ("Oliva", "Serie V", "Double Robusto", 5.0, 54, "Sun Grown", "Nicaragua", "Full"),
            ("My Father", "Le Bijou 1922", "Torpedo Box Pressed", 6.125, 52, "Habano Oscuro", "Nicaragua", "Full"),
            ("My Father", "The Judge", "Grand Robusto", 5.625, 52, "Habano Rosado", "Nicaragua", "Full"),
            ("Davidoff", "Winston Churchill", "The Late Hour Robusto", 5.0, 52, "Mexican San Andrés", "Dominican Republic", "Full"),
            ("Davidoff", "Aniversario", "No. 3", 6.0, 50, "Ecuadorian Connecticut", "Dominican Republic", "Medium"),
            ("Davidoff", "Grand Cru", "No. 2", 5.6, 43, "Ecuadorian Connecticut", "Dominican Republic", "Mild-Medium"),
            ("Cohiba", "Behike", "BHK 52", 4.7, 52, "Cuban", "Cuba", "Full"),
            ("Cohiba", "Siglo VI", "Siglo VI", 5.9, 52, "Cuban", "Cuba", "Medium-Full"),
            ("Cohiba", "Robusto", "Robusto", 4.9, 50, "Cuban", "Cuba", "Medium-Full"),
            ("Montecristo", "No. 2", "Pirámide", 6.1, 52, "Cuban", "Cuba", "Medium"),
            ("Partagas", "Serie D No. 4", "Robusto", 4.9, 50, "Cuban", "Cuba", "Full"),
            ("Romeo y Julieta", "Churchill", "Churchill", 7.0, 47, "Cuban", "Cuba", "Medium"),
            ("Hoyo de Monterrey", "Epicure No. 2", "Robusto", 4.9, 50, "Cuban", "Cuba", "Mild-Medium"),
            ("Bolivar", "Belicosos Finos", "Belicoso", 5.5, 52, "Cuban", "Cuba", "Full"),
            ("Ashton", "ESG", "22-Year Salute", 7.0, 49, "Dominican", "Dominican Republic", "Medium-Full"),
            ("Ashton", "VSG", "Robusto", 5.0, 50, "Dominican", "Dominican Republic", "Full"),
            ("Liga Privada", "No. 9", "Robusto", 5.0, 54, "Oscuro", "Nicaragua", "Full"),
            ("Liga Privada", "T52", "Belicoso", 6.0, 52, "Connecticut Broadleaf", "Nicaragua", "Full"),
            ("Drew Estate", "Undercrown Maduro", "Gran Toro", 6.0, 54, "San Andrés Maduro", "Nicaragua", "Medium-Full"),
            ("Drew Estate", "Acid", "Blue Blondie", 5.0, 50, "Connecticut", "Nicaragua", "Mild"),
            ("Alec Bradley", "Prensado", "Robusto", 5.0, 50, "Honduras", "Honduras", "Medium-Full"),
            ("Alec Bradley", "Black Market", "Punk", 4.5, 60, "Habano", "Honduras", "Medium-Full"),
            ("Rocky Patel", "Decade", "Toro", 6.5, 52, "Ecuadorian Sumatra", "Honduras", "Medium-Full"),
            ("Rocky Patel", "Vintage 1990", "Juniors", 4.0, 38, "Cameroon", "Honduras", "Medium"),
            ("CAO", "Brazilia", "Gol!", 5.0, 56, "Brazilian Maduro", "Nicaragua", "Full"),
            ("CAO", "Consigliere", "Soldier", 6.0, 54, "Connecticut Broadleaf", "Nicaragua", "Medium-Full"),
            ("Plasencia", "Alma Fuerte", "Generacion V", 6.0, 54, "Nicaraguan", "Nicaragua", "Full"),
            ("Plasencia", "Cosecha 149", "La Vega", 5.0, 52, "Nicaraguan", "Nicaragua", "Medium-Full"),
            ("Foundation", "The Tabernacle", "Broadleaf Toro", 6.25, 54, "Connecticut Broadleaf", "Nicaragua", "Full"),
            ("Foundation", "Charter Oak", "Maduro Grande", 6.0, 60, "Connecticut Broadleaf", "Nicaragua", "Medium"),
            ("Tatuaje", "Havana VI", "Nobles", 5.0, 50, "Ecuadorian Habano", "Nicaragua", "Medium-Full"),
            ("Tatuaje", "Black Label", "Petit Cazadores", 5.0, 50, "Ecuadorian Sumatra", "Nicaragua", "Full"),
            ("Caldwell", "Long Live The King", "Commandante", 6.0, 52, "San Andrés Maduro", "Dominican Republic", "Full"),
            ("Crowned Heads", "Mil Dias", "Edmundo", 5.0, 52, "Ecuadorian Habano", "Nicaragua", "Medium-Full"),
            ("Southern Draw", "Kudzu", "Toro", 6.0, 52, "Ecuadorian Connecticut", "Nicaragua", "Medium"),
            ("Warped", "La Hacienda", "Gran Robusto", 5.25, 52, "Ecuadorian Habano", "Nicaragua", "Medium"),
            ("Punch", "Punch Punch", "Corona Gorda", 5.6, 46, "Cuban", "Cuba", "Medium-Full"),
            ("La Aroma de Cuba", "Mi Amor", "Belicoso", 5.5, 54, "Mexican San Andrés", "Nicaragua", "Medium-Full"),
            ("Macanudo", "Cafe", "Hyde Park", 5.5, 49, "Connecticut Shade", "Dominican Republic", "Mild"),
            ("Montecristo", "White", "Toro", 6.0, 54, "Connecticut", "Dominican Republic", "Mild-Medium"),
            ("Romeo y Julieta", "1875", "Exhibicion No. 3", 6.0, 50, "Indonesian", "Dominican Republic", "Mild-Medium"),
            ("Gurkha", "Ghost", "Shadow", 6.0, 52, "Connecticut Broadleaf", "Dominican Republic", "Full"),
            ("Perdomo", "Reserve 10th Anniversary", "Champagne Epicure", 6.0, 54, "Connecticut", "Nicaragua", "Mild-Medium"),
            ("Perdomo", "Habano Bourbon Barrel-Aged", "Epicure", 6.0, 54, "Habano", "Nicaragua", "Medium-Full"),
            ("AJ Fernandez", "New World", "Dorado Toro", 6.0, 54, "Ecuadorian Connecticut", "Nicaragua", "Medium"),
            ("AJ Fernandez", "San Lotano", "Oval Toro", 6.0, 54, "Ecuadorian Habano", "Nicaragua", "Medium-Full"),
            ("E.P. Carrillo", "Pledge", "Apogee", 6.125, 52, "Sumatra", "Dominican Republic", "Full"),
            ("E.P. Carrillo", "Core Plus", "Natural Divinos", 6.0, 54, "Ecuadorian Connecticut", "Dominican Republic", "Medium"),
            ("Trinidad", "Fundadores", "Fundadores", 7.5, 40, "Cuban", "Cuba", "Medium-Full"),
            ("Ramon Allones", "Specially Selected", "Robusto", 4.9, 50, "Cuban", "Cuba", "Full"),
            ("H. Upmann", "Magnum 46", "Corona Gorda", 5.6, 46, "Cuban", "Cuba", "Medium"),
            ("Cuaba", "Divinos", "Perfecto", 4.3, 43, "Cuban", "Cuba", "Medium-Full"),
            ("Quai d'Orsay", "No. 50", "Robusto", 4.5, 50, "Cuban", "Cuba", "Mild-Medium"),
            ("Juan Lopez", "Seleccion No. 2", "Robusto", 4.9, 50, "Cuban", "Cuba", "Medium-Full"),
            ("San Cristobal de la Habana", "El Prado", "Robusto", 5.0, 50, "Cuban", "Cuba", "Medium"),
            ("La Flor Dominicana", "Air Bender", "Chisel", 6.5, 54, "Ecuadorian Habano", "Dominican Republic", "Full"),
            ("La Flor Dominicana", "Ligero", "Cabinet Oscuro L-400", 6.0, 50, "Dominican Ligero", "Dominican Republic", "Full"),
            ("Illusione", "68", "Corojo", 6.0, 52, "Corojo", "Nicaragua", "Medium-Full"),
            ("Dunbarton Tobacco & Trust", "Sobremesa", "Robusto Grande", 5.5, 54, "Ecuadorian Habano", "Nicaragua", "Medium-Full"),
            ("Dunbarton Tobacco & Trust", "Sobremesa Brûlée", "Blue", 5.5, 52, "Connecticut", "Nicaragua", "Mild-Medium"),
            ("Aladino", "Classic", "Robusto", 5.0, 50, "Corojo", "Honduras", "Medium"),
            ("Aganorsa Leaf", "Aniversario", "Toro", 6.0, 52, "Corojo", "Nicaragua", "Full"),
            ("RoMa Craft", "Crognolino", "Short Robusto", 4.0, 50, "San Andrés Maduro", "Nicaragua", "Full"),
            ("RoMa Craft", "Intemperance", "EC XVIII Wharf Rat", 5.0, 50, "Ecuadorian Connecticut", "Nicaragua", "Mild-Medium"),
            ("Brick House", "Mighty Mighty", "Toro", 6.0, 60, "Nicaraguan Habano", "Nicaragua", "Medium"),
            ("Nub", "Cameroon", "460", 4.0, 60, "Cameroon", "Nicaragua", "Medium"),
            ("Avo", "Classic", "No. 2", 6.0, 50, "Connecticut", "Dominican Republic", "Mild-Medium"),
            ("Camacho", "Corojo", "Robusto", 5.0, 50, "Corojo", "Honduras", "Full"),
            ("H. Upmann", "The Banker", "Currency", 6.0, 52, "Ecuadorian Habano", "Dominican Republic", "Medium-Full"),
            ("Aging Room", "Quattro Nicaragua", "Espressivo", 6.0, 54, "Nicaraguan", "Nicaragua", "Full"),
            ("San Cristobal", "Quintessence", "Robusto", 5.0, 50, "Ecuadorian Habano", "Nicaragua", "Medium-Full"),
            ("My Father", "Flor de las Antillas", "Toro", 6.0, 52, "Sun Grown", "Nicaragua", "Medium"),
            ("Oliva", "Connecticut Reserve", "Robusto", 5.0, 50, "Connecticut", "Nicaragua", "Mild-Medium"),
            ("Padron", "Damaso", "No. 12", 5.0, 50, "Connecticut", "Nicaragua", "Mild-Medium"),
            ("Arturo Fuente", "Chateau Fuente", "King T", 7.0, 49, "Natural", "Dominican Republic", "Medium"),
            ("Drew Estate", "Deadwood", "Sweet Jane", 5.0, 46, "Connecticut Broadleaf", "Nicaragua", "Medium"),
            ("Cohiba", "Blue", "Robusto", 5.0, 50, "Connecticut", "Dominican Republic", "Mild-Medium"),
            ("Montecristo", "Espada", "Guard", 6.0, 50, "Nicaraguan", "Nicaragua", "Medium-Full"),
            ("Jose L. Piedra", "Cazadores", "Cazadores", 5.9, 44, "Cuban", "Cuba", "Medium"),
            ("Diamond Crown", "Maximus", "No. 4", 5.5, 54, "Connecticut", "Dominican Republic", "Medium"),
            ("Kristoff", "San Andres", "Robusto", 5.5, 54, "Mexican San Andrés", "Dominican Republic", "Medium-Full"),
            ("Room101", "Farce", "Robusto", 5.0, 50, "San Andrés Maduro", "Dominican Republic", "Full"),
            ("Joya de Nicaragua", "Antaño 1970", "Gran Consul", 4.75, 60, "Nicaraguan", "Nicaragua", "Full"),
            ("Joya de Nicaragua", "Cuatro Cinco", "Edición Suprema", 6.0, 54, "Nicaraguan", "Nicaragua", "Full"),
            ("Tatuaje", "Fausto FT140", "Toro", 6.0, 50, "Ecuadorian Habano", "Nicaragua", "Full"),
            ("Crowned Heads", "Four Kicks", "Corona Gorda", 5.6, 46, "Ecuadorian Habano", "Nicaragua", "Medium"),
            ("Foundation", "El Gueguense", "Toro", 6.0, 52, "Corojo", "Nicaragua", "Medium-Full"),
            ("E.P. Carrillo", "La Historia", "El Senador", 5.4, 52, "Mexican San Andrés", "Dominican Republic", "Full"),
            ("Arturo Fuente", "Añejo", "No. 48", 5.5, 48, "Maduro", "Dominican Republic", "Full"),
            ("Arturo Fuente", "Gran Reserva", "Cuban Belicoso", 5.25, 52, "Natural", "Dominican Republic", "Medium"),
            ("Arturo Fuente", "Rosado Sungrown", "Magnum R", 5.5, 52, "Ecuadorian Rosado", "Dominican Republic", "Medium-Full"),
            ("Arturo Fuente", "Casa Cuba", "Divine Inspiration", 5.5, 52, "Dominican", "Dominican Republic", "Medium"),
            ("Arturo Fuente", "OpusX", "Super Fly", 5.0, 50, "Dominican", "Dominican Republic", "Full"),
            ("Arturo Fuente", "Hemingway", "Classic", 7.0, 48, "African Cameroon", "Dominican Republic", "Medium"),
            ("Arturo Fuente", "Don Carlos", "Eye of the Shark", 5.0, 52, "African Cameroon", "Dominican Republic", "Medium-Full"),
            ("Arturo Fuente", "Fuente Fuente", "OpusX Angel's Share Robusto", 5.25, 50, "Dominican", "Dominican Republic", "Full"),
            ("Arturo Fuente", "Double Chateau", "Fuente", 6.75, 50, "Natural", "Dominican Republic", "Medium"),
            ("Arturo Fuente", "Hungaros", "Pyramid", 6.0, 52, "Natural", "Dominican Republic", "Medium"),
            ("Davidoff", "Nicaragua", "Robusto", 5.0, 50, "Nicaraguan", "Nicaragua", "Medium-Full"),
            ("Davidoff", "Escurio", "Robusto", 5.0, 50, "Ecuadorian Habano", "Dominican Republic", "Medium-Full"),
            ("Davidoff", "Yamasa", "Robusto", 5.0, 50, "Dominican", "Dominican Republic", "Full"),
            ("Davidoff", "Millennium Blend", "Robusto", 5.0, 50, "Ecuadorian Connecticut", "Dominican Republic", "Medium"),
            ("Davidoff", "Winston Churchill", "The Raconteur Toro", 6.0, 54, "Mexican San Andrés", "Dominican Republic", "Full"),
            ("Davidoff", "Aniversario", "Special T", 6.0, 52, "Ecuadorian Connecticut", "Dominican Republic", "Medium"),
            ("Davidoff", "Grand Cru", "Robusto", 5.0, 50, "Ecuadorian Connecticut", "Dominican Republic", "Mild-Medium"),
            ("Davidoff", "Signature", "No. 2", 6.0, 38, "Connecticut", "Dominican Republic", "Mild"),
            ("Davidoff", "Primeros", "Dominican Maduro", 4.0, 29, "Maduro", "Dominican Republic", "Medium"),
            ("Cohiba", "Esplendidos", "Churchill", 7.0, 47, "Cuban", "Cuba", "Medium-Full"),
            ("Cohiba", "Lanceros", "Lancero", 7.5, 38, "Cuban", "Cuba", "Medium-Full"),
            ("Cohiba", "Siglo II", "Siglo II", 5.1, 42, "Cuban", "Cuba", "Medium"),
            ("Cohiba", "Siglo IV", "Siglo IV", 5.6, 46, "Cuban", "Cuba", "Medium-Full"),
            ("Cohiba", "Medio Siglo", "Robusto", 4.0, 52, "Cuban", "Cuba", "Medium-Full"),
            ("Cohiba", "Maduro 5", "Secretos", 4.3, 40, "Cuban Maduro", "Cuba", "Full"),
            ("Cohiba", "Behike", "BHK 54", 5.6, 54, "Cuban", "Cuba", "Full"),
            ("Cohiba", "Red Dot", "Robusto", 5.0, 50, "Cameroon", "Dominican Republic", "Medium"),
            ("Cohiba", "Black", "Robusto", 5.0, 50, "Connecticut Broadleaf", "Dominican Republic", "Full"),
            ("Cohiba", "Connecticut", "Robusto", 5.0, 50, "Connecticut", "Dominican Republic", "Mild-Medium"),
            ("Padron", "1964 Anniversary", "Exclusivo", 5.5, 50, "Natural", "Nicaragua", "Full"),
            ("Padron", "1926 Serie", "No. 6", 4.75, 50, "Natural", "Nicaragua", "Full"),
            ("Padron", "Family Reserve", "No. 50", 5.0, 50, "Maduro", "Nicaragua", "Full"),
            ("Padron", "Serie 3000", "Robusto", 5.0, 50, "Natural", "Nicaragua", "Medium-Full"),
            ("Padron", "Serie 2000", "Robusto", 5.0, 50, "Natural", "Nicaragua", "Medium"),
            ("Montecristo", "No. 4", "Corona", 5.1, 42, "Cuban", "Cuba", "Medium"),
            ("Montecristo", "Edmundo", "Edmundo", 5.3, 52, "Cuban", "Cuba", "Medium"),
            ("Montecristo", "Open Eagle", "Robusto", 5.0, 54, "Cuban", "Cuba", "Medium"),
            ("Montecristo", "Classic", "Robusto", 5.0, 50, "Connecticut", "Dominican Republic", "Mild-Medium"),
            ("Oliva", "Serie V Melanio", "Robusto", 5.0, 52, "Sumatra", "Nicaragua", "Full"),
            ("Oliva", "Serie O", "Robusto", 5.0, 50, "Habano", "Nicaragua", "Medium"),
            ("Oliva", "Serie G", "Robusto", 5.0, 50, "Cameroon", "Nicaragua", "Mild-Medium"),
            ("Oliva", "Master Blends 3", "Robusto", 5.0, 50, "Sun Grown", "Nicaragua", "Full"),
            ("My Father", "Le Bijou 1922", "Grand Robusto", 5.625, 55, "Habano Oscuro", "Nicaragua", "Full"),
            ("My Father", "Connecticut", "Robusto", 5.0, 50, "Connecticut", "Nicaragua", "Mild-Medium"),
            ("My Father", "La Opulencia", "Toro", 6.0, 52, "Ecuadorian Rosado", "Nicaragua", "Medium-Full"),
            ("Liga Privada", "No. 9", "Corona Viva", 6.0, 46, "Oscuro", "Nicaragua", "Full"),
            ("Liga Privada", "Único Serie", "Dirty Rat", 5.0, 44, "Oscuro", "Nicaragua", "Full"),
            ("Liga Privada", "H99", "Toro", 6.0, 52, "Habano", "Nicaragua", "Full"),
            ("Romeo y Julieta", "Wide Churchill", "Wide Churchill", 5.1, 55, "Cuban", "Cuba", "Medium"),
            ("Partagas", "Lusitanias", "Double Corona", 7.6, 49, "Cuban", "Cuba", "Full"),
            ("Partagas", "Serie P No. 2", "Pirámide", 6.1, 52, "Cuban", "Cuba", "Full"),
            ("Hoyo de Monterrey", "Double Coronas", "Double Corona", 7.6, 49, "Cuban", "Cuba", "Mild-Medium"),
            ("Hoyo de Monterrey", "Epicure No. 1", "Corona Gorda", 5.6, 46, "Cuban", "Cuba", "Mild-Medium"),
            ("Ashton", "Cabinet", "No. 7", 6.0, 50, "Connecticut", "Dominican Republic", "Mild-Medium"),
            ("Ashton", "Classic", "8-9-8", 6.5, 44, "Connecticut", "Dominican Republic", "Mild"),
            ("Ashton", "Magnum", "Robusto", 5.0, 50, "Connecticut", "Dominican Republic", "Mild-Medium"),
            ("Drew Estate", "Undercrown Shade", "Gran Toro", 6.0, 54, "Connecticut", "Nicaragua", "Mild-Medium"),
            ("Drew Estate", "Herrera Esteli", "Robusto Deluxe", 5.0, 52, "Ecuadorian Habano", "Nicaragua", "Medium-Full"),
            ("Drew Estate", "Kentucky Fire Cured", "Just a Friend", 5.0, 48, "Dark Fired", "Nicaragua", "Medium"),
            ("Plasencia", "Alma del Campo", "Tribu", 5.5, 54, "Nicaraguan", "Nicaragua", "Medium-Full"),
            ("Plasencia", "Reserva Original", "Robusto", 5.0, 50, "Nicaraguan", "Nicaragua", "Medium"),
            ("Plasencia", "Sixto I", "Hexagono", 6.0, 56, "Nicaraguan", "Nicaragua", "Full"),
        ]

        return rows.map { brand, line, vitola, length, ring, wrapper, country, strength in
            CatalogCigar(
                id: StableUUID.cigarID(brand: brand, line: line, vitola: vitola),
                brand: brand,
                line: line,
                vitola: vitola,
                lengthInches: length,
                ringGauge: ring,
                wrapper: wrapper,
                country: country,
                strength: strength
            )
        }
    }

    private static func seedBarcodes(catalog: [CatalogCigar]) -> [(String, CatalogCigar)] {
        // Representative UPCs for demo / offline barcode path.
        let pairs: [(String, String, String)] = [
            ("081470201145", "Padron", "1964 Anniversary"),
            ("081470201152", "Padron", "1926 Serie"),
            ("089830210011", "Arturo Fuente", "OpusX"),
            ("089830210028", "Arturo Fuente", "Hemingway"),
            ("081228901203", "Oliva", "Serie V Melanio"),
            ("081228901210", "Oliva", "Serie V"),
            ("085246800314", "My Father", "Le Bijou 1922"),
            ("085246800321", "My Father", "The Judge"),
            ("076650123456", "Davidoff", "Winston Churchill"),
            ("076650123463", "Liga Privada", "No. 9"),
            ("076650123470", "Liga Privada", "T52"),
            ("076650123487", "Drew Estate", "Undercrown Maduro"),
            ("076650123494", "Rocky Patel", "Decade"),
            ("076650123500", "Plasencia", "Alma Fuerte"),
            ("076650123517", "Foundation", "The Tabernacle"),
            ("076650123524", "Tatuaje", "Havana VI"),
            ("076650123531", "CAO", "Brazilia"),
            ("076650123548", "Alec Bradley", "Prensado"),
            ("076650123555", "Perdomo", "Reserve 10th Anniversary"),
            ("076650123562", "E.P. Carrillo", "Pledge")
        ]

        return pairs.compactMap { code, brand, line in
            guard let cigar = catalog.first(where: { $0.brand == brand && $0.line == line }) else { return nil }
            return (code, cigar)
        }
    }

    private static func merge(_ base: [CatalogCigar], with extra: [CHCIdentityCigar]) -> [CatalogCigar] {
        var merged = base
        var seen = Set(base.map { skuKey(brand: $0.brand, line: $0.line, vitola: $0.vitola) })
        for row in extra {
            let key = skuKey(brand: row.brand, line: row.line, vitola: row.vitola)
            guard seen.insert(key).inserted else { continue }
            merged.append(
                CatalogCigar(
                    id: StableUUID.cigarID(brand: row.brand, line: row.line, vitola: row.vitola),
                    brand: row.brand,
                    line: row.line,
                    vitola: row.vitola,
                    lengthInches: row.lengthInches,
                    ringGauge: row.ringGauge,
                    wrapper: row.wrapper,
                    country: row.country,
                    strength: row.strength
                )
            )
        }
        return merged
    }

    private static func aliasMap(_ aliases: [CHCIdentityAlias], catalog: [CatalogCigar]) -> [String: [UUID]] {
        var bySKU: [String: UUID] = [:]
        for cigar in catalog {
            bySKU[skuKey(brand: cigar.brand, line: cigar.line, vitola: cigar.vitola)] = cigar.id
        }
        var map: [String: [UUID]] = [:]
        for alias in aliases {
            let key = normalize(alias.name)
            let sku = skuKey(brand: alias.brand, line: alias.line, vitola: alias.vitola)
            guard !key.isEmpty, let id = bySKU[sku] else { continue }
            if map[key, default: []].contains(id) { continue }
            map[key, default: []].append(id)
        }
        return map
    }

    private static func skuKey(brand: String, line: String, vitola: String) -> String {
        [normalize(brand), normalize(line), normalize(vitola)].joined(separator: "|")
    }

    private static func loadCHCIdentity() -> CHCIdentityFile {
        let bundles = [Bundle.main, Bundle(for: CatalogBundleToken.self)]
        for bundle in bundles {
            guard let url = bundle.url(forResource: "chc_cigar_identity", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let decoded = try? JSONDecoder().decode(CHCIdentityFile.self, from: data)
            else { continue }
            return decoded
        }
        return CHCIdentityFile(cigars: [], aliases: [])
    }
}

private final class CatalogBundleToken {}

private struct CHCIdentityFile: Codable {
    var cigars: [CHCIdentityCigar]
    var aliases: [CHCIdentityAlias]
}

private struct CHCIdentityCigar: Codable {
    var brand: String
    var line: String
    var vitola: String
    var lengthInches: Double?
    var ringGauge: Int?
    var wrapper: String?
    var country: String?
    var strength: String?
}

private struct CHCIdentityAlias: Codable {
    var name: String
    var brand: String
    var line: String
    var vitola: String
}
