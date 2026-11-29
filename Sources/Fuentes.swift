import Foundation

/// fuentes sin cuenta: streamable, bluesky, enlaces directos y cualquier pagina con un video incrustado
enum Fuentes {
    static let safariUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    static let videoExts = ["mp4", "mov", "m4v"]
    static let imageExts = ["jpg", "jpeg", "png", "webp", "gif", "heic"]

    private static func get(_ url: URL, accept: String? = nil) async throws -> (Data, HTTPURLResponse) {
        var r = URLRequest(url: url)
        r.timeoutInterval = 20
        r.setValue(safariUA, forHTTPHeaderField: "User-Agent")
        if let accept { r.setValue(accept, forHTTPHeaderField: "Accept") }
        let (d, resp) = try await URLSession.shared.data(for: r)
        return (d, resp as? HTTPURLResponse ?? HTTPURLResponse())
    }

    private static func normalize(_ s: String) -> URL? {
        var t = s.replacingOccurrences(of: "&amp;", with: "&")
        if t.hasPrefix("https:https:") { t.removeFirst(6) }
        if t.hasPrefix("//") { t = "https:" + t }
        return URL(string: t)
    }

    // MARK: despacho
    static func fetch(_ link: URL) async throws -> Clip {
        let host = (link.host ?? "").lowercased()
        if host == "streamable.com" || host.hasSuffix(".streamable.com") { return try await streamable(link) }
        if host == "bsky.app" || host.hasSuffix(".bsky.app") { return try await bluesky(link) }
        let ext = link.pathExtension.lowercased()
        if videoExts.contains(ext) { return Clip(title: "", author: "", cover: nil, video: link, images: []) }
        if imageExts.contains(ext) { return Clip(title: "", author: "", cover: nil, video: nil, images: [link]) }
        return try await generic(link)
    }

    // MARK: streamable
    static func streamable(_ link: URL) async throws -> Clip {
        guard let code = link.pathComponents.filter({ $0 != "/" }).last(where: { !["e", "o", "s"].contains($0) }),
              let api = URL(string: "https://api.streamable.com/videos/\(code)") else { throw GuardarError.badLink }
        let (data, resp) = try await get(api)
        guard resp.statusCode == 200,
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = root["files"] as? [String: Any] else { throw GuardarError.notFound }
        for key in ["mp4", "original", "mp4-mobile"] {
            if let u = (files[key] as? [String: Any])?["url"] as? String, !u.isEmpty, let url = normalize(u) {
                return Clip(title: root["title"] as? String ?? "", author: "", cover: nil, video: url, images: [])
            }
        }
        throw GuardarError.notFound
    }

    // MARK: bluesky
    static func bluesky(_ link: URL) async throws -> Clip {
        let p = link.pathComponents.filter { $0 != "/" }
        guard let i = p.firstIndex(of: "profile"), i + 3 < p.count, p[i + 2] == "post" else { throw GuardarError.badLink }
        let actor = p[i + 1], rkey = p[i + 3]
        var did = actor
        if !actor.hasPrefix("did:") {
            let (d, _) = try await get(URL(string: "https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=\(actor)")!)
            guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any], let v = o["did"] as? String else { throw GuardarError.notFound }
            did = v
        }
        let uri = "at://\(did)/app.bsky.feed.post/\(rkey)"
        var c = URLComponents(string: "https://public.api.bsky.app/xrpc/app.bsky.feed.getPostThread")!
        c.queryItems = [.init(name: "uri", value: uri), .init(name: "depth", value: "0")]
        let (data, resp) = try await get(c.url!)
        guard resp.statusCode == 200,
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let post = (root["thread"] as? [String: Any])?["post"] as? [String: Any] else { throw GuardarError.notFound }
        let text = (post["record"] as? [String: Any])?["text"] as? String ?? ""
        var embed = post["embed"] as? [String: Any]
        if let m = embed?["media"] as? [String: Any] { embed = m }   // post con cita + media

        // imagenes
        if let imgs = embed?["images"] as? [[String: Any]] {
            let urls = imgs.compactMap { ($0["fullsize"] as? String).flatMap(URL.init) }
            if !urls.isEmpty { return Clip(title: text, author: actor, cover: nil, video: nil, images: urls) }
        }
        // video: el blob original vive en el pds del autor
        var rec = post["record"] as? [String: Any]
        var recEmbed = rec?["embed"] as? [String: Any]
        if let m = recEmbed?["media"] as? [String: Any] { recEmbed = m }
        rec = nil
        if let cid = ((recEmbed?["video"] as? [String: Any])?["ref"] as? [String: Any])?["$link"] as? String {
            let pds = try await pdsHost(for: did)
            var b = URLComponents(string: "\(pds)/xrpc/com.atproto.sync.getBlob")!
            b.queryItems = [.init(name: "did", value: did), .init(name: "cid", value: cid)]
            if let u = b.url { return Clip(title: text, author: actor, cover: nil, video: u, images: []) }
        }
        throw GuardarError.notFound
    }

    private static func pdsHost(for did: String) async throws -> String {
        let url = did.hasPrefix("did:web:")
            ? URL(string: "https://\(did.dropFirst(8))/.well-known/did.json")!
            : URL(string: "https://plc.directory/\(did)")!
        let (d, _) = try await get(url)
        guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any],
              let svc = (o["service"] as? [[String: Any]])?.first(where: { ($0["id"] as? String)?.hasSuffix("atproto_pds") == true }),
              let ep = svc["serviceEndpoint"] as? String else { throw GuardarError.notFound }
        return ep
    }

    // MARK: pagina cualquiera (facebook, threads, pinterest, imgur, tumblr...)
    static func generic(_ link: URL) async throws -> Clip {
        let (data, resp) = try await get(link, accept: "text/html,application/xhtml+xml")
        guard resp.statusCode < 400, let html = String(data: data, encoding: .utf8) else { throw GuardarError.notFound }
        let patterns = [
            #"property=["']og:video:secure_url["'][^>]*content=["']([^"']+)["']"#,
            #"content=["']([^"']+)["'][^>]*property=["']og:video:secure_url["']"#,
            #"property=["']og:video(?::url)?["'][^>]*content=["']([^"']+)["']"#,
            #"content=["']([^"']+)["'][^>]*property=["']og:video(?::url)?["']"#,
            #"(?:name|property)=["']twitter:player:stream["'][^>]*content=["']([^"']+)["']"#,
            #""contentUrl"\s*:\s*"([^"]+)""#,
            #"<video[^>]+src=["']([^"']+)["']"#,
            #"<source[^>]+src=["']([^"']+\.(?:mp4|mov|m4v)[^"']*)["']"#
        ]
        for pat in patterns {
            guard let re = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else { continue }
            for m in re.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
                guard m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: html) else { continue }
                var raw = String(html[r]).replacingOccurrences(of: "\\/", with: "/").replacingOccurrences(of: "\\u0026", with: "&")
                raw = raw.replacingOccurrences(of: "&amp;", with: "&")
                guard let u = URL(string: raw, relativeTo: link)?.absoluteURL else { continue }
                let low = u.absoluteString.lowercased()
                // solo archivos directos: los streams hls/dash y los reproductores embebidos no sirven
                if videoExts.contains(u.pathExtension.lowercased()) || (low.contains(".mp4") && !low.contains(".m3u8")) {
                    return Clip(title: "", author: "", cover: nil, video: u, images: [])
                }
            }
        }
        throw GuardarError.notFound
    }
}
