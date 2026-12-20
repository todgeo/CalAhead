import Combine
import Foundation
import ServiceManagement

@MainActor
protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
    func openSettings()
}

@MainActor
private struct SystemLoginItemService: LoginItemService {
    var status: SMAppService.Status { SMAppService.mainApp.status }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}

@MainActor
final class LoginItemController: ObservableObject {
    static let shared = LoginItemController()

    @Published private(set) var isEnabled = false
    @Published private(set) var needsApproval = false
    @Published private(set) var errorMessage: String?

    private let defaults: UserDefaults
    private let service: any LoginItemService
    private static let configuredKey = "hasConfiguredLaunchAtLogin"

    init(defaults: UserDefaults = .standard, service: any LoginItemService = SystemLoginItemService()) {
        self.defaults = defaults
        self.service = service
        refresh()
    }

    func configureAtStartup() {
        refresh()
        // Keep the existing default, but never undo a later app or System Settings choice.
        guard !defaults.bool(forKey: Self.configuredKey) else { return }
        defaults.set(true, forKey: Self.configuredKey)
        // New installations choose explicitly during onboarding. Existing registrations are preserved.
    }

    func refresh() {
        let status = service.status
        isEnabled = status == .enabled
        needsApproval = status == .requiresApproval
    }

    func setEnabled(_ enabled: Bool) {
        defaults.set(true, forKey: Self.configuredKey)
        do {
            if enabled { try service.register() }
            else { try service.unregister() }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }

    var statusMessage: String {
        if needsApproval { return "Awaiting approval in System Settings." }
        return isEnabled ? "CalAhead opens when you log in." : "Turn on to open CalAhead when you log in."
    }

    func openSettings() { service.openSettings() }
}
