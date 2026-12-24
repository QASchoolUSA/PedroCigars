import SwiftUI

struct CHCArchiveScreen: View {
    @ObservedObject var store: CHCNotebookStore
    var onLog: (CHCArchiveRecord) -> Void

    @State private var search = ""
    @State private var origin = "all"
    @State private var season = "all"
    @State private var limit = 30

    private var english: Bool { store.isEnglish }
    private let records = CigarPairingService.shared.archiveRecords

    private var visible: [CHCArchiveRecord] {
        let needle = search.lowercased()
        return records.filter { record in
            let originOK = origin == "all" || record.status == origin
            let seasonOK = season == "all" || record.season == season
            let haystack = [record.cigar, record.drink, record.note, record.noteEN ?? "", record.rating ?? "", record.source ?? "", record.week ?? "", record.season ?? "", record.format ?? "", record.abv ?? ""]
                .joined(separator: " ")
                .lowercased()
            return originOK && seasonOK && (needle.isEmpty || haystack.contains(needle))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CHCPageHead(
                title: CHCCopy.t("Archivo CHC", "CHC archive", english: english),
                detail: CHCCopy.t(
                    "Documentación original recuperada · marzo y abril de 2026.",
                    "Original recovered records · March and April 2026.",
                    english: english
                )
            )
            CHCNotice(text: CHCCopy.t(
                "El libro declara experiencias personales, pero no existe confirmación individual recuperada. El calendario contiene sugerencias, no pruebas. Las puntuaciones conservan su escala original.",
                "The book states personal experiences, but individual confirmation was not recovered. The calendar contains suggestions, not tests. Ratings retain their original scale.",
                english: english
            ))
            TextField(CHCCopy.t("Buscar cigarro o bebida…", "Search cigar or drink…", english: english), text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .frame(minHeight: 43)
                .background(CHCTheme.field)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CHCTheme.line, lineWidth: 1))
                .foregroundStyle(CHCTheme.text)
                .onChange(of: search) { _, _ in limit = 30 }
            Picker("Origin", selection: $origin) {
                Text(CHCCopy.t("Todos los orígenes", "All origins", english: english)).tag("all")
                Text(CHCCopy.t("Libro maestro", "Master book", english: english)).tag("book")
                Text(CHCCopy.t("Plan / fichas", "Plan / records", english: english)).tag("planned")
            }
            .pickerStyle(.menu)
            .tint(CHCTheme.gold)
            .onChange(of: origin) { _, _ in limit = 30 }
            Picker("Season", selection: $season) {
                Text(CHCCopy.t("Todas las estaciones", "All seasons", english: english)).tag("all")
                ForEach(["Primavera", "Verano", "Otoño", "Invierno"], id: \.self) { value in
                    Text(CHCCopy.season(value, english: english)).tag(value)
                }
            }
            .pickerStyle(.menu)
            .tint(CHCTheme.gold)
            .onChange(of: season) { _, _ in limit = 30 }
            Text("\(visible.count) \(CHCCopy.t("fichas", "records", english: english))")
                .font(HumidorFont.body(14))
                .foregroundStyle(CHCTheme.muted)
            CHCPanel {
                VStack(alignment: .leading, spacing: 0) {
                    if visible.isEmpty {
                        CHCEmpty(text: CHCCopy.t("No hay resultados.", "No results.", english: english))
                    } else {
                        ForEach(Array(visible.prefix(limit))) { record in
                            row(record)
                        }
                    }
                }
            }
            if visible.count > limit {
                HStack {
                    Spacer()
                    CHCButton(title: CHCCopy.t("Mostrar más", "Show more", english: english)) {
                        limit += 30
                    }
                    Spacer()
                }
            }
        }
    }

    private func row(_ record: CHCArchiveRecord) -> some View {
        let note: String = {
            if english, let englishNote = record.noteEN, !englishNote.isEmpty { return englishNote }
            return record.note
        }()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    CHCBadge(
                        text: record.status == "book"
                            ? CHCCopy.t("Libro original · sin confirmar", "Original book · unconfirmed", english: english)
                            : CHCCopy.t("Recomendación original", "Original recommendation", english: english),
                        tone: .gray
                    )
                    Text("\(record.cigar) + \(record.drink)")
                        .font(HumidorFont.body(18, weight: .semibold))
                        .foregroundStyle(CHCTheme.text)
                    Text(note + (english && (record.noteEN == nil || record.noteEN?.isEmpty == true) ? " (ES original)" : ""))
                        .font(HumidorFont.body(15))
                        .foregroundStyle(CHCTheme.muted)
                    Text(archiveDetail(record))
                        .font(HumidorFont.body(13))
                        .foregroundStyle(CHCTheme.muted)
                    CHCButton(title: CHCCopy.t("Registrar mi experiencia", "Log my tasting", english: english)) {
                        onLog(record)
                    }
                }
                Spacer(minLength: 4)
                if let score = record.score {
                    CHCScore(
                        value: String(format: "%.1f", score),
                        suffix: record.scale.map { "/\(formatScale($0))" } ?? ""
                    )
                } else {
                    Text(CHCCopy.t("Indiscutible", "Undisputed", english: english))
                        .font(HumidorFont.body(14))
                        .foregroundStyle(CHCTheme.muted)
                        .multilineTextAlignment(.trailing)
                }
            }
            Rectangle().fill(CHCTheme.line).frame(height: 1)
        }
        .padding(.vertical, 12)
    }

    private func archiveDetail(_ record: CHCArchiveRecord) -> String {
        var parts: [String] = []
        if let source = record.source, !source.isEmpty { parts.append(source) }
        if let season = record.season, !season.isEmpty, record.week?.contains(season) != true {
            parts.append(season)
        }
        if let week = record.week, !week.isEmpty { parts.append(week) }
        if let format = record.format, !format.isEmpty { parts.append(format) }
        if let abv = record.abv, !abv.isEmpty { parts.append(abv) }
        if let rating = record.rating, !rating.isEmpty { parts.append(rating) }
        return parts.joined(separator: " · ")
    }

    private func formatScale(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }
}
