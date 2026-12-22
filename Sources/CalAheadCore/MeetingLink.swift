import Foundation

public struct MeetingLink: Hashable, Sendable, Identifiable, Codable {
    public enum Provider: String, Codable, Sendable { case zoom = "Zoom", meet = "Google Meet", teams = "Microsoft Teams", webex = "Webex" }
    public let provider: Provider
    public let url: URL
    public var id: String { url.absoluteString }
}

public enum MeetingLinkDetector {
    // Both are immutable and Sendable, so one shared instance serves every scan.
    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    private static let numericEntity = try? NSRegularExpression(pattern: "&#(x[0-9a-fA-F]+|[0-9]+);")

    public static func detect(url: URL? = nil, location: String? = nil, notes: String? = nil) -> [MeetingLink] {
        detect(inText: text(url: url, location: location, notes: notes))
    }

    /// The raw text that detection reads. Equal text always yields equal links.
    public static func text(url: URL?, location: String?, notes: String?) -> String {
        [url?.absoluteString, location, notes].compactMap { $0 }.joined(separator: "\n")
    }

    public static func detect(inText rawText: String) -> [MeetingLink] {
        let text = decodeHTML(rawText)
        guard !text.isEmpty else { return [] }
        guard let detector = linkDetector else { return [] }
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
        guard let expression = numericEntity else { return result }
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

/// Remembers the links found in event text, so recurring occurrences and unchanged
/// events are scanned once instead of on every refresh.
///
/// Each pass keeps only the entries it used, so memory follows the events in view.
public struct MeetingLinkCache: Sendable {
    private var current: [String: [MeetingLink]] = [:]
    private var previous: [String: [MeetingLink]] = [:]
    public private(set) var detections = 0

    public init() {}

    /// Starts a pass. Entries the previous pass did not use are dropped.
    public mutating func beginPass() {
        previous = current
        current = [:]
    }

    public mutating func links(url: URL?, location: String?, notes: String?) -> [MeetingLink] {
        let text = MeetingLinkDetector.text(url: url, location: location, notes: notes)
        if let links = current[text] {
            return links
        }
        if let links = previous[text] {
            current[text] = links
            return links
        }
        detections += 1
        let links = MeetingLinkDetector.detect(inText: text)
        current[text] = links
        return links
    }
}
