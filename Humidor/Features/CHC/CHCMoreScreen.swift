import SwiftUI

struct CHCMoreScreen: View {
    @ObservedObject var store: CHCNotebookStore
    var onToast: (String) -> Void

    var onLogArchive: (CHCArchiveRecord) -> Void = { _ in }
    var onPair: (CHCInventoryKind, String) -> Void = { _, _ in }

    @State private var tool: CHCCollectionTool?

    private var english: Bool { store.isEnglish }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    barScreen
                } label: {
                    moreRow(
                        title: CHCCopy.t("Mi bar", "My bar", english: english),
                        subtitle: CHCCopy.t("Bebidas de la colección", "Drinks in your collection", english: english),
                        icon: "wineglass"
                    )
                }
                NavigationLink {
                    archiveScreen
                } label: {
                    moreRow(
                        title: CHCCopy.t("Archivo CHC", "CHC archive", english: english),
                        subtitle: CHCCopy.t("Libro, calendario y fichas", "Book, calendar, and records", english: english),
                        icon: "tray.full"
                    )
                }
            }

            Section(CHCCopy.t("Colección del teléfono", "Phone collection", english: english)) {
                toolRow(
                    title: CHCCopy.t("Gabinete y clima", "Cabinet and climate", english: english),
                    subtitle: CHCCopy.t("Humidores y sensor Govee", "Humidors and Govee sensor", english: english),
                    icon: "humidity",
                    tool: .cabinet
                )
                toolRow(
                    title: CHCCopy.t("Valor de la colección", "Collection worth", english: english),
                    subtitle: CHCCopy.t("Estimaciones de mercado", "Market estimates", english: english),
                    icon: "chart.line.uptrend.xyaxis",
                    tool: .worth
                )
                toolRow(
                    title: CHCCopy.t("Rangos", "Ranks", english: english),
                    subtitle: CHCCopy.t("Tabla de coleccionistas", "Collector leaderboard", english: english),
                    icon: "trophy",
                    tool: .ranks
                )
            }

            Section {
                NavigationLink {
                    ScrollView {
                        CHCDataScreen(store: store, onToast: onToast)
                            .padding(16)
                    }
                    .background(CHCTheme.bg.ignoresSafeArea())
                    .navigationTitle(CHCCopy.t("Datos", "Data", english: english))
                    .navigationBarTitleDisplayMode(.inline)
                    .chcNavigationChrome()
                } label: {
                    moreRow(
                        title: CHCCopy.t("Datos y respaldo", "Data and backup", english: english),
                        subtitle: CHCCopy.t("Exportar o importar el cuaderno", "Export or import the notebook", english: english),
                        icon: "externaldrive"
                    )
                }
                toolRow(
                    title: CHCCopy.t("Cuenta", "Account", english: english),
                    subtitle: CHCCopy.t("Perfil, privacidad y sesión", "Profile, privacy, and sign-in", english: english),
                    icon: "person.crop.circle",
                    tool: .account
                )
            }

            Section {
                Text(CHCCopy.t("Cuaderno personal privado", "Private personal notebook", english: english))
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(CHCTheme.muted)
                    .listRowBackground(Color.clear)
                Text("© CHC Cigarros Humos & Cenizas · Since 1991 · \(CHCCopy.t("Solo adultos.", "Adults only.", english: english))")
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(CHCTheme.muted)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(CHCTheme.bg.ignoresSafeArea())
        .sheet(item: $tool) { item in
            CHCCollectionToolHost(tool: item) {
                tool = nil
            }
            .presentationDragIndicator(.visible)
        }
    }

    private var barScreen: some View {
        ScrollView {
            CHCInventoryScreen(store: store, kind: .drinks, onPair: onPair)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(CHCTheme.bg.ignoresSafeArea())
        .navigationTitle(CHCCopy.t("Mi bar", "My bar", english: english))
        .navigationBarTitleDisplayMode(.large)
        .chcNavigationChrome()
    }

    private var archiveScreen: some View {
        ScrollView {
            CHCArchiveScreen(store: store, onLog: onLogArchive)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .background(CHCTheme.bg.ignoresSafeArea())
        .navigationTitle(CHCCopy.t("Archivo CHC", "CHC archive", english: english))
        .navigationBarTitleDisplayMode(.large)
        .chcNavigationChrome()
    }

    private func toolRow(title: String, subtitle: String, icon: String, tool: CHCCollectionTool) -> some View {
        Button {
            self.tool = tool
        } label: {
            moreRow(title: title, subtitle: subtitle, icon: icon)
        }
    }

    private func moreRow(title: String, subtitle: String, icon: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(CHCTheme.text)
                Text(subtitle)
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(CHCTheme.muted)
            }
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(CHCTheme.gold)
        }
        .padding(.vertical, 4)
    }
}

enum CHCCollectionTool: String, Identifiable {
    case cabinet, worth, ranks, account
    var id: String { rawValue }
}

private struct CHCCollectionToolHost: View {
    let tool: CHCCollectionTool
    var onClose: () -> Void
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var auth: AuthService

    var body: some View {
        Group {
            switch tool {
            case .cabinet: CabinetView()
            case .worth: WorthView()
            case .ranks: RanksView()
            case .account: ProfileView()
            }
        }
        .safeAreaInset(edge: .top) {
            HStack {
                Button("Close", action: onClose)
                    .font(HumidorFont.body(.body, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
        }
        .environmentObject(appState)
        .environmentObject(auth)
    }
}
