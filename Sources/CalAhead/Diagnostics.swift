import AppKit

@MainActor
enum Diagnostics {
    static func export(state: AppState) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "CalAhead-diagnostics.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Allowlist fields only. Never serialize event details or calendar identifiers.
        let text = """
        CalAhead diagnostics
        Version: \(BuildInformation().version)
        Build: \(BuildInformation().build)
        Channel: \(BuildInformation().channel)
        Source revision: \(BuildInformation().revision)
        App location: \(BuildInformation().locationCategory)
        Launch at login: \(LoginItemController.shared.statusMessage)
        macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        Calendar access: \(state.accessState.canReadEvents ? "allowed" : "unavailable")
        Calendar count: \(state.calendars.count)
        Event count: \(state.events.count)
        Reminders enabled: \(state.settings.remindersEnabled)
        Prominent reminders: \(state.settings.prominentReminders)
        Privacy mode: \(state.settings.privacyMode)
        """
        do { try text.write(to: url, atomically: true, encoding: .utf8) }
        catch { state.message = "Could not save diagnostics. Choose another folder." }
    }
}
