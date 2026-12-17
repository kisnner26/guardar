import Foundation

let archivo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: archivo) }
let r = Registro(link: "https://example.org/1", titulo: "Canción", autor: "Ana",
                 fuente: "reddit", fecha: Date(), cantidad: 1, esVideo: true)
try JSONEncoder().encode([r]).write(to: archivo)
let h = Historial(archivo: archivo)
precondition(h.items.count == 1)
precondition(r.coincide("ana cancion REDDIT", soloFavoritos: false))
precondition(!r.coincide("otro", soloFavoritos: false))
precondition(!r.coincide("", soloFavoritos: true))
h.alternarFavorito(r)
h.agregar(r)
let copia = Historial(archivo: archivo)
precondition(copia.items.count == 1 && copia.items[0].coincide("example", soloFavoritos: true))
copia.alternarFavorito(r)
precondition(copia.items[0].favorito == false)
print("historial ok")
h.editar(r, nota: "  guitarra ", coleccion: " música ")
h.agregar(r)
let editado = Historial(archivo: archivo).items[0]
precondition(editado.coincide("musica guitarra", soloFavoritos: true))
h.borrar(editado)
h.restaurar(editado)
h.restaurar(editado)
precondition(h.items == [editado])
var fotos = r
fotos.id = UUID()
fotos.link = "https://example.org/2"
fotos.fecha = Date(timeIntervalSince1970: 0)
fotos.esVideo = false
fotos.cantidad = 7
let todos = [editado, fotos]
precondition(FiltroHistorial(tipo: .carruseles).aplicar(todos) == [fotos])
precondition(FiltroHistorial(tipo: .fotos).aplicar(todos).isEmpty)
precondition(FiltroHistorial(orden: .cantidad).aplicar(todos).first == fotos)
precondition(FiltroHistorial(dias: 7).aplicar(todos) == [editado])
precondition(FiltroHistorial(coleccion: "música").aplicar(todos) == [editado])
var cola = Cola()
let urls = todos.compactMap { URL(string: $0.link) }
cola.agregar(urls + urls)
precondition(cola.enlaces == urls)
cola.excluir([editado])
precondition(cola.enlaces == [urls[1]])
print("colecciones, filtros y cola ok")
