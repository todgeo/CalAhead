import AppKit
import Foundation

@MainActor
final class LaunchResult {
    var completed = false
    var succeeded = false
}

let identifier = "io.github.todgeo.CalAhead.dev"
let arguments = CommandLine.arguments
if arguments.count < 2 { exit(2) }
if arguments[1] == "stop" {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
    apps.forEach { _ = $0.terminate() }
    let deadline = Date().addingTimeInterval(10)
    while apps.contains(where: { !$0.isTerminated }) && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    if apps.contains(where: { !$0.isTerminated }) { fputs("Development app did not quit; installation was stopped.\n", stderr); exit(1) }
} else if arguments[1] == "launch", arguments.count >= 3 {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.arguments = Array(arguments.dropFirst(3))
    let result = LaunchResult()
    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: arguments[2]), configuration: configuration) { app, error in
        let succeeded = app != nil && error == nil
        Task { @MainActor in result.succeeded = succeeded; result.completed = true }
    }
    let deadline = Date().addingTimeInterval(10)
    while !result.completed && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
    if !result.succeeded { exit(1) }
} else if arguments[1] == "status" {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
    for app in apps {
        guard let url = app.bundleURL, let bundle = Bundle(url: url) else { continue }
        let object: [String: Any] = ["path": url.path, "pid": app.processIdentifier,
            "version": bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "unknown",
            "build": bundle.object(forInfoDictionaryKey: "CFBundleVersion") ?? "unknown"]
        print(String(data: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), encoding: .utf8)!)
    }
} else { exit(2) }
