import SwiftUI

struct PairingsView: View {
    private let service = CigarPairingService.shared
    @State private var section: PairingsSection = .bar
    @State private var query = ""

    private enum PairingsSection: String, Hashable {
        case bar, book, calendar
    }

    var body: some View {
        ZStack {
            HumidorBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                    summaryCard
                    HumidorSegmentedControl(
                        options: [
                            (.bar, "Bar"),
                            (.book, "Book"),
                            (.calendar, "Calendar")
                        ],
                        selection: $section
                    )
                    searchField
                    switch section {
                    case .bar:
                        barList
                    case .book:
                        pairingList(filtered(service.bookPairings), empty: "No book pairings match that search.")
                    case .calendar:
                        pairingList(filtered(service.calendarPairings), empty: "No calendar pairings match that search.")
                    }
                }
                .padding(HumidorTheme.pagePadding)
            }
        }
        .onChange(of: section) { _, _ in
            query = ""
        }
        .navigationTitle("Pairings")
        .navigationBarTitleDisplayMode(.inline)
        .humidorPrincipalTitle("Pairings")
        .humidorNavigationChrome()
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CHC bar and archive")
                .font(HumidorFont.display(.title3, weight: .medium))
                .foregroundStyle(HumidorTheme.ash)
            Text("\(service.barDrinks.count) drinks and \(service.humidorReferences.count) cigars from the CHC collection. The site records the references, not bottle counts. Book pairings are marked undisputed; calendar rows are recommendations.")
                .font(HumidorFont.body(.subheadline))
                .foregroundStyle(HumidorTheme.mist)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(HumidorTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius, material: true))
    }

    private var searchField: some View {
        TextField(searchPrompt, text: $query)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(HumidorFont.body(.body))
            .foregroundStyle(HumidorTheme.ash)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(HumidorCardBackground(radius: HumidorTheme.controlRadius))
    }

    private var searchPrompt: String {
        switch section {
        case .bar: return "Search drinks"
        case .book, .calendar: return "Search cigar or drink"
        }
    }

    private var barList: some View {
        let drinks = filteredDrinks
        return VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
            if drinks.isEmpty {
                EmptyStateView(
                    title: "No drinks match",
                    message: "Try a bottle name or a category such as cognac or rum.",
                    glyph: .empty
                )
            } else {
                ForEach(groupedDrinks(drinks), id: \.category) { group in
                    VStack(alignment: .leading, spacing: HumidorTheme.rowGap) {
                        SectionHeader(title: group.category)
                        ForEach(group.drinks) { drink in
                            NavigationLink {
                                DrinkPairingDetailView(drinkName: drink.name)
                            } label: {
                                drinkRow(drink)
                            }
                            .buttonStyle(HumidorPressStyle())
                        }
                    }
                }
            }
        }
    }

    private func pairingList(_ rows: [CHCArchivePairing], empty: String) -> some View {
        VStack(alignment: .leading, spacing: HumidorTheme.rowGap) {
            if rows.isEmpty {
                EmptyStateView(title: "No pairings match", message: empty, glyph: .empty)
            } else {
                ForEach(rows) { row in
                    NavigationLink {
                        DrinkPairingDetailView(drinkName: row.drink)
                    } label: {
                        pairingRow(row)
                    }
                    .buttonStyle(HumidorPressStyle())
                }
            }
        }
    }

    private func drinkRow(_ drink: PairingBarDrink) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(drink.name)
                    .font(HumidorFont.body(.subheadline, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                Text(drinkDetail(drink))
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(HumidorTheme.muted)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(HumidorTheme.muted)
        }
        .padding(HumidorTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HumidorCardBackground())
    }

    private func pairingRow(_ row: CHCArchivePairing) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.cigar)
                    .font(HumidorFont.body(.subheadline, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                Spacer(minLength: 8)
                Text(row.category)
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(HumidorTheme.brass)
            }
            Text(row.drink)
                .font(HumidorFont.body(.subheadline))
                .foregroundStyle(HumidorTheme.mist)
            Text(row.note)
                .font(HumidorFont.body(.caption))
                .foregroundStyle(HumidorTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Text(row.sourceLabel)
                if let season = row.season {
                    Text(season.capitalized)
                }
                if let score = row.score, let scale = row.scale {
                    Text(String(format: "%.1f / %.0f", score, scale))
                        .monospacedDigit()
                } else if row.status == "book" {
                    Text("Undisputed")
                }
            }
            .font(HumidorFont.body(.caption2))
            .foregroundStyle(HumidorTheme.muted)
        }
        .padding(HumidorTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HumidorCardBackground())
    }

    private var filteredDrinks: [PairingBarDrink] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return service.barDrinks }
        return service.barDrinks.filter {
            $0.name.localizedCaseInsensitiveContains(needle)
                || $0.category.localizedCaseInsensitiveContains(needle)
                || $0.tags.contains { $0.localizedCaseInsensitiveContains(needle) }
        }
    }

    private func filtered(_ rows: [CHCArchivePairing]) -> [CHCArchivePairing] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return rows }
        return rows.filter {
            $0.cigar.localizedCaseInsensitiveContains(needle)
                || $0.drink.localizedCaseInsensitiveContains(needle)
                || $0.note.localizedCaseInsensitiveContains(needle)
        }
    }

    private func groupedDrinks(_ drinks: [PairingBarDrink]) -> [(category: String, drinks: [PairingBarDrink])] {
        let categories = drinks.map(\.category).uniquedPreservingOrder()
        return categories.map { category in
            (category, drinks.filter { $0.category == category })
        }
    }

    private func drinkDetail(_ drink: PairingBarDrink) -> String {
        var parts = [drink.category]
        if let intensity = drink.intensity, let body = drink.body {
            parts.append("Intensity \(intensity) · body \(body)")
        } else {
            parts.append("Profile incomplete")
        }
        if !drink.tags.isEmpty {
            parts.append(drink.tags.prefix(3).joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }
}

struct DrinkPairingDetailView: View {
    let drinkName: String
    private let service = CigarPairingService.shared

    var body: some View {
        let drink = service.drink(named: drinkName)
        let matches = service.cigars(forDrink: drinkName, limit: 8)
        ZStack {
            HumidorBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(drink?.name ?? drinkName)
                            .font(HumidorFont.display(.title2, weight: .medium))
                            .foregroundStyle(HumidorTheme.ash)
                        Text(drink?.category ?? "CHC pairing")
                            .font(HumidorFont.body(.subheadline))
                            .foregroundStyle(HumidorTheme.brass)
                        if let drink {
                            Text(profileLine(drink))
                                .font(HumidorFont.body(.caption))
                                .foregroundStyle(HumidorTheme.muted)
                            if !drink.tags.isEmpty {
                                Text(drink.tags.joined(separator: " · "))
                                    .font(HumidorFont.body(.subheadline))
                                    .foregroundStyle(HumidorTheme.mist)
                            }
                        } else {
                            Text("This drink appears in the CHC archive. It is not one of the 53 bar references.")
                                .font(HumidorFont.body(.subheadline))
                                .foregroundStyle(HumidorTheme.mist)
                        }
                    }

                    VStack(alignment: .leading, spacing: HumidorTheme.rowGap) {
                        SectionHeader(title: "Cigars that sit with it")
                        if matches.isEmpty {
                            EmptyStateView(
                                title: "No scored cigars yet",
                                message: "This drink needs intensity, body, and flavor notes before the CHC model can rank cigars.",
                                glyph: .empty
                            )
                        } else {
                            ForEach(matches) { match in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(match.cigar)
                                            .font(HumidorFont.body(.subheadline, weight: .medium))
                                            .foregroundStyle(HumidorTheme.ash)
                                        Spacer(minLength: 8)
                                        if let score = match.score {
                                            Text(String(format: "%.1f / 10", score))
                                                .font(HumidorFont.body(.caption))
                                                .foregroundStyle(HumidorTheme.brass)
                                                .monospacedDigit()
                                        }
                                    }
                                    Text(match.note)
                                        .font(HumidorFont.body(.caption))
                                        .foregroundStyle(HumidorTheme.mist)
                                    Text(match.sourceLabel)
                                        .font(HumidorFont.body(.caption2))
                                        .foregroundStyle(HumidorTheme.muted)
                                }
                                .padding(HumidorTheme.cardPadding)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(HumidorCardBackground())
                            }
                        }
                    }
                }
                .padding(HumidorTheme.pagePadding)
            }
        }
        .navigationTitle(drink?.name ?? drinkName)
        .navigationBarTitleDisplayMode(.inline)
        .humidorNavigationChrome()
    }

    private func profileLine(_ drink: PairingBarDrink) -> String {
        if let intensity = drink.intensity, let body = drink.body {
            return "Intensity \(intensity) / 10 · body \(body) / 10"
        }
        return "Intensity and body were not recorded for this reference."
    }
}

private extension Array where Element == String {
    func uniquedPreservingOrder() -> [String] {
        var seen = Set<String>()
        return filter { seen.insert($0).inserted }
    }
}
