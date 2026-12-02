import Foundation
import Photos
import AVFoundation

struct Clip {
    var title: String
    var author: String
    var cover: URL?
    var video: URL?
    var images: [URL]
    var referer: URL? = nil
    var audio: [URL] = []   // candidatos de audio por separado (videos de reddit)
}

enum GuardarError: LocalizedError {
    case badLink, notFound, denied, needsLogin, needsRedditLogin, network(String)
    var errorDescription: String? {
        switch self {
        case .badLink: return "eso no parece un link valido"
        case .notFound: return "no se pudo obtener el video. puede ser privado o haberse borrado"
        case .needsLogin: return "este reel bloquea la descarga sin cuenta. inicia sesion en instagram desde la app y vuelve a intentar"
        case .needsRedditLogin: return "reddit bloqueo la consulta. inicia sesion en reddit desde ajustes y vuelve a intentar"
        case .denied: return "sin permiso para la galeria. activalo en ajustes > guardar > fotos"
        case .network(let m): return m
        }
    }
}

enum Downloader {
    static func extractLinks(_ text: String) -> [URL] {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let found = detector?.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { $0.url } ?? []
        var seen = Set<String>()
        return found.filter { ["http", "https"].contains($0.scheme?.lowercased() ?? "") && seen.insert($0.absoluteString).inserted }
    }

    static func fuente(_ u: URL) -> String {
        let h = (u.host ?? "").lowercased()
        if h.contains("tiktok") { return "tiktok" }
        if h.contains("instagram") { return "instagram" }
        if isX(u) { return "x" }
        if isReddit(u) { return "reddit" }
        if h.contains("streamable") { return "streamable" }
        if h.contains("bsky") { return "bluesky" }
        return h.replacingOccurrences(of: "www.", with: "")
    }

    static func extractLink(_ text: String) -> URL? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let range = NSRange(text.startIndex..., in: text)
        let links = detector?.matches(in: text, range: range).compactMap { $0.url } ?? []
        let web = links.filter { ["http", "https"].contains($0.scheme?.lowercased() ?? "") }
        let known = web.first { u in
            let h = u.host ?? ""
            return h.contains("tiktok.com") || h.contains("instagram.com") || isX(u) || isReddit(u)
        }
        return known ?? web.first
    }

    static func isX(_ u: URL) -> Bool {
        let h = (u.host ?? "").lowercased()
        let hosts = ["x.com", "twitter.com", "mobile.twitter.com", "www.x.com", "www.twitter.com", "fxtwitter.com", "vxtwitter.com", "fixupx.com"]
        return hosts.contains(h) && u.path.contains("/status/")
    }

    static func isReddit(_ u: URL) -> Bool {
        let h = (u.host ?? "").lowercased()
        if h == "redd.it" || h == "www.redd.it" { return u.pathComponents.count > 1 }
        return (h == "reddit.com" || h.hasSuffix(".reddit.com")) && (u.path.contains("/comments/") || u.path.contains("/s/"))
    }

    static func fetch(_ link: URL) async throws -> Clip {
        if isReddit(link) { return try await fetchReddit(link) }
        if isX(link) { return try await fetchX(link) }
        if (link.host ?? "").contains("instagram.com") { return try await fetchInstagram(link) }
        if (link.host ?? "").lowercased().contains("tiktok.com") { return try await fetchTikTok(link) }
        return try await Fuentes.fetch(link)
    }

    // MARK: instagram
    private static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\u0026", with: "&")
         .replacingOccurrences(of: "\\", with: "")
         .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    /// los links "compartir" (/share/reel/xxx) redirigen al reel real: hay que seguirlos
    private static func resolveShare(_ link: URL) async -> URL {
        guard link.path.contains("/share/") else { return link }
        var req = URLRequest(url: link)
        req.timeoutInterval = 15
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        if let (_, resp) = try? await URLSession.shared.data(for: req),
           let final = resp.url, !final.path.contains("/share/"), !final.path.contains("/accounts/login") {
            return final
        }
        return link
    }

    static func fetchInstagram(_ original: URL) async throws -> Clip {
        let link = await resolveShare(original)
        let parts = link.pathComponents.filter { $0 != "/" }
        guard let i = parts.firstIndex(where: { ["reel", "reels", "p", "tv"].contains($0) }),
              i + 1 < parts.count else { throw GuardarError.badLink }
        let code = parts[i + 1]
        let uas = [
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            "facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)"
        ]
        let pages = ["https://www.instagram.com/reel/\(code)/embed/captioned/",
                     "https://www.instagram.com/p/\(code)/embed/captioned/",
                     "https://www.instagram.com/reel/\(code)/",
                     "https://www.instagram.com/reel/\(code)/embed/"]
        for (n, page) in pages.enumerated() {
            var req = URLRequest(url: URL(string: page)!)
            req.timeoutInterval = 20
            req.setValue(uas[n == 2 ? 1 : 0], forHTTPHeaderField: "User-Agent")
            req.setValue("es-ES,es;q=0.9", forHTTPHeaderField: "Accept-Language")
            guard let (data, _) = try? await URLSession.shared.data(for: req),
                  let html = String(data: data, encoding: .utf8) else { continue }
            let raw = firstMatch(#"video_url\\+":\\+"(.*?)\\+""#, in: html)
                ?? firstMatch(#"property="og:video(?::secure_url)?" content="([^"]+)""#, in: html)
                ?? firstMatch(#"<video[^>]+src="([^"]+)""#, in: html)
            if let raw, let url = URL(string: unescape(raw)) {
                let cover = firstMatch(#"property="og:image" content="([^"]+)""#, in: html)
                    .flatMap { URL(string: unescape($0)) }
                return Clip(title: "", author: "", cover: cover, video: url, images: [])
            }
        }
        // el embed no sirve para este reel: usar la sesion del usuario si existe
        guard await IGSession.isLoggedIn() else { throw GuardarError.needsLogin }
        return try await fetchInstagramWithSession(code)
    }

    private static func mediaID(from code: String) -> String? {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        var id = 0
        for ch in code.prefix(11) {
            guard let i = alphabet.firstIndex(of: ch) else { return nil }
            id = id &* 64 &+ i
        }
        return String(id)
    }

    private static func fetchInstagramWithSession(_ code: String) async throws -> Clip {
        guard let id = mediaID(from: code) else { throw GuardarError.badLink }
        await IGSession.syncToURLSession()
        var req = URLRequest(url: URL(string: "https://www.instagram.com/api/v1/media/\(id)/info/")!)
        req.timeoutInterval = 20
        req.setValue("936619743392459", forHTTPHeaderField: "X-IG-App-ID")
        req.setValue("https://www.instagram.com/reel/\(code)/", forHTTPHeaderField: "Referer")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { await IGSession.logout(); throw GuardarError.needsLogin }
        guard status == 200,
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let item = (root["items"] as? [[String: Any]])?.first else { throw GuardarError.notFound }
        let versions = item["video_versions"] as? [[String: Any]] ?? []
        let best = versions.max { ($0["width"] as? Int ?? 0) < ($1["width"] as? Int ?? 0) }
        if let u = (best?["url"] as? String).flatMap(URL.init) {
            let cover = ((item["image_versions2"] as? [String: Any])?["candidates"] as? [[String: Any]])?
                .first?["url"] as? String
            return Clip(title: "", author: "", cover: cover.flatMap(URL.init), video: u, images: [])
        }
        // carrusel o foto
        let nodes = (item["carousel_media"] as? [[String: Any]]) ?? [item]
        let imgs: [URL] = nodes.compactMap { n in
            let cands = (n["image_versions2"] as? [String: Any])?["candidates"] as? [[String: Any]]
            return (cands?.first?["url"] as? String).flatMap { URL(string: $0) }
        }
        if !imgs.isEmpty { return Clip(title: "", author: "", cover: nil, video: nil, images: imgs) }
        throw GuardarError.notFound
    }

    // MARK: reddit
    private static let safariUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    private static func redditRequest(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url)
        r.timeoutInterval = 20
        r.setValue(safariUA, forHTTPHeaderField: "User-Agent")
        return r
    }

    static func fetchReddit(_ link: URL) async throws -> Clip {
        await IGSession.syncToURLSession(.reddit)
        var url = link
        // enlaces cortos o de compartir: seguir la redireccion hasta /comments/ID
        if !url.path.contains("/comments/") {
            if let (_, resp) = try? await URLSession.shared.data(for: redditRequest(url)), let f = resp.url { url = f }
        }
        let parts = url.pathComponents
        guard let i = parts.firstIndex(of: "comments"), i + 1 < parts.count else { throw GuardarError.badLink }
        let id = parts[i + 1]
        var comps = URLComponents(string: "https://www.reddit.com/comments/\(id).json")!
        comps.queryItems = [.init(name: "raw_json", value: "1")]
        let (data, resp) = try await URLSession.shared.data(for: redditRequest(comps.url!))
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status == 403 || status == 429 || status == 401 { throw GuardarError.needsRedditLogin }
        guard status == 200,
              let root = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              var post = ((root.first?["data"] as? [String: Any])?["children"] as? [[String: Any]])?.first?["data"] as? [String: Any]
        else { throw GuardarError.notFound }
        if let parent = (post["crosspost_parent_list"] as? [[String: Any]])?.first { post = parent }
        let title = post["title"] as? String ?? ""

        // video alojado en reddit
        let media = (post["secure_media"] as? [String: Any]) ?? (post["media"] as? [String: Any])
        if let rv = media?["reddit_video"] as? [String: Any], let fb = (rv["fallback_url"] as? String).flatMap({ URL(string: $0) }) {
            let base = fb.deletingLastPathComponent()
            let audio = ["DASH_AUDIO_128.mp4", "DASH_AUDIO_64.mp4", "DASH_audio.mp4", "audio.mp4"].map { base.appendingPathComponent($0) }
            return Clip(title: title, author: "", cover: nil, video: fb, images: [], audio: (rv["is_gif"] as? Bool == true) ? [] : audio)
        }
        // gif convertido a video
        if let prev = ((post["preview"] as? [String: Any])?["reddit_video_preview"] as? [String: Any])?["fallback_url"] as? String,
           let u = URL(string: prev) {
            return Clip(title: title, author: "", cover: nil, video: u, images: [])
        }
        // galeria
        if let meta = post["media_metadata"] as? [String: Any],
           let order = ((post["gallery_data"] as? [String: Any])?["items"] as? [[String: Any]])?.compactMap({ $0["media_id"] as? String }) {
            let imgs: [URL] = order.compactMap { k in
                ((meta[k] as? [String: Any])?["s"] as? [String: Any])?["u"] as? String
            }.compactMap { URL(string: $0) }
            if !imgs.isEmpty { return Clip(title: title, author: "", cover: nil, video: nil, images: imgs) }
        }
        // imagen directa
        if let u = (post["url_overridden_by_dest"] as? String).flatMap({ URL(string: $0) }),
           ["jpg", "jpeg", "png", "webp"].contains(u.pathExtension.lowercased()) {
            return Clip(title: title, author: "", cover: nil, video: nil, images: [u])
        }
        throw GuardarError.notFound
    }

    // MARK: x (twitter)
    static func fetchX(_ link: URL) async throws -> Clip {
        let parts = link.pathComponents.filter { $0 != "/" }
        guard let i = parts.firstIndex(of: "status"), i + 1 < parts.count, i >= 1 else { throw GuardarError.badLink }
        let user = parts[i - 1], id = parts[i + 1].prefix { $0.isNumber }
        var req = URLRequest(url: URL(string: "https://api.fxtwitter.com/\(user)/status/\(id)")!)
        req.timeoutInterval = 20
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tweet = root["tweet"] as? [String: Any] else { throw GuardarError.notFound }
        // el video puede venir en el tweet o en el tweet citado
        let media = (tweet["media"] as? [String: Any])
            ?? ((tweet["quote"] as? [String: Any])?["media"] as? [String: Any])
        let all = (media?["all"] as? [[String: Any]]) ?? []
        let videos = (media?["videos"] as? [[String: Any]] ?? []) + all.filter { ["video", "gif"].contains($0["type"] as? String ?? "") }
        if let v = videos.compactMap({ ($0["url"] as? String).flatMap { URL(string: $0) } }).first {
            let thumb = (videos.first?["thumbnail_url"] as? String).flatMap { URL(string: $0) }
            return Clip(title: tweet["text"] as? String ?? "", author: user, cover: thumb, video: v, images: [])
        }
        let photos = (media?["photos"] as? [[String: Any]] ?? []).compactMap { ($0["url"] as? String).flatMap { URL(string: $0) } }
        if !photos.isEmpty { return Clip(title: "", author: user, cover: nil, video: nil, images: photos) }
        throw GuardarError.notFound
    }

    // MARK: tiktok
    static func fetchTikTok(_ link: URL) async throws -> Clip {
        do {
            return try await fetchTikWM(link)
        } catch {
            try Task.checkCancellation()
            return try await fetchTikTokPage(link)
        }
    }

    private static func fetchTikWM(_ link: URL) async throws -> Clip {
        var comps = URLComponents(string: "https://www.tikwm.com/api/")!
        comps.queryItems = [.init(name: "url", value: link.absoluteString), .init(name: "hd", value: "1")]
        var req = URLRequest(url: comps.url!)
        req.timeoutInterval = 25
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              (root["code"] as? Int) == 0,
              let d = root["data"] as? [String: Any] else { throw GuardarError.notFound }
        let images = (d["images"] as? [String] ?? []).compactMap { tiktokMediaURL($0, relativeTo: comps.url) }
        let wantHD = Ajuste.on(Ajuste.hd)
        let hdURL = tiktokMediaURL(d["hdplay"], relativeTo: comps.url)
        let standardURL = tiktokMediaURL(d["play"], relativeTo: comps.url)
        let v = (wantHD ? hdURL : nil) ?? standardURL ?? hdURL
        let author = (d["author"] as? [String: Any])?["unique_id"] as? String ?? ""
        let clip = Clip(title: d["title"] as? String ?? "",
                        author: author,
                        cover: tiktokMediaURL(d["cover"], relativeTo: comps.url),
                        video: images.isEmpty ? v : nil,
                        images: images)
        if clip.video == nil && clip.images.isEmpty { throw GuardarError.notFound }
        return clip
    }

    private static func tiktokMediaURL(_ value: Any?, relativeTo base: URL? = nil) -> URL? {
        guard let value = value as? String, !value.isEmpty,
              let url = URL(string: value, relativeTo: base)?.absoluteURL,
              url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    private static func fetchTikTokPage(_ link: URL) async throws -> Clip {
        var request = URLRequest(url: link, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue(safariUA, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let page = response.url,
              let host = page.host?.lowercased(),
              host == "tiktok.com" || host.hasSuffix(".tiktok.com"),
              let html = String(data: data, encoding: .utf8) else {
            throw GuardarError.network("tiktok no pudo responder. intenta de nuevo en unos minutos")
        }

        let mobileJSON = firstMatch(#"(?s)<script\b[^>]*\bid="api-data"[^>]*>(.*?)</script>"#, in: html)
        let desktopJSON = firstMatch(#"(?s)<script\b[^>]*\bid="__UNIVERSAL_DATA_FOR_REHYDRATION__"[^>]*>(.*?)</script>"#, in: html)
        let mobile = mobileJSON.flatMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }
        let desktop = desktopJSON.flatMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }
        let scope = desktop?["__DEFAULT_SCOPE__"] as? [String: Any]
        let detail = (mobile?["videoDetail"]
                      ?? scope?["webapp.video-detail"]
                      ?? scope?["webapp.reflow.video.detail"]) as? [String: Any]
        let info = detail?["itemInfo"] as? [String: Any]
        guard let item = info?["itemStruct"] as? [String: Any],
              let video = item["video"] as? [String: Any],
              let url = tiktokMediaURL(video["downloadAddr"]) ?? tiktokMediaURL(video["playAddr"]) else { throw GuardarError.notFound }
        let author = item["author"] as? [String: Any]
        return Clip(title: item["desc"] as? String ?? "",
                    author: author?["uniqueId"] as? String ?? "",
                    cover: tiktokMediaURL(video["cover"]),
                    video: url,
                    images: [],
                    referer: page)
    }

    private static func download(_ url: URL, ext: String, referer: URL? = nil, progress: ((Double) -> Void)? = nil) async throws -> URL {
        var request = URLRequest(url: url)
        if let referer {
            request.setValue(referer.absoluteString, forHTTPHeaderField: "Referer")
            request.setValue(safariUA, forHTTPHeaderField: "User-Agent")
        }
        let (tmp, resp) = try await ProgressDownload.run(request, progress: progress)
        if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) || h.mimeType == "text/html" {
            try? FileManager.default.removeItem(at: tmp)
            throw GuardarError.notFound
        }
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
        try FileManager.default.moveItem(at: tmp, to: dest)
        return dest
    }

    /// reddit sirve video y audio por separado: baja el audio disponible y los une sin recodificar
    private static func mergeAudio(video: URL, candidates: [URL]) async throws -> URL {
        var audioFile: URL?
        for c in candidates {
            if let f = try? await download(c, ext: "mp4") { audioFile = f; break }
        }
        guard let audioFile else { return video }   // sin pista de audio: queda mudo, como el original
        defer { try? FileManager.default.removeItem(at: audioFile) }
        let vAsset = AVURLAsset(url: video), aAsset = AVURLAsset(url: audioFile)
        guard let vTrack = try await vAsset.loadTracks(withMediaType: .video).first,
              let aTrack = try await aAsset.loadTracks(withMediaType: .audio).first else { return video }
        let comp = AVMutableComposition()
        let dur = try await vAsset.load(.duration)
        let cv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        try cv?.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: vTrack, at: .zero)
        cv?.preferredTransform = try await vTrack.load(.preferredTransform)
        let ca = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        let aDur = try await aAsset.load(.duration)
        try ca?.insertTimeRange(CMTimeRange(start: .zero, duration: min(dur, aDur)), of: aTrack, at: .zero)
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        guard let ex = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else { return video }
        ex.outputURL = out; ex.outputFileType = .mp4
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in ex.exportAsynchronously { c.resume() } }
        return ex.status == .completed ? out : video
    }

    private static let albumName = "Guardar"
    private static func findAlbum() -> PHAssetCollection? {
        let o = PHFetchOptions(); o.predicate = NSPredicate(format: "title = %@", albumName)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: o).firstObject
    }

    /// descarga y guarda directo en fotos. devuelve cuantos elementos se guardaron
    static func save(_ clip: Clip, progress: ((Double) -> Void)? = nil) async throws -> Int {
        let useAlbum = Ajuste.on(Ajuste.album)
        let status = await PHPhotoLibrary.requestAuthorization(for: useAlbum ? .readWrite : .addOnly)
        guard status == .authorized || status == .limited else { throw GuardarError.denied }

        var files: [(URL, Bool)] = []   // (archivo, esVideo)
        if let v = clip.video {
            var file = try await download(v, ext: "mp4", referer: clip.referer) { p in progress?(p * (clip.audio.isEmpty ? 1 : 0.85)) }
            if !clip.audio.isEmpty, let merged = try? await mergeAudio(video: file, candidates: clip.audio) {
                try? FileManager.default.removeItem(at: file)
                file = merged
            }
            files.append((file, true))
        } else {
            for (k, u) in clip.images.enumerated() {
                progress?(Double(k) / Double(max(clip.images.count, 1)))
                let e = Fuentes.imageExts.contains(u.pathExtension.lowercased()) ? u.pathExtension.lowercased() : "jpg"
                files.append((try await download(u, ext: e), false))
            }
        }
        defer { files.forEach { try? FileManager.default.removeItem(at: $0.0) } }

        let album = useAlbum ? findAlbum() : nil
        try await PHPhotoLibrary.shared().performChanges {
            var placeholders: [PHObjectPlaceholder] = []
            for (f, isVideo) in files {
                let r = isVideo ? PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: f)
                                : PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: f)
                if let ph = r?.placeholderForCreatedAsset { placeholders.append(ph) }
            }
            if useAlbum {
                let req = album.flatMap { PHAssetCollectionChangeRequest(for: $0) }
                    ?? PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: albumName)
                req.addAssets(placeholders as NSArray)
            }
        }
        return files.count
    }
}


/// descarga con progreso real: delegado de URLSession + continuacion
final class ProgressDownload: NSObject, URLSessionDownloadDelegate {
    private var cont: CheckedContinuation<(URL, URLResponse), Error>?
    private var onProgress: ((Double) -> Void)?
    private var moved: URL?

    static func run(_ request: URLRequest, progress: ((Double) -> Void)?) async throws -> (URL, URLResponse) {
        let d = ProgressDownload()
        d.onProgress = progress
        let session = URLSession(configuration: .default, delegate: d, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        return try await withCheckedThrowingContinuation { c in
            d.cont = c
            session.downloadTask(with: request).resume()
        }
    }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten w: Int64, totalBytesExpectedToWrite t: Int64) {
        if t > 0 { onProgress?(min(Double(w) / Double(t), 1)) }
    }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("dl-" + UUID().uuidString)
        try? FileManager.default.moveItem(at: location, to: dest)
        moved = dest
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let c = cont else { return }
        cont = nil
        if let error { c.resume(throwing: error) }
        else if let m = moved, let r = task.response { c.resume(returning: (m, r)) }
        else { c.resume(throwing: GuardarError.notFound) }
    }
}
