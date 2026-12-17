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
    var nota: String?
    var coleccion: String?

    func coincide(_ consulta: String, soloFavoritos: Bool) -> Bool {
        guard !soloFavoritos || favorito == true else { return false }
        let campos = [titulo, autor, fuente, link, nota ?? "", coleccion ?? ""].joined(separator: " ")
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
            r.nota = anterior.nota
            r.coleccion = anterior.coleccion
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

    func editar(_ r: Registro, nota: String, coleccion: String) {
        guard let i = items.firstIndex(where: { $0.id == r.id }) else { return }
        items[i].nota = nota.trimmingCharacters(in: .whitespacesAndNewlines)
        items[i].coleccion = coleccion.trimmingCharacters(in: .whitespacesAndNewlines)
        guardar()
    }

    func restaurar(_ r: Registro) {
        guard !items.contains(where: { $0.link == r.link }), items.count < 300 else { return }
        items.append(r)
        items.sort { $0.fecha > $1.fecha }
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

struct FiltroHistorial: Equatable {
    enum Tipo: String, CaseIterable { case todos, videos, fotos, carruseles }
    enum Orden: String, CaseIterable { case recientes, antiguos, autor, cantidad }
    var tipo = Tipo.todos
    var orden = Orden.recientes
    var dias = 0
    var coleccion = ""

    func aplicar(_ registros: [Registro], ahora: Date = Date()) -> [Registro] {
        let inicio = Calendar.current.date(byAdding: .day, value: 1 - dias,
                                           to: Calendar.current.startOfDay(for: ahora)) ?? ahora
        let seleccion = registros.filter { r in
            guard dias == 0 || r.fecha >= inicio,
                  coleccion.isEmpty || r.coleccion == coleccion else { return false }
            switch tipo {
            case .todos: return true
            case .videos: return r.esVideo
            case .fotos: return !r.esVideo && r.cantidad == 1
            case .carruseles: return !r.esVideo && r.cantidad > 1
            }
        }
        switch orden {
        case .recientes: return seleccion
        case .antiguos: return Array(seleccion.reversed())
        case .autor: return seleccion.sorted { $0.autor.localizedStandardCompare($1.autor) == .orderedAscending }
        case .cantidad: return seleccion.sorted { $0.cantidad > $1.cantidad }
        }
    }
}

struct Cola {
    var enlaces: [URL] = []

    mutating func agregar(_ nuevos: [URL]) {
        var vistos = Set(enlaces)
        enlaces += nuevos.filter { vistos.insert($0).inserted }
    }

    mutating func excluir(_ historial: [Registro]) {
        let previos = Set(historial.map(\.link))
        enlaces.removeAll { previos.contains($0.absoluteString) }
    }
}
