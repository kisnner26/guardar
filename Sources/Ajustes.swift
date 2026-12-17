import SwiftUI

enum Ajuste {
    static let clipboard = "auto_clipboard"      // detectar link al abrir
    static let autoStart = "auto_start_paste"    // descargar al tocar pegar
    static let album = "guardar_en_album"        // album propio "Guardar"
    static let hd = "calidad_hd"                 // tiktok en hd
    static let haptics = "vibracion"
    static let autoOpen = "descargar_al_abrir"

    static func registrar() {
        UserDefaults.standard.register(defaults: [clipboard: true, autoStart: true, album: false, hd: true, haptics: true, autoOpen: false])
    }
    static func on(_ k: String) -> Bool { UserDefaults.standard.bool(forKey: k) }
}

struct AjustesView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Ajuste.clipboard) private var clipboard = true
    @AppStorage(Ajuste.autoStart) private var autoStart = true
    @AppStorage(Ajuste.album) private var album = false
    @AppStorage(Ajuste.hd) private var hd = true
    @AppStorage(Ajuste.haptics) private var haptics = true
    @AppStorage(Ajuste.autoOpen) private var autoOpen = false
    @State private var confirmarBorrado = false
    @ObservedObject private var historial = Historial.shared
    @State private var limpio = false
    @Binding var igLogged: Bool
    @Binding var redditLogged: Bool
    var openLogin: (Servicio) -> Void

    private let ink = Color(red: 0.96, green: 0.94, blue: 0.89)
    private let accent = Color(red: 1.0, green: 0.36, blue: 0.2)

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.05).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("AJUSTES").font(.system(size: 12, weight: .medium, design: .monospaced))
                            .tracking(3).foregroundStyle(accent)
                        Spacer()
                        Button("CERRAR") { dismiss() }
                            .font(.system(size: 12, weight: .medium, design: .monospaced)).tracking(2)
                            .foregroundStyle(ink.opacity(0.6))
                    }.padding(.top, 28)

                    section("descarga")
                    row("calidad hd en tiktok", "usa la version de mayor resolucion", $hd)
                    row("album \"Guardar\"", "ademas de la galeria, agrupa todo en un album propio", $album)

                    section("entrada")
                    row("detectar link al abrir", "si copiaste un link, aparece listo en la caja", $clipboard)
                    row("descargar al pegar", "el boton pegar tambien inicia la descarga", $autoStart)
                    row("descargar al abrir", "si hay un link copiado, se guarda solo al abrir la app", $autoOpen)

                    section("sensaciones")
                    row("vibracion", "respuesta al terminar o fallar", $haptics)

                    section("instagram")
                    Button(action: { igLogged ? disconnect(.instagram) : { dismiss(); openLogin(.instagram) }() }) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(igLogged ? "sesion conectada" : "sin sesion")
                                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                                Text(igLogged ? "toca para cerrar sesion y borrar las cookies" : "necesaria solo para reels que bloquean la descarga")
                                    .font(.system(size: 12)).foregroundStyle(ink.opacity(0.5)).multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Text((igLogged ? "salir" : "entrar").uppercased())
                                .font(.system(size: 12, weight: .bold, design: .monospaced)).tracking(1.5)
                                .foregroundStyle(accent)
                        }.padding(.vertical, 14)
                    }

                    section("reddit")
                    Button(action: { redditLogged ? disconnect(.reddit) : { dismiss(); openLogin(.reddit) }() }) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(redditLogged ? "sesion conectada" : "sin sesion")
                                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                                Text(redditLogged ? "toca para cerrar sesion y borrar las cookies" : "reddit bloquea consultas anonimas: entra para bajar videos")
                                    .font(.system(size: 12)).foregroundStyle(ink.opacity(0.5)).multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Text((redditLogged ? "salir" : "entrar").uppercased())
                                .font(.system(size: 12, weight: .bold, design: .monospaced)).tracking(1.5)
                                .foregroundStyle(accent)
                        }.padding(.vertical, 14)
                    }

                    section("datos")
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(historial.items.count) descargas guardadas en el historial")
                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                        Text(historial.porFuente.isEmpty ? "aun no hay estadisticas"
                             : historial.porFuente.map { "\($0.fuente) \($0.total)" }.joined(separator: "   "))
                            .font(.system(size: 12, design: .monospaced)).foregroundStyle(ink.opacity(0.5))
                    }.padding(.vertical, 14)
                    HStack(spacing: 10) {
                        Button { confirmarBorrado = true } label: { chip("borrar historial") }
                            .confirmationDialog("¿borrar todo el historial, incluidos los favoritos?", isPresented: $confirmarBorrado, titleVisibility: .visible) {
                                Button("borrar todo", role: .destructive) { historial.borrarTodo() }
                                Button("cancelar", role: .cancel) {}
                            }
                        Button { limpiarTemporales() } label: { chip(limpio ? "listo" : "limpiar temporales") }
                    }

                    section("acerca de")
                    Text("Guardar \(version)\nlos videos van directo a fotos. nada se sube a ningun lado y no hay cuentas ni anuncios.\ntiktok usa el servicio publico tikwm.com; instagram y reddit se leen directo de sus paginas con tu sesion; x usa fxtwitter.")
                        .font(.system(size: 12, design: .monospaced)).foregroundStyle(ink.opacity(0.45)).lineSpacing(4)
                        .padding(.bottom, 40)
                }.padding(.horizontal, 24)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func chip(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(1.2)
            .foregroundStyle(ink).frame(maxWidth: .infinity).padding(.vertical, 13)
            .overlay(Rectangle().stroke(ink.opacity(0.25), lineWidth: 1))
    }

    private func limpiarTemporales() {
        let tmp = FileManager.default.temporaryDirectory
        for f in (try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: f)
        }
        limpio = true
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private func disconnect(_ s: Servicio) {
        Task { await IGSession.logout(s); if s == .instagram { igLogged = false } else { redditLogged = false } }
    }

    private func section(_ t: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(t.uppercased()).font(.system(size: 11, weight: .medium, design: .monospaced))
                .tracking(2).foregroundStyle(ink.opacity(0.4)).padding(.top, 30).padding(.bottom, 8)
            Rectangle().fill(ink.opacity(0.15)).frame(height: 1)
        }
    }

    private func row(_ title: String, _ sub: String, _ v: Binding<Bool>) -> some View {
        Toggle(isOn: v) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                Text(sub).font(.system(size: 12)).foregroundStyle(ink.opacity(0.5))
            }
        }
        .tint(accent).padding(.vertical, 12)
    }
}

struct IntroView: View {
    @State private var appear = false
    private let ink = Color(red: 0.96, green: 0.94, blue: 0.89)
    private let accent = Color(red: 1.0, green: 0.36, blue: 0.2)

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.05).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                ZStack(alignment: .bottom) {
                    Rectangle().fill(ink).frame(width: 74, height: 8)
                    Triangle().fill(accent).frame(width: 74, height: 44)
                        .offset(y: appear ? -26 : -150).opacity(appear ? 1 : 0)
                }.frame(width: 74, height: 110, alignment: .bottom).clipped()
                Text("guardar")
                    .font(.system(size: 52, weight: .black)).foregroundStyle(ink)
                    .opacity(appear ? 1 : 0).offset(y: appear ? 0 : 14)
                Text("pega. se guarda.")
                    .font(.system(size: 12, weight: .medium, design: .monospaced)).tracking(2)
                    .foregroundStyle(accent).opacity(appear ? 1 : 0)
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.7)) { appear = true } }
    }
}

private struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY)); p.closeSubpath(); return p
    }
}
