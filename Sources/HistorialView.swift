import SwiftUI

struct HistorialView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var historial = Historial.shared
    var repetir: (String) -> Void

    private let ink = Color(red: 0.96, green: 0.94, blue: 0.89)
    private let accent = Color(red: 1.0, green: 0.36, blue: 0.2)

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.05).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("HISTORIAL").font(.system(size: 12, weight: .medium, design: .monospaced))
                        .tracking(3).foregroundStyle(accent)
                    Spacer()
                    Button("CERRAR") { dismiss() }
                        .font(.system(size: 12, weight: .medium, design: .monospaced)).tracking(2)
                        .foregroundStyle(ink.opacity(0.6))
                }.padding(.top, 28).padding(.horizontal, 24)

                if historial.items.isEmpty {
                    Text("todavia no hay descargas.\nlo que guardes aparece aqui.")
                        .font(.system(size: 14, design: .monospaced)).foregroundStyle(ink.opacity(0.45))
                        .lineSpacing(4).padding(24).padding(.top, 20)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(historial.items) { r in fila(r) }
                        }.padding(.horizontal, 24).padding(.top, 14)
                    }
                    Button("BORRAR TODO") { historial.borrarTodo() }
                        .font(.system(size: 12, weight: .bold, design: .monospaced)).tracking(2)
                        .foregroundStyle(ink.opacity(0.5)).frame(maxWidth: .infinity).padding(.vertical, 18)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func fila(_ r: Registro) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(ink.opacity(0.12)).frame(height: 1)
            HStack(alignment: .top, spacing: 14) {
                portada(r).frame(width: 64, height: 64).clipped()
                VStack(alignment: .leading, spacing: 5) {
                    Text(r.titulo.isEmpty ? (URL(string: r.link)?.host ?? r.link) : r.titulo)
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(ink).lineLimit(2)
                    Text("\(r.fuente.uppercased())  /  \(r.fecha.formatted(date: .abbreviated, time: .shortened))\(r.cantidad > 1 ? "  /  \(r.cantidad) fotos" : "")")
                        .font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(1)
                        .foregroundStyle(ink.opacity(0.45))
                    HStack(spacing: 18) {
                        Button("REPETIR") { repetir(r.link); dismiss() }.foregroundStyle(accent)
                        Button("COPIAR") { UIPasteboard.general.string = r.link }.foregroundStyle(ink.opacity(0.6))
                        Button("QUITAR") { historial.borrar(r) }.foregroundStyle(ink.opacity(0.4))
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
                .font(.system(size: 22, weight: .black)).foregroundStyle(ink.opacity(0.4)) }
        }
    }
}
