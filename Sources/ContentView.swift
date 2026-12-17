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

    private let ink = Color(red: 0.96, green: 0.94, blue: 0.89)
    private let accent = Color(red: 1.0, green: 0.36, blue: 0.2)

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.05).ignoresSafeArea()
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
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("GUARDAR")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .tracking(3).foregroundStyle(accent)
                Spacer()
                Button { showHistory = true } label: {
                    Text(historial.items.isEmpty ? "HISTORIAL" : "HISTORIAL \(historial.items.count)")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .tracking(2).foregroundStyle(ink.opacity(0.6))
                        .padding(.vertical, 8).padding(.leading, 16)
                }
                .disabled(isWorking)
                Button { showSettings = true } label: {
                    Text("AJUSTES").font(.system(size: 12, weight: .medium, design: .monospaced))
                        .tracking(2).foregroundStyle(ink.opacity(0.6))
                        .padding(.vertical, 8).padding(.leading, 16)
                }
            }.padding(.top, 20)
            Text("pega el link.\nse guarda solo.")
                .font(.system(size: 46, weight: .black, design: .default))
                .foregroundStyle(ink).lineSpacing(-4)
                .padding(.top, 14)
            Text("tiktok, instagram, x, reddit y mas. varios links a la vez. va directo a fotos, sin pasar por icloud drive.")
                .font(.system(size: 14)).foregroundStyle(ink.opacity(0.55))
                .padding(.top, 12)

            Spacer(minLength: 16)
            HStack {
                Button("editar lote", systemImage: "list.number") {
                    focused = false
                    editarCola = true
                }
                Spacer()
                Toggle("sin historial", systemImage: privado ? "eye.slash.fill" : "eye", isOn: $privado)
                    .toggleStyle(.button)
            }
            .disabled(isWorking).font(.footnote.bold()).tint(accent).padding(.bottom, 10)

            TextField("", text: $text, prompt: Text("tiktok, instagram, x o reddit").foregroundColor(ink.opacity(0.3)), axis: .vertical)
                .lineLimit(1...5)
                .font(.system(size: 15, design: .monospaced)).foregroundStyle(ink)
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($focused)
                .disabled(isWorking)
                .padding(16)
                .overlay(Rectangle().stroke(ink.opacity(0.25), lineWidth: 1))
                .submitLabel(.go).onSubmit(start)

            HStack(spacing: 10) {
                Button(action: paste) { label("pegar", filled: false) }.disabled(isWorking)
                Button(action: start) { label(isWorking ? "descargando" : (!text.isEmpty && text == pendientes ? "continuar" : "descargar"), filled: true) }
                    .disabled(isWorking || text.isEmpty)
            }
            .padding(.top, 10)

            if isWorking && quedanMas {
                Button(detener ? "seguir con el lote" : "detener después del actual") {
                    detener.toggle()
                }
                .font(.footnote.bold()).foregroundStyle(accent).padding(.top, 12)
            }

            Button(action: igButton) {
                Text((igLogged ? "instagram conectado  /  salir" : "iniciar sesion en instagram").uppercased())
                    .font(.system(size: 11, weight: .medium, design: .monospaced)).tracking(1.2)
                    .foregroundStyle(igLogged ? accent : ink.opacity(0.45))
            }
            .padding(.top, 16)

            status.padding(.top, 22)
            if let p = progress, isWorking {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(ink.opacity(0.12))
                        Rectangle().fill(accent).frame(width: g.size.width * p)
                    }
                }.frame(height: 3).padding(.top, 12).animation(.easeOut(duration: 0.2), value: progress)
            }
            if let r = result, !isWorking { tarjeta(r).padding(.top, 18) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
    }

    private var isWorking: Bool { if case .working = phase { return true } else { return false } }

    private func label(_ s: String, filled: Bool) -> some View {
        Text(s.uppercased())
            .font(.system(size: 13, weight: .bold, design: .monospaced)).tracking(1.5)
            .foregroundStyle(filled ? Color.black : ink)
            .frame(maxWidth: .infinity).padding(.vertical, 16)
            .background(filled ? accent : Color.clear)
            .overlay(Rectangle().stroke(filled ? accent : ink.opacity(0.25), lineWidth: 1))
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
            }.frame(width: 64, height: 64).clipped()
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
        .padding(12).overlay(Rectangle().stroke(ink.opacity(0.18), lineWidth: 1))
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
