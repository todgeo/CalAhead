import Foundation

struct BuildInformation {
    let info: [String: Any]
    let location: URL
    init(bundle: Bundle = .main) { info = bundle.infoDictionary ?? [:]; location = bundle.bundleURL }
    var channel: String { info["BuildChannel"] as? String ?? "development" }
    var version: String { info["CFBundleShortVersionString"] as? String ?? "development" }
    var build: String { info["CFBundleVersion"] as? String ?? "unpackaged" }
    var revision: String { info["SourceRevision"] as? String ?? "unrecorded" }
    var summary: String {
        // Unpackaged dev builds report "development" as both version and channel; say it once.
        if channel == version {
            return "CalAhead \(version) (\(build))"
        }
        return "CalAhead \(version) (\(build)) · \(channel)"
    }
    var locationCategory: String {
        if location.path.contains("/AppTranslocation/") { return "translocated download" }
        if location.path.hasPrefix("/Volumes/") { return "mounted volume" }
        if location.path.contains("/.build/") { return "build folder" }
        if location.deletingLastPathComponent().lastPathComponent == "Applications" { return "Applications" }
        return "other folder"
    }
    var needsInstallation: Bool { ["mounted volume", "translocated download", "build folder"].contains(locationCategory) }
}
