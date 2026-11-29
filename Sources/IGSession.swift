import SwiftUI
import WebKit

enum Servicio {
    case instagram, reddit
    var dominio: String { self == .instagram ? "instagram.com" : "reddit.com" }
    var titulo: String { self == .instagram ? "instagram" : "reddit" }
    var login: URL { URL(string: self == .instagram ? "https://www.instagram.com/accounts/login/" : "https://www.reddit.com/login/")! }
    var cookiesDeSesion: [String] { self == .instagram ? ["sessionid"] : ["reddit_session", "token_v2"] }
}

/// sesion de instagram del propio usuario. las cookies viven en el almacen de WKWebView
/// de la app y solo se usan para pedir los reels que esa cuenta ya puede ver.
@MainActor
enum IGSession {
    static func cookies(_ svc: Servicio = .instagram) async -> [HTTPCookie] {
        let all = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        return all.filter { $0.domain.contains(svc.dominio) }
    }

    static func isLoggedIn(_ svc: Servicio = .instagram) async -> Bool {
        await cookies(svc).contains { svc.cookiesDeSesion.contains($0.name) && !$0.value.isEmpty }
    }

    /// copia las cookies al almacen de URLSession para poder usarlas en las peticiones
    static func syncToURLSession(_ svc: Servicio = .instagram) async {
        for c in await cookies(svc) { HTTPCookieStorage.shared.setCookie(c) }
    }

    static func logout(_ svc: Servicio = .instagram) async {
        let store = WKWebsiteDataStore.default()
        let name = svc.dominio.replacingOccurrences(of: ".com", with: "")
        let records = await store.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes())
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                               for: records.filter { $0.displayName.contains(name) })
        for c in HTTPCookieStorage.shared.cookies ?? [] where c.domain.contains(svc.dominio) {
            HTTPCookieStorage.shared.deleteCookie(c)
        }
    }
}

struct IGLoginView: View {
    @Environment(\.dismiss) private var dismiss
    var servicio: Servicio = .instagram
    var onLoggedIn: () -> Void

    var body: some View {
        NavigationStack {
            WebLogin(servicio: servicio, onLoggedIn: { onLoggedIn(); dismiss() })
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(servicio.titulo).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarLeading) { Button("cerrar") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}

private struct WebLogin: UIViewRepresentable {
    var servicio: Servicio
    var onLoggedIn: () -> Void

    func makeUIView(context: Context) -> WKWebView {
        let w = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        w.load(URLRequest(url: servicio.login))
        context.coordinator.start(servicio)
        return w
    }
    func updateUIView(_ v: WKWebView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onLoggedIn) }

    final class Coordinator {
        let onLoggedIn: () -> Void
        var timer: Timer?
        init(_ f: @escaping () -> Void) { onLoggedIn = f }
        func start(_ svc: Servicio) {
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
                Task { @MainActor in
                    if await IGSession.isLoggedIn(svc) { t.invalidate(); self?.onLoggedIn() }
                }
            }
        }
        deinit { timer?.invalidate() }
    }
}
