import Foundation
import Combine

struct Registro: Codable, Identifiable, Equatable {
    var id = UUID()
    var link: String
    var titulo: String
    var autor: String
    var fuente: String
    var portada: String?
    var fecha: Date
    var cantidad: Int
    var esVideo: Bool
    var favorito: Bool?

    func coincide(_ consulta: String, soloFavoritos: Bool) -> Bool {
        guard !soloFavoritos || favorito == true else { return false }
        let campos = [titulo, autor, fuente, link].joined(separator: " ")
        return consulta.split(whereSeparator: { $0.isWhitespace }).allSatisfy {
            campos.localizedStandardContains(String($0))
        }
    }
}

/// historial local de descargas: vive solo en el telefono, en un json dentro de la app
@MainActor
final class Historial: ObservableObject {
    static let shared = Historial()
    @Published private(set) var items: [Registro] = []

    private let archivo: URL

    init(archivo: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("historial.json")
    }()) {
        self.archivo = archivo
        if let d = try? Data(contentsOf: archivo),
           let r = try? JSONDecoder().decode([Registro].self, from: d) { items = r }
    }

    func agregar(_ r: Registro) {
        var r = r
        if let anterior = items.first(where: { $0.link == r.link }) {
            r.favorito = anterior.favorito
        }
        items.removeAll { $0.link == r.link }
        items.insert(r, at: 0)
        if items.count > 300, let i = items.lastIndex(where: { $0.favorito != true }) {
            items.remove(at: i)
        }
        guardar()
    }

    func alternarFavorito(_ r: Registro) {
        guard let i = items.firstIndex(where: { $0.id == r.id }) else { return }
        items[i].favorito = items[i].favorito != true
        guardar()
    }

    func borrar(_ r: Registro) { items.removeAll { $0.id == r.id }; guardar() }
    func borrarTodo() { items = []; guardar() }

    var porFuente: [(fuente: String, total: Int)] {
        Dictionary(grouping: items, by: \.fuente).map { ($0.key, $0.value.count) }.sorted { $0.total > $1.total }
    }

    private func guardar() {
        if let d = try? JSONEncoder().encode(items) { try? d.write(to: archivo, options: .atomic) }
    }
}
