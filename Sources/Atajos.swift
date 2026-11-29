import AppIntents

/// accion para la app Atajos y Siri: "Guardar video" recibe un link y lo manda a fotos
struct GuardarVideoIntent: AppIntent {
    static var title: LocalizedStringResource = "Guardar video"
    static var description = IntentDescription("Descarga el video de un link y lo guarda en Fotos.")

    @Parameter(title: "Link", description: "Link de tiktok, instagram, x, reddit u otro")
    var link: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let url = Downloader.extractLink(link) else { throw GuardarError.badLink }
        let clip = try await Downloader.fetch(url)
        let n = try await Downloader.save(clip)
        await MainActor.run {
            Historial.shared.agregar(Registro(link: url.absoluteString, titulo: clip.title, autor: clip.author,
                                              fuente: Downloader.fuente(url),
                                              portada: (clip.cover ?? clip.images.first)?.absoluteString,
                                              fecha: Date(), cantidad: n, esVideo: clip.video != nil))
        }
        return .result(dialog: n == 1 ? "guardado en fotos" : "\(n) fotos guardadas")
    }
}

struct GuardarAtajos: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: GuardarVideoIntent(), phrases: ["Guardar video con \(.applicationName)"],
                    shortTitle: "Guardar video", systemImageName: "arrow.down.circle")
    }
}
