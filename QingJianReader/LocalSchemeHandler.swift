import Foundation
import WebKit

final class LocalSchemeHandler: NSObject, WKURLSchemeHandler {
    private let rootPath: String
    private var activeTaskIDs = Set<ObjectIdentifier>()

    init(rootDirectory: URL) {
        self.rootPath = rootDirectory.standardizedFileURL.path
        super.init()
    }

    private func mimeType(for pathExtension: String) -> String {
        switch pathExtension.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "application/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "ttf": return "font/ttf"
        case "otf": return "font/otf"
        case "txt": return "text/plain; charset=utf-8"
        default: return "application/octet-stream"
        }
    }

    private func localFileURL(for url: URL) -> URL? {
        var relative = url.path.removingPercentEncoding ?? url.path
        while relative.hasPrefix("/") { relative.removeFirst() }
        if relative.isEmpty { relative = "index.html" }
        let candidate = URL(fileURLWithPath: relative)
            .appendingPathComponent("") // normalize placeholder
        _ = candidate
        let resolved = URL(fileURLWithPath: rootPath, isDirectory: true)
            .appendingPathComponent(relative, isDirectory: false)
            .standardizedFileURL
        let basePrefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard resolved.path.hasPrefix(basePrefix) else { return nil }
        return resolved
    }

    private func loadPayload(fileURL: URL, rangeHeader: String?) -> (Int, Data, [String: String]) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let sizeNumber = attrs[.size] as? NSNumber else {
            return (404, Data(), [:])
        }
        let total = sizeNumber.int64Value
        var status = 200
        var start: Int64 = 0
        var end: Int64 = max(0, total - 1)
        var extra: [String: String] = [:]

        if let range = rangeHeader, range.hasPrefix("bytes=") {
            let spec = String(range.dropFirst(6)).split(separator: ",").first.map(String.init) ?? ""
            let parts = spec.split(separator: "-", omittingEmptySubsequences: false)
            if parts.count == 2, let s = Int64(parts[0]), s >= 0, s < total {
                let e = Int64(parts[1]).map { min($0, total - 1) } ?? (total - 1)
                if e >= s {
                    status = 206
                    start = s
                    end = e
                    extra["Content-Range"] = "bytes \(start)-\(end)/\(total)"
                }
            }
        }

        do {
            let handle = try FileHandle(forReadingFrom: fileURL)
            defer { try? handle.close() }
            try handle.seek(toOffset: UInt64(start))
            let length = Int(end - start + 1)
            let data = length > 0 ? (try handle.read(upToCount: length) ?? Data()) : Data()
            extra["Content-Length"] = "\(data.count)"
            _ = total
            return (status, data, extra)
        } catch {
            return (500, Data(), [:])
        }
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let taskID = ObjectIdentifier(urlSchemeTask)
        activeTaskIDs.insert(taskID)

        guard let url = urlSchemeTask.request.url, let fileURL = localFileURL(for: url) else {
            let resp = HTTPURLResponse(url: urlSchemeTask.request.url ?? URL(string: "qingjian://localhost/")!, statusCode: 400, httpVersion: "HTTP/1.1", headerFields: nil)
            urlSchemeTask.didReceive(resp!)
            urlSchemeTask.didCompleteWithError(NSError(domain: "QingJianLocal", code: 400))
            activeTaskIDs.remove(taskID)
            return
        }
        let rangeHeader = urlSchemeTask.request.value(forHTTPHeaderField: "Range")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let (status, data, extraHeaders) = self.loadPayload(fileURL: fileURL, rangeHeader: rangeHeader)
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.activeTaskIDs.contains(taskID) else { return }
                self.activeTaskIDs.remove(taskID)
                var headers: [String: String] = [
                    "Content-Type": self.mimeType(for: fileURL.pathExtension),
                    "Content-Length": "\(data.count)",
                    "Access-Control-Allow-Origin": "*",
                    "Cache-Control": "public, max-age=3600",
                    "Accept-Ranges": "bytes"
                ]
                for (k, v) in extraHeaders { headers[k] = v }
                if let resp = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) {
                    urlSchemeTask.didReceive(resp)
                    if !data.isEmpty { urlSchemeTask.didReceive(data) }
                    urlSchemeTask.didFinish()
                } else {
                    urlSchemeTask.didCompleteWithError(NSError(domain: "QingJianLocal", code: 500))
                }
            }
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        activeTaskIDs.remove(ObjectIdentifier(urlSchemeTask))
    }
}
