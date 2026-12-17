import SwiftUI
import UniformTypeIdentifiers

struct ColaView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("listas_guardadas") private var datos = Data()
    @State private var cola: Cola
    @State private var importar = false
    @State private var nombrar = false
    @State private var nombre = ""
    @State private var aviso = ""
    @State private var borrar = ""
    private let aplicar: (String) -> Void
    private let accent = Color.hielo

    init(texto: String, aplicar: @escaping (String) -> Void) {
        _cola = State(initialValue: Cola(enlaces: Downloader.extractLinks(texto)))
        self.aplicar = aplicar
    }

    private var listas: [String: [URL]] {
        (try? JSONDecoder().decode([String: [URL]].self, from: datos)) ?? [:]
    }

    private var texto: String { cola.enlaces.map(\.absoluteString).joined(separator: "\n") }

    var body: some View {
        NavigationStack {
            VStack(spacing: 6) {
                HStack {
                    Menu("añadir", systemImage: "plus") {
                        Button("desde portapapeles") { incluir(UIPasteboard.general.string ?? "") }
                        Button("importar .txt") { importar = true }
                    }
                    Spacer()
                    biblioteca
                    Spacer()
                    Menu("editar", systemImage: "slider.horizontal.3") {
                        Button("omitir ya descargados") {
                            let antes = cola.enlaces.count
                            cola.excluir(Historial.shared.items)
                            aviso = "\(antes - cola.enlaces.count) enlaces omitidos según el historial"
                        }
                        Button("agrupar por plataforma") {
                            cola.enlaces.sort { Downloader.fuente($0) < Downloader.fuente($1) }
                        }
                        Button("invertir orden") { cola.enlaces.reverse() }
                        ShareLink(item: texto) { Label("compartir cola", systemImage: "square.and.arrow.up") }
                        Button("vaciar cola", role: .destructive) { cola.enlaces = [] }
                    }.disabled(cola.enlaces.isEmpty)
                }
                .font(.subheadline.bold()).padding(.horizontal, 16).padding(.vertical, 14).cristal().padding(.horizontal, 12)
                if !aviso.isEmpty { Text(aviso).font(.caption).foregroundStyle(.secondary) }
                if cola.enlaces.isEmpty {
                    ContentUnavailableView("cola vacía", systemImage: "text.badge.plus",
                        description: Text("añade enlaces o abre una lista guardada"))
                } else {
                    List {
                        ForEach(cola.enlaces, id: \.self) { url in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(Downloader.fuente(url).uppercased()).font(.caption.monospaced().bold()).foregroundStyle(accent)
                                Text(url.absoluteString).font(.footnote).lineLimit(2).truncationMode(.middle)
                            }.padding(12).frame(maxWidth: .infinity, alignment: .leading).cristal(20)
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                        }
                        .onDelete { cola.enlaces.remove(atOffsets: $0) }
                        .onMove { cola.enlaces.move(fromOffsets: $0, toOffset: $1) }
                    }.listStyle(.plain).scrollContentBackground(.hidden).environment(\.editMode, .constant(.active))
                }
                Button {
                    aplicar(texto)
                    dismiss()
                } label: {
                    Text("aplicar cola (\(cola.enlaces.count))").bold().frame(maxWidth: .infinity).padding(8)
                }.buttonStyle(.plain).foregroundStyle(.white).padding(8).cristal(28, activo: true).padding()
            }
            .background { Paisaje() }
            .navigationTitle("lote").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancelar") { dismiss() } }
            }
            .fileImporter(isPresented: $importar, allowedContentTypes: [.plainText]) { resultado in
                do {
                    let url = try resultado.get()
                    let acceso = url.startAccessingSecurityScopedResource()
                    defer { if acceso { url.stopAccessingSecurityScopedResource() } }
                    let archivo = try FileHandle(forReadingFrom: url)
                    defer { try? archivo.close() }
                    let contenido = try archivo.read(upToCount: 256001) ?? Data()
                    guard contenido.count <= 256000, let s = String(data: contenido, encoding: .utf8) else {
                        aviso = "usa un txt utf-8 de hasta 256 kb"
                        return
                    }
                    incluir(s)
                } catch { aviso = error.localizedDescription }
            }
            .alert("nueva lista local", isPresented: $nombrar) {
                TextField("nombre único", text: $nombre)
                Button("guardar") {
                    let clave = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !clave.isEmpty, listas[clave] == nil else {
                        aviso = "elige un nombre nuevo para la lista"
                        return
                    }
                    actualizar(clave, enlaces: cola.enlaces)
                }
                Button("cancelar", role: .cancel) {}
            }
            .confirmationDialog("¿eliminar la lista?", isPresented: Binding(
                get: { !borrar.isEmpty }, set: { if !$0 { borrar = "" } }
            ), titleVisibility: .visible, presenting: borrar) { clave in
                Button("eliminar \(clave)", role: .destructive) { actualizar(clave, enlaces: nil) }
            }
        }.tint(accent).preferredColorScheme(.dark)
    }

    private var biblioteca: some View {
        Menu("listas", systemImage: "bookmark") {
            Button("guardar como lista") {
                nombre = ""
                nombrar = true
            }.disabled(cola.enlaces.isEmpty)
            let guardadas = listas
            ForEach(guardadas.keys.sorted(), id: \.self) { clave in
                Menu(clave) {
                    Button("añadir a la cola") { cola.agregar(guardadas[clave] ?? []) }
                    Button("eliminar lista", role: .destructive) { borrar = clave }
                }
            }
        }
    }

    private func actualizar(_ clave: String, enlaces: [URL]?) {
        var nuevas = listas
        nuevas[clave] = enlaces
        do {
            datos = try JSONEncoder().encode(nuevas)
            aviso = enlaces == nil ? "lista eliminada" : "lista guardada en este dispositivo"
        } catch { aviso = error.localizedDescription }
    }

    private func incluir(_ texto: String) {
        let antes = cola.enlaces.count
        cola.agregar(Downloader.extractLinks(texto))
        aviso = "\(cola.enlaces.count - antes) enlaces nuevos"
    }
}
