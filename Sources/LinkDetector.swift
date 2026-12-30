import AppKit
import Foundation

enum YouTubeLinkDetector {
    static func extractSupportedURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = url.host?.lowercased() else {
            return nil
        }

        let allowedHosts = [
            "youtu.be", "youtube.com",
            "facebook.com", "fb.watch",
            "x.com", "twitter.com",
            "reddit.com", "v.redd.it"
        ]

        let matches = allowedHosts.contains { base in
            host == base || host.hasSuffix(".\(base)")
        }
        return matches ? url : nil
    }

    static func extractYouTubeURL(from raw: String) -> URL? {
        extractSupportedURL(from: raw)
    }

    static func parseCustomSchemeURL(_ url: URL) -> (videoURL: URL, autoStart: Bool)? {
        guard url.scheme?.lowercased() == "ytdl" else { return nil }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let autoStart = components?.queryItems?.first(where: { $0.name == "autostart" })?.value == "1"

        if let encoded = components?.queryItems?.first(where: { $0.name == "url" })?.value,
           let target = extractSupportedURL(from: encoded) {
            return (target, autoStart)
        }

        let rest = url.absoluteString.replacingOccurrences(of: "ytdl://", with: "")
        if let direct = extractSupportedURL(from: rest) { return (direct, autoStart) }
        if let fallback = extractSupportedURL(from: "https://\(rest)") { return (fallback, autoStart) }
        return nil
    }

    static func readClipboardYouTubeURL(lastChangeCount: inout Int) -> URL? {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return nil }
        lastChangeCount = pasteboard.changeCount
        guard let str = pasteboard.string(forType: .string) else { return nil }
        return extractSupportedURL(from: str)
    }
}