import SwiftUI

struct CHCShellView: View {
    @ObservedObject var store: CHCNotebookStore
    @State private var page: CHCPage = .home
    @State private var pairDirection: CHCInventoryKind = .cigars
    @State private var pairChosen = ""
    @State private var journalDraft: CHCJournalDraft?
    @State private var collectionTool: CHCCollectionTool?
    @State private var toast: String?

    private var english: Bool { store.isEnglish }

    var body: some View {
        VStack(spacing: 0) {
            navBar
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    pageContent
                    Text("\(CHCCopy.t("Mi colección personal", "My personal collection", english: english)) / \(page.label(english: english))")
                        .font(HumidorFont.body(12))
                        .foregroundStyle(CHCTheme.muted)
                        .frame(maxWidth: .infinity)
                    Text(CHCCopy.t("Cuaderno personal privado", "Private personal notebook", english: english))
                        .font(HumidorFont.body(12))
                        .foregroundStyle(CHCTheme.muted)
                        .frame(maxWidth: .infinity)
                    Text("© CHC Cigarros Humos & Cenizas · Since 1991 · All rights reserved. \(CHCCopy.t("Solo adultos.", "Adults only.", english: english))")
                        .font(HumidorFont.body(12))
                        .foregroundStyle(CHCTheme.muted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)
                }
                .padding(.horizontal, 14)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
        }
        .background(CHCTheme.bg.ignoresSafeArea())
        .environmentObject(store)
        .sheet(item: $journalDraft) { draft in
            CHCJournalEditor(store: store, draft: draft) {
                journalDraft = nil
                page = .journal
                showToast(CHCCopy.t("Evaluación guardada", "Evaluation saved", english: english))
            } onCancel: {
                journalDraft = nil
            }
        }
        .fullScreenCover(item: $collectionTool) { tool in
            CHCCollectionToolHost(tool: tool) {
                collectionTool = nil
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(HumidorFont.body(14, weight: .medium))
                    .foregroundStyle(CHCTheme.text)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(CHCTheme.navActive)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(CHCTheme.gold, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.bottom, 18)
            }
        }
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .home:
            CHCHomeScreen(
                store: store,
                onFindPairing: { go(.pair) },
                onBrowseArchive: { go(.archive) },
                onNewEvaluation: { journalDraft = CHCJournalDraft() }
            )
        case .pair:
            CHCPairScreen(
                store: store,
                direction: $pairDirection,
                chosen: $pairChosen,
                onEvaluate: { cigar, drink in
                    journalDraft = CHCJournalDraft(cigar: cigar, drink: drink)
                }
            )
        case .cigars:
            CHCInventoryScreen(store: store, kind: .cigars, onPair: startPair)
        case .drinks:
            CHCInventoryScreen(store: store, kind: .drinks, onPair: startPair)
        case .journal:
            CHCJournalScreen(store: store) { draft in
                journalDraft = draft
            }
        case .archive:
            CHCArchiveScreen(store: store) { record in
                journalDraft = CHCJournalDraft(
                    cigar: record.cigar,
                    drink: record.drink,
                    format: record.format ?? ""
                )
            }
        case .settings:
            CHCDataScreen(store: store, onOpenTool: { collectionTool = $0 }, onToast: showToast)
        }
    }

    private var navBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(CHCPage.allCases) { item in
                    Button {
                        go(item)
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: item.icon)
                                .font(.system(size: 16, weight: .regular))
                            Text(item.label(english: english))
                                .font(HumidorFont.body(11, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(page == item ? CHCTheme.gold : CHCTheme.muted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .overlay(alignment: .bottom) {
                            if page == item {
                                Rectangle()
                                    .fill(CHCTheme.gold)
                                    .frame(height: 2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.label(english: english))
                    .accessibilityAddTraits(page == item ? .isSelected : [])
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .background(CHCTheme.sidebar.opacity(0.96))
        .overlay(alignment: .bottom) {
            Rectangle().fill(CHCTheme.line).frame(height: 1)
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Image("CHCLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 42, height: 42)
                .accessibilityLabel("CHC")
            Text("The Art of Pairing")
                .font(HumidorFont.body(14))
                .foregroundStyle(CHCTheme.text)
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                langButton("ES", on: !english) { store.setLanguage("es") }
                langButton("EN", on: english) { store.setLanguage("en") }
            }
            .padding(3)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(CHCTheme.line, lineWidth: 1)
            )
        }
        .padding(.horizontal, 14)
        .frame(height: 62)
        .overlay(alignment: .bottom) {
            Rectangle().fill(CHCTheme.line).frame(height: 1)
        }
    }

    private func langButton(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(HumidorFont.body(13, weight: .semibold))
                .foregroundStyle(on ? CHCTheme.goldInk : CHCTheme.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(on ? CHCTheme.gold : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title == "ES" ? "Spanish" : "English")
    }

    private func go(_ next: CHCPage) {
        page = next
    }

    private func startPair(_ kind: CHCInventoryKind, _ id: String) {
        pairDirection = kind
        pairChosen = id
        page = .pair
    }

    private func showToast(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toast == message { toast = nil }
        }
    }
}

struct CHCJournalDraft: Identifiable {
    var id = UUID()
    var entryID: String?
    var cigar = ""
    var drink = ""
    var format = ""
}

enum CHCCollectionTool: String, Identifiable {
    case cabinet, worth, ranks, account, add
    var id: String { rawValue }
}

private struct CHCCollectionToolHost: View {
    let tool: CHCCollectionTool
    var onClose: () -> Void
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var auth: AuthService

    var body: some View {
        NavigationStack {
            Group {
                switch tool {
                case .cabinet: CabinetView()
                case .worth: WorthView()
                case .ranks: RanksView()
                case .account: ProfileView()
                case .add: AddCigarFlowView(presentedAsSheet: true)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onClose)
                }
            }
        }
        .environmentObject(appState)
        .environmentObject(auth)
    }
}
