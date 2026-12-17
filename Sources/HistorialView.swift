import SwiftUI

struct HistorialView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var historial = Historial.shared
    @State private var consulta = ""
    @State private var soloFavoritos = false
    @State private var confirmarBorrado = false
    @State private var actividad = false
    @State private var ficha: Registro?
    @State private var eliminado: Registro?
    @State private var filtro = FiltroHistorial()
    var repetir: (String) -> Void

    private let ink = Color.white
    private let accent = Color.hielo

    var body: some View {
        let visibles = filtro.aplicar(historial.items.filter { $0.coincide(consulta, soloFavoritos: soloFavoritos) })
        ZStack {
            Paisaje()
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("HISTORIAL").font(.system(size: 12, weight: .medium, design: .monospaced))
                        .tracking(3).foregroundStyle(accent)
                    Spacer()
                    Button("actividad", systemImage: "chart.bar.fill") { actividad = true }
                        .labelStyle(.iconOnly).foregroundStyle(accent).frame(width: 44, height: 44)
                        .disabled(visibles.isEmpty)
                    Button("al azar", systemImage: "shuffle") { ficha = visibles.randomElement() }
                        .labelStyle(.iconOnly).foregroundStyle(accent).frame(width: 44, height: 44)
                        .disabled(visibles.isEmpty)
                    Button("cerrar", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly).frame(width: 44, height: 44)
                        .font(.system(size: 12, weight: .medium, design: .monospaced)).tracking(2)
                        .foregroundStyle(ink.opacity(0.6))
                }.padding(.horizontal, 16).padding(.vertical, 5).cristal(27).padding(.horizontal, 16).padding(.top, 18)

                if historial.items.isEmpty {
                    Text("todavia no hay descargas.\nlo que guardes aparece aqui.")
                        .font(.system(size: 14, design: .monospaced)).foregroundStyle(ink.opacity(0.78))
                        .lineSpacing(4).padding(24).padding(.top, 20)
                    if eliminado != nil { deshacer }
                    Spacer()
                } else {
                    HStack {
                        Image(systemName: "magnifyingglass").accessibilityHidden(true)
                        TextField("título, autor, plataforma o link", text: $consulta)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        if !consulta.isEmpty {
                            Button("limpiar búsqueda", systemImage: "xmark.circle.fill") { consulta = "" }
                                .labelStyle(.iconOnly)
                        }
                    }
                    .font(.subheadline).padding(12)
                    .cristal(24)
                    .padding(.horizontal, 20).padding(.top, 18)
                    HStack {
                        Toggle("favoritos", systemImage: soloFavoritos ? "star.fill" : "star", isOn: $soloFavoritos)
                            .toggleStyle(.button)
                        filtros
                        Spacer()
                        Text("\(visibles.count) de \(historial.items.count)").monospacedDigit()
                        if !visibles.isEmpty {
                            ShareLink(item: visibles.map(\.link).joined(separator: "\n")) {
                                Label("compartir enlaces visibles", systemImage: "square.and.arrow.up")
                                    .labelStyle(.iconOnly).frame(width: 44, height: 44)
                            }
                        }
                    }
                    .font(.footnote.bold()).tint(accent).padding(.horizontal, 12).cristal(24).padding(.horizontal, 20).padding(.top, 8)
                    ScrollView {
                        if visibles.isEmpty {
                            ContentUnavailableView("sin resultados", systemImage: "magnifyingglass",
                                description: Text("prueba otra búsqueda o cambia el filtro."))
                        }
                        LazyVStack(spacing: 12) {
                            ForEach(visibles) { r in fila(r).padding(.horizontal, 14).cristal() }
                        }.padding(.horizontal, 14).padding(.vertical, 14)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    if eliminado != nil { deshacer }
                    Button("BORRAR TODO") { confirmarBorrado = true }
                        .confirmationDialog("¿borrar todo el historial, incluidos los favoritos?", isPresented: $confirmarBorrado, titleVisibility: .visible) {
                            Button("borrar todo", role: .destructive) { eliminado = nil; historial.borrarTodo() }
                            Button("cancelar", role: .cancel) {}
                        } message: {
                            Text("los archivos se mantienen en fotos.")
                        }
                        .font(.system(size: 12, weight: .bold, design: .monospaced)).tracking(2)
                        .foregroundStyle(ink.opacity(0.85)).frame(maxWidth: .infinity).padding(.vertical, 14).cristal(24).padding(.horizontal, 20)
                }
            }
        }
        .sheet(isPresented: $actividad) {
            ActividadView(registros: visibles).tint(accent)
        }
        .sheet(item: $ficha) { r in
            FichaView(registro: r, historial: historial).tint(accent)
        }
        .preferredColorScheme(.dark)
    }

    private func fila(_ r: Registro) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 0) {
                    portada(r).frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 15))
                    let marcado = r.favorito == true
                    Button(marcado ? "quitar de favoritos" : "añadir a favoritos",
                           systemImage: marcado ? "star.fill" : "star") {
                        historial.alternarFavorito(r)
                    }
                    .labelStyle(.iconOnly).frame(width: 44, height: 44)
                    .foregroundStyle(marcado ? accent : ink.opacity(0.65))
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(r.titulo.isEmpty ? (URL(string: r.link)?.host ?? r.link) : r.titulo)
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(ink).lineLimit(2)
                    if !r.autor.isEmpty {
                        Text(r.autor).font(.caption).foregroundStyle(ink.opacity(0.7)).lineLimit(1)
                    }
                    Text("\(r.fuente.uppercased())  /  \(r.fecha.formatted(date: .abbreviated, time: .shortened))\(r.cantidad > 1 ? "  /  \(r.cantidad) fotos" : "")")
                        .font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(1)
                        .foregroundStyle(ink.opacity(0.78))
                    HStack(spacing: 14) {

                        Button("REPETIR") { repetir(r.link); dismiss() }.foregroundStyle(accent)
                        Button("COPIAR") { UIPasteboard.general.string = r.link }.foregroundStyle(ink.opacity(0.6))
                        Button("DETALLE") { ficha = r }.foregroundStyle(ink)
                    }
                    .font(.caption.monospaced().bold())
                    if let nota = r.nota, !nota.isEmpty {
                        Text(nota).font(.caption).lineLimit(2)
                    }
                    HStack {
                        Text(r.coleccion ?? "").foregroundStyle(accent).lineLimit(1)
                        Spacer()
                        Button("QUITAR") { eliminado = r; historial.borrar(r) }.foregroundStyle(ink.opacity(0.75))
                    }
                    .font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(1.2).padding(.top, 3)
                }
                Spacer(minLength: 0)
            }.padding(.vertical, 14)
        }
    }

    @ViewBuilder private func portada(_ r: Registro) -> some View {
        if let s = r.portada, let u = URL(string: s) {
            AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { ink.opacity(0.08) }
        } else {
            ZStack { ink.opacity(0.08); Text(r.fuente.prefix(1).uppercased())
                .font(.system(size: 22, weight: .black)).foregroundStyle(ink.opacity(0.75)) }
        }
    }

    private var deshacer: some View {
        Button("deshacer último borrado", systemImage: "arrow.uturn.backward") {
            if let eliminado { historial.restaurar(eliminado) }
            eliminado = nil
        }.foregroundStyle(accent).padding(.horizontal, 24)
    }

    private var filtros: some View {
        Menu {
            Picker("formato", selection: $filtro.tipo) {
                ForEach(FiltroHistorial.Tipo.allCases, id: \.self) { Text($0.rawValue) }
            }.pickerStyle(.menu)
            Picker("periodo", selection: $filtro.dias) {
                Text("siempre").tag(0)
                Text("hoy").tag(1)
                Text("últimos 7 días").tag(7)
                Text("últimos 30 días").tag(30)
            }.pickerStyle(.menu)
            Picker("colección", selection: $filtro.coleccion) {
                Text("todas").tag("")
                ForEach(Set(historial.items.compactMap(\.coleccion)).subtracting([""]).sorted(), id: \.self) {
                    Text($0)
                }
            }.pickerStyle(.menu)
            Picker("orden", selection: $filtro.orden) {
                ForEach(FiltroHistorial.Orden.allCases, id: \.self) { Text($0.rawValue) }
            }.pickerStyle(.menu)
            Button("restablecer") {
                filtro = FiltroHistorial()
                consulta = ""
                soloFavoritos = false
            }
        } label: {
            Label("filtros", systemImage: filtro == FiltroHistorial() ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                .labelStyle(.iconOnly).frame(width: 44, height: 44)
        }
    }
}
