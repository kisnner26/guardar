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
    @State private var pestaña = 0
    @AppStorage("paisaje") private var paisaje = 0
    @State private var limpio = false
    @Binding var igLogged: Bool
    @Binding var redditLogged: Bool
    var openLogin: (Servicio) -> Void

    private let ink = Color.white
    private let accent = Color.hielo

    var body: some View {
        ZStack {
            Paisaje()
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

                    Picker("ajustes", selection: $pestaña) {
                        Text("general").tag(0)
                        Text("cuentas").tag(1)
                        Text("datos").tag(2)
                    }.pickerStyle(.segmented).padding(6).cristal(22).padding(.vertical, 16)
                    if pestaña == 0 {
                        VStack(alignment: .leading) {
                            Label("fondo", systemImage: "mountain.2").font(.headline)
                            Picker("fondo", selection: $paisaje) {
                                Text("ocaso").tag(0)
                                Text("polar").tag(1)
                                Text("carbón").tag(2)
                            }.pickerStyle(.segmented)
                        }.padding(18).cristal().padding(.bottom, 14)
                        VStack(alignment: .leading, spacing: 0) {
                            section("descarga")
                            row("calidad hd en tiktok", "usa la version de mayor resolucion", $hd)
                            row("album \"Guardar\"", "ademas de la galeria, agrupa todo en un album propio", $album)

                            section("entrada")
                            row("detectar link al abrir", "si copiaste un link, aparece listo en la caja", $clipboard)
                            row("descargar al pegar", "el boton pegar tambien inicia la descarga", $autoStart)
                            row("descargar al abrir", "si hay un link copiado, se guarda solo al abrir la app", $autoOpen)

                            section("sensaciones")
                            row("vibracion", "respuesta al terminar o fallar", $haptics)

                        }.padding(.horizontal, 18).padding(.bottom, 16).cristal(30)
                    } else if pestaña == 1 {
                        VStack(alignment: .leading, spacing: 0) {
                            section("instagram")
                            Button(action: { igLogged ? disconnect(.instagram) : { dismiss(); openLogin(.instagram) }() }) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(igLogged ? "sesion conectada" : "sin sesion")
                                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                                        Text(igLogged ? "toca para cerrar sesion y borrar las cookies" : "necesaria solo para reels que bloquean la descarga")
                                            .font(.system(size: 12)).foregroundStyle(ink.opacity(0.78)).multilineTextAlignment(.leading)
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
                                            .font(.system(size: 12)).foregroundStyle(ink.opacity(0.78)).multilineTextAlignment(.leading)
                                    }
                                    Spacer()
                                    Text((redditLogged ? "salir" : "entrar").uppercased())
                                        .font(.system(size: 12, weight: .bold, design: .monospaced)).tracking(1.5)
                                        .foregroundStyle(accent)
                                }.padding(.vertical, 14)
                            }

                        }.padding(.horizontal, 18).padding(.bottom, 16).cristal(30)
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            section("datos")
                            VStack(alignment: .leading, spacing: 6) {
                                Text("\(historial.items.count) descargas guardadas en el historial")
                                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                                Text(historial.porFuente.isEmpty ? "aun no hay estadisticas"
                                     : historial.porFuente.map { "\($0.fuente) \($0.total)" }.joined(separator: "   "))
                                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(ink.opacity(0.78))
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
                        }.padding(.horizontal, 18).padding(.bottom, 16).cristal(30)
                    }
                }.padding(.horizontal, 24)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func chip(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(1.2)
            .foregroundStyle(ink).frame(maxWidth: .infinity).padding(.vertical, 13)
            .cristal(22)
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
                .tracking(2).foregroundStyle(accent).padding(.top, 30).padding(.bottom, 8)
            Rectangle().fill(ink.opacity(0.15)).frame(height: 1)
        }
    }

    private func row(_ title: String, _ sub: String, _ v: Binding<Bool>) -> some View {
        Toggle(isOn: v) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                Text(sub).font(.system(size: 12)).foregroundStyle(ink.opacity(0.78))
            }
        }
        .tint(accent).padding(.vertical, 12)
    }
}

struct IntroView: View {
    @Environment(\.accessibilityReduceMotion) private var reducir
    @State private var aparece = false
    var body: some View {
        ZStack {
            Paisaje()
            VStack(spacing: 18) {
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 48, weight: .light))
                    .frame(width: 104, height: 104).cristal(36)
                    .scaleEffect(aparece || reducir ? 1 : 0.8)
                Text("guardar").font(.system(.largeTitle, design: .rounded, weight: .light))
            }.foregroundStyle(.white)
        }
        .onAppear { withAnimation(reducir ? nil : .smooth(duration: 0.65)) { aparece = true } }
    }
}
