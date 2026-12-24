import SwiftUI
import UniformTypeIdentifiers

struct CHCDataScreen: View {
    @ObservedObject var store: CHCNotebookStore
    var onOpenTool: (CHCCollectionTool) -> Void
    var onToast: (String) -> Void

    @State private var importing = false
    @State private var exportURL: URL?
    @State private var pendingImport: Data?
    @State private var confirmImport = false

    private var english: Bool { store.isEnglish }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CHCPageHead(
                title: CHCCopy.t("Datos y respaldo", "Data & backup", english: english),
                detail: CHCCopy.t("Control de tus inventarios y experiencias.", "Manage your inventories and tastings.", english: english)
            )
            CHCPanel {
                VStack(alignment: .leading, spacing: 12) {
                    Text(CHCCopy.t("Guardar y trasladar", "Save and transfer", english: english))
                        .font(HumidorFont.display(23, weight: .regular))
                        .foregroundStyle(CHCTheme.text)
                    Text(CHCCopy.t(
                        "Los cambios se guardan de forma permanente en el almacenamiento de este navegador mientras no se borre. No se sincronizan automáticamente entre iPhone y MacBook. Usa un archivo JSON para moverlos y conservar una copia.",
                        "Changes persist in this browser’s storage until cleared. They do not automatically sync between iPhone and MacBook. Use a JSON file to transfer and back up your data.",
                        english: english
                    ))
                    .font(HumidorFont.body(15))
                    .foregroundStyle(CHCTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    Text(CHCCopy.t(
                        "Los cambios se guardan en este iPhone. Usa un archivo JSON para moverlos y conservar una copia. El maridaje todavía vive en la app; el traslado a una base de datos queda para más adelante.",
                        "Changes stay on this iPhone. Use a JSON file to move them and keep a copy. Pairing data still lives in the app; a database move comes later.",
                        english: english
                    ))
                    .font(HumidorFont.body(15))
                    .foregroundStyle(CHCTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    if store.saveFailed {
                        CHCNotice(text: CHCCopy.t("No se pudo guardar. Exporta un respaldo.", "Unable to save. Export a backup.", english: english))
                    }
                    HStack(spacing: 8) {
                        CHCButton(title: CHCCopy.t("Exportar respaldo", "Export backup", english: english), kind: .primary, action: exportBackup)
                        CHCButton(title: CHCCopy.t("Importar respaldo", "Import backup", english: english)) {
                            importing = true
                        }
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Text(CHCCopy.t("Compartir respaldo", "Share backup", english: english))
                                .font(HumidorFont.body(15, weight: .semibold))
                                .foregroundStyle(CHCTheme.gold)
                        }
                    }
                }
            }
            CHCPanel {
                VStack(alignment: .leading, spacing: 12) {
                    Text(CHCCopy.t("Fuentes y alcance", "Sources and scope", english: english))
                        .font(HumidorFont.display(23, weight: .regular))
                        .foregroundStyle(CHCTheme.text)
                    Text(CHCCopy.t(
                        "189 fichas originales: 160 del calendario anual, 17 del libro maestro y 12 de fichas adicionales. Las referencias personales provienen de la colección recordada; disponibilidad y existencias pueden haber cambiado. Las notas e intensidades numéricas iniciales son estimaciones nuevas, editables.",
                        "189 original records: 160 from the annual calendar, 17 from the master book and 12 additional records. Personal references come from the recalled collection; availability and quantities may have changed. Initial flavor notes and numeric intensities are new, editable estimates.",
                        english: english
                    ))
                    .font(HumidorFont.body(15))
                    .foregroundStyle(CHCTheme.muted)
                    Text(CHCCopy.t(
                        "La fórmula CHC es una ponderación sensorial, no una medición científica. El motor recomienda; solamente el usuario confirma.",
                        "The CHC formula is a sensory weighting, not a scientific measurement. The engine recommends; only the user confirms.",
                        english: english
                    ))
                    .font(HumidorFont.body(15))
                    .foregroundStyle(CHCTheme.muted)
                }
            }
            CHCPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Text(CHCCopy.t("Humidor del teléfono", "Phone humidor", english: english))
                        .font(HumidorFont.display(23, weight: .regular))
                        .foregroundStyle(CHCTheme.text)
                    Text(CHCCopy.t(
                        "El gabinete, el sensor Govee, el valor, los rangos y la cuenta siguen disponibles aquí.",
                        "The cabinet, Govee sensor, worth, ranks, and account stay available here.",
                        english: english
                    ))
                    .font(HumidorFont.body(15))
                    .foregroundStyle(CHCTheme.muted)
                    toolButton(CHCCopy.t("Gabinete y clima", "Cabinet and climate", english: english), .cabinet)
                    toolButton(CHCCopy.t("Añadir un cigarro", "Add a cigar", english: english), .add)
                    toolButton(CHCCopy.t("Valor de la colección", "Collection worth", english: english), .worth)
                    toolButton(CHCCopy.t("Rangos", "Ranks", english: english), .ranks)
                    toolButton(CHCCopy.t("Cuenta", "Account", english: english), .account)
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                pendingImport = try? Data(contentsOf: url)
                if pendingImport == nil {
                    onToast(CHCCopy.t("Archivo de respaldo inválido", "Invalid backup file", english: english))
                } else {
                    confirmImport = true
                }
            case .failure:
                onToast(CHCCopy.t("Archivo de respaldo inválido", "Invalid backup file", english: english))
            }
        }
        .alert(
            CHCCopy.t("Importar reemplazará los datos actuales del navegador. ¿Continuar?", "Import replaces current browser data. Continue?", english: english),
            isPresented: $confirmImport
        ) {
            Button(CHCCopy.t("Importar", "Import", english: english)) {
                guard let pendingImport else { return }
                do {
                    try store.importData(pendingImport)
                    onToast(CHCCopy.t("Respaldo importado", "Backup imported", english: english))
                } catch {
                    onToast(CHCCopy.t("Archivo de respaldo inválido", "Invalid backup file", english: english))
                }
                self.pendingImport = nil
            }
            Button(CHCCopy.t("Cancelar", "Cancel", english: english), role: .cancel) {
                pendingImport = nil
            }
        }
    }

    private func toolButton(_ title: String, _ tool: CHCCollectionTool) -> some View {
        CHCButton(title: title) { onOpenTool(tool) }
    }

    private func exportBackup() {
        do {
            let data = try store.exportData()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("CHC-backup-\(CHCCopy.today()).json")
            try data.write(to: url, options: .atomic)
            exportURL = url
            onToast(CHCCopy.t("Respaldo exportado", "Backup exported", english: english))
        } catch {
            onToast(CHCCopy.t("No se pudo guardar. Exporta un respaldo.", "Unable to save. Export a backup.", english: english))
        }
    }
}
