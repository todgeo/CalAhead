import Foundation

public struct MeetingLink: Hashable, Sendable, Identifiable, Codable {
    public enum Provider: String, Codable, Sendable { case zoom = "Zoom", meet = "Google Meet", teams = "Microsoft Teams", webex = "Webex" }
    public let provider: Provider
    public let url: URL
    public var id: String { url.absoluteString }
}

public enum MeetingLinkDetector {
    public static func detect(url: URL? = nil, location: String? = nil, notes: String? = nil) -> [MeetingLink] {
        let text = decodeHTML([url?.absoluteString, location, notes].compactMap { $0 }.joined(separator: "\n"))
        guard !text.isEmpty else { return [] }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        var seen = Set<String>()
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let url = match.url, url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
                  url.port == nil || url.port == 443,
                  let host = url.host?.lowercased(), let provider = provider(host: host, path: url.path),
                  seen.insert(url.absoluteString).inserted else { return nil }
            return MeetingLink(provider: provider, url: url)
        }
    }

    private static func decodeHTML(_ text: String) -> String {
        var result = text
        for (entity, value) in [("&amp;", "&"), ("&quot;", "\""), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] {
            result = result.replacingOccurrences(of: entity, with: value)
        }
        guard let expression = try? NSRegularExpression(pattern: "&#(x[0-9a-fA-F]+|[0-9]+);") else { return result }
        for match in expression.matches(in: result, range: NSRange(result.startIndex..., in: result)).reversed() {
            guard let range = Range(match.range, in: result), let digits = Range(match.range(at: 1), in: result) else { continue }
            let code = String(result[digits])
            let number = code.hasPrefix("x") ? UInt32(code.dropFirst(), radix: 16) : UInt32(code)
            if let number, let scalar = UnicodeScalar(number) { result.replaceSubrange(range, with: String(scalar)) }
        }
        return result
    }

    private static func provider(host: String, path: String) -> MeetingLink.Provider? {
        func domain(_ root: String) -> Bool { host == root || host.hasSuffix("." + root) }
        if (domain("zoom.us") || domain("zoom.com")),
           path.hasPrefix("/j/") || path.hasPrefix("/my/") || path.hasPrefix("/wc/join/") { return .zoom }
        if host == "meet.google.com", path.range(of: "^/[a-z]{3}-[a-z]{4}-[a-z]{3}/?$", options: .regularExpression) != nil { return .meet }
        if (host == "teams.microsoft.com" || host == "teams.live.com" || host == "teams.cloud.microsoft"),
           path.hasPrefix("/l/meetup-join/") || path.hasPrefix("/meet/") { return .teams }
        if domain("webex.com"), path.contains("/j.php") || path.hasPrefix("/meet/") || path.hasPrefix("/join/") { return .webex }
        return nil
    }
}
