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
