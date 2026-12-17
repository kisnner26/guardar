import SwiftUI

struct SvcID: Identifiable { let svc: Servicio; var id: String { svc.dominio } }

struct ContentView: View {
    enum Phase: Equatable { case idle, working(String), done(String), failed(String) }

    @State private var editarCola = false
    @State private var privado = false
    @State private var detener = false
    @State private var quedanMas = false
    @State private var pendientes = ""
    @State private var text = ""
    @State private var phase: Phase = .idle
    @FocusState private var focused: Bool
    @State private var loginSvc: Servicio?
    @State private var redditLogged = false
    @State private var igLogged = false
    @State private var showSettings = false
    @State private var showHistory = false
    @State private var progress: Double?
    @State private var result: Registro?
    @ObservedObject private var historial = Historial.shared
    @Environment(\.scenePhase) private var scenePhase

    private let ink = Color.white
    private let accent = Color.hielo

    var body: some View {
        ZStack {
            Paisaje()
            GeometryReader { espacio in
                ScrollView {
                    panel.frame(minHeight: espacio.size.height)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .onChange(of: scenePhase) { _, p in if p == .active { grabClipboardIfLink() } }
        .onAppear { grabClipboardIfLink(); Task { igLogged = await IGSession.isLoggedIn(); redditLogged = await IGSession.isLoggedIn(.reddit) } }
        .sheet(isPresented: $editarCola) {
            ColaView(texto: text) { text = $0; phase = .idle; result = nil }
        }
        .sheet(isPresented: $showHistory) { HistorialView { link in text = link; start() } }
        .sheet(isPresented: $showSettings) { AjustesView(igLogged: $igLogged, redditLogged: $redditLogged, openLogin: { s in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { loginSvc = s } }) }
        .sheet(item: Binding(get: { loginSvc.map(SvcID.init) }, set: { loginSvc = $0?.svc })) { item in
            IGLoginView(servicio: item.svc) {
                if item.svc == .instagram { igLogged = true } else { redditLogged = true }
                phase = .done("\(item.svc.titulo) conectado")
            }
        }
    }

    private var panel: some View {
        VStack(spacing: 16) {
            HStack {
                Label("guardar", systemImage: "arrow.down.to.line.compact")
                    .font(.title2.weight(.semibold)).tracking(-0.7)
                Spacer()
                Button { showHistory = true } label: {
                    Label("historial", systemImage: "clock.arrow.circlepath").labelStyle(.iconOnly)
                    if !historial.items.isEmpty { Text(historial.items.count, format: .number).font(.caption.bold()) }
                }
                .padding(.horizontal, 15).frame(height: 46).cristal(24).disabled(isWorking)
                Button { showSettings = true } label: {
                    Label("ajustes", systemImage: "slider.horizontal.3").labelStyle(.iconOnly)
                        .frame(width: 46, height: 46).cristal(23)
                }
            }.foregroundStyle(.white).padding(.top, 10)
            Spacer(minLength: 36)
            if !focused && result == nil && !isWorking {
                VStack(alignment: .leading, spacing: 6) {
                    Text("de un enlace\na tus fotos.")
                        .font(.system(size: 44, weight: .light, design: .rounded)).tracking(-1.6)
                    Text("tiktok, instagram, x, reddit y más")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.88))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .shadow(color: .black.opacity(0.65), radius: 8, y: 2)
            }
            if let r = result, !isWorking { tarjeta(r) }
            VStack(spacing: 16) {
                HStack {
                    Image(systemName: "link").foregroundStyle(accent)
                    TextField("pega uno o varios enlaces", text: $text, axis: .vertical)
                        .lineLimit(1...4).keyboardType(.URL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($focused).submitLabel(.go).onSubmit(start)
                    if !text.isEmpty {
                        Button("limpiar", systemImage: "xmark.circle.fill") { text = "" }
                            .labelStyle(.iconOnly).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 58)
                .background(.black.opacity(0.29), in: RoundedRectangle(cornerRadius: 20))
                .disabled(isWorking)
                HStack {
                    Button("editar lote", systemImage: "list.number") {
                        focused = false
                        editarCola = true
                    }
                    Spacer()
                    Toggle("sin historial", systemImage: privado ? "eye.slash.fill" : "eye", isOn: $privado)
                        .toggleStyle(.button)
                }.disabled(isWorking).font(.subheadline.weight(.medium))
                HStack(spacing: 10) {
                    Button(action: paste) { label("pegar", filled: false) }.disabled(isWorking)
                    Button(action: start) {
                        label(isWorking ? "descargando" : (!text.isEmpty && text == pendientes ? "continuar" : "descargar"), filled: true)
                    }.disabled(isWorking || text.isEmpty).opacity(text.isEmpty ? 0.62 : 1)
                }
                if phase != .idle { status }
                if let p = progress, isWorking { ProgressView(value: min(max(p, 0), 1)).tint(accent) }
                if isWorking && quedanMas {
                    Button(detener ? "seguir con el lote" : "detener después del actual") { detener.toggle() }
                }
            }.padding(16).cristal(34)
            Button(action: igButton) {
                Label(igLogged ? "salir de instagram" : "conectar instagram", systemImage: "camera")
                    .font(.footnote.weight(.medium)).padding(.horizontal, 18).frame(height: 44).cristal(22)
            }.foregroundStyle(.white)
            Spacer(minLength: 8)
        }.padding(.horizontal, 18)
    }

    private var isWorking: Bool { if case .working = phase { return true } else { return false } }

    private func label(_ s: String, filled: Bool) -> some View {
        Label(s, systemImage: filled ? "arrow.down.to.line" : "doc.on.clipboard")
            .font(.subheadline.bold()).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 52).cristal(26, activo: filled)
    }

    @ViewBuilder private var status: some View {
        switch phase {
        case .idle: EmptyView()
        case .working(let m):
            HStack(spacing: 10) { ProgressView().tint(accent); Text(m).foregroundStyle(ink.opacity(0.7)) }
                .font(.system(size: 14, design: .monospaced))
        case .done(let m):
            Text(m).font(.system(size: 14, weight: .semibold, design: .monospaced)).foregroundStyle(accent)
        case .failed(let m):
            Text(m).font(.system(size: 14, design: .monospaced)).foregroundStyle(Color(red: 1, green: 0.5, blue: 0.5))
        }
    }

    private func tarjeta(_ r: Registro) -> some View {
        HStack(spacing: 14) {
            Group {
                if let s = r.portada, let u = URL(string: s) {
                    AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { ink.opacity(0.08) }
                } else { ink.opacity(0.08) }
            }.frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 4) {
                Text(r.titulo.isEmpty ? r.fuente : r.titulo).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ink).lineLimit(2)
                Text(r.fuente.uppercased()).font(.system(size: 10, weight: .medium, design: .monospaced))
                    .tracking(1.5).foregroundStyle(ink.opacity(0.45))
                Button {
                    if let u = URL(string: "photos-redirect://") { UIApplication.shared.open(u) }
                } label: {
                    Text("ABRIR FOTOS").font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(1.2)
                        .foregroundStyle(accent)
                }.padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(12).cristal()
    }

    private func igButton() {
        if igLogged { Task { await IGSession.logout(); igLogged = false } } else { loginSvc = .instagram }
    }

    private func paste() {
        if let s = UIPasteboard.general.string { text = s; if Ajuste.on(Ajuste.autoStart) { start() } }
    }

    private func grabClipboardIfLink() {
        guard !editarCola, !showHistory, !showSettings, loginSvc == nil, !isWorking,
              Ajuste.on(Ajuste.clipboard), text.isEmpty, UIPasteboard.general.hasStrings,
              let s = UIPasteboard.general.string, Downloader.extractLink(s) != nil else { return }
        text = s
        if Ajuste.on(Ajuste.autoOpen) { start() }
    }

    private func start() {
        focused = false
        guard !isWorking else { return }
        let links = Downloader.extractLinks(text)
        guard !links.isEmpty else { phase = .failed(GuardarError.badLink.localizedDescription); return }
        detener = false
        quedanMas = links.count > 1
        phase = .working("preparando descarga")
        Task {
            var restantes: [String] = []
            var ok = 0, fail = 0
            var lastError = ""
            var last: Registro?
            for (i, link) in links.enumerated() {
                if detener {
                    restantes.append(contentsOf: links.dropFirst(i).map(\.absoluteString))
                    break
                }
                quedanMas = i + 1 < links.count
                let tag = links.count > 1 ? "\(i + 1) de \(links.count): " : ""
                do {
                    progress = 0
                    phase = .working(tag + "buscando video")
                    let clip = try await Downloader.fetch(link)
                    phase = .working(tag + "guardando en fotos")
                    let n = try await Downloader.save(clip) { p in Task { @MainActor in progress = p } }
                    let reg = Registro(link: link.absoluteString, titulo: clip.title, autor: clip.author,
                                       fuente: Downloader.fuente(link),
                                       portada: (clip.cover ?? clip.images.first)?.absoluteString,
                                       fecha: Date(), cantidad: n, esVideo: clip.video != nil)
                    if !privado { historial.agregar(reg) }
                    last = reg; ok += 1
                } catch {
                    restantes.append(link.absoluteString)
                    fail += 1; lastError = error.localizedDescription
                }
            }
            progress = nil
            result = last
            pendientes = restantes.joined(separator: "\n")
            text = pendientes
            if restantes.count > fail {
                let resumen = "\(ok) guardados, \(restantes.count) pendientes"
                phase = fail == 0 ? .done(resumen) : .failed(resumen + " (\(fail) con error)")
            } else if fail == 0 {
                phase = .done(ok == 1 ? "guardado en fotos" : "\(ok) guardados en fotos")
                if Ajuste.on(Ajuste.haptics) { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            } else {
                phase = .failed(ok > 0 ? "\(ok) guardados, \(fail) fallaron. \(lastError)" : lastError)
                if Ajuste.on(Ajuste.haptics) { UINotificationFeedbackGenerator().notificationOccurred(.error) }
            }
        }
    }
}
