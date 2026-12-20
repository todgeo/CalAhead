import Foundation
import ServiceManagement
import Testing
@testable import CalAhead

@MainActor
struct LoginItemControllerTests {
    private func defaults() -> (UserDefaults, String) {
        let name = "CalAhead.LoginTests.\(UUID())"
        return (UserDefaults(suiteName: name)!, name)
    }

    @Test func startupRequiresExplicitChoiceAndOffChoiceSurvivesRestart() {
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let service = FakeLoginItemService()
        let controller = LoginItemController(defaults: defaults, service: service)
        controller.configureAtStartup()
        #expect(!controller.isEnabled && service.registrations == 0)
        controller.setEnabled(true)
        #expect(controller.isEnabled && service.registrations == 1)
        controller.configureAtStartup()
        #expect(service.registrations == 1)
        controller.setEnabled(false)
        #expect(!controller.isEnabled && service.unregistrations == 1)
        let restarted = LoginItemController(defaults: defaults, service: service)
        restarted.configureAtStartup()
        #expect(!restarted.isEnabled && service.registrations == 1)
    }

    @Test func disablingInSystemSettingsIsRespectedOnRestart() {
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let service = FakeLoginItemService()
        service.status = .enabled
        LoginItemController(defaults: defaults, service: service).configureAtStartup()
        service.status = .notRegistered
        let restarted = LoginItemController(defaults: defaults, service: service)
        restarted.configureAtStartup()
        #expect(!restarted.isEnabled && service.registrations == 0)
    }

    @Test func pendingApprovalIsDistinctAndRefreshReflectsSystemChange() {
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let service = FakeLoginItemService()
        service.status = .requiresApproval
        let controller = LoginItemController(defaults: defaults, service: service)
        controller.configureAtStartup()
        #expect(!controller.isEnabled && controller.needsApproval)
        #expect(controller.statusMessage.contains("Awaiting approval"))
        #expect(service.registrations == 0)
        service.status = .enabled
        controller.refresh()
        #expect(controller.isEnabled && !controller.needsApproval)
        service.status = .notRegistered
        controller.refresh()
        #expect(!controller.isEnabled && controller.statusMessage.contains("Turn on"))
    }

    @Test func failedRegistrationCanBeRetriedWithoutAutomaticRepeatedAttempts() {
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let service = FakeLoginItemService()
        service.failRegistration = true
        let controller = LoginItemController(defaults: defaults, service: service)
        controller.configureAtStartup()
        controller.setEnabled(true)
        #expect(!controller.isEnabled && controller.errorMessage != nil)
        controller.configureAtStartup()
        #expect(service.registrations == 1)
        service.failRegistration = false
        controller.setEnabled(true)
        #expect(controller.isEnabled && controller.errorMessage == nil)
    }

    @Test func failedUnregistrationKeepsActualEnabledState() {
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let service = FakeLoginItemService()
        service.status = .enabled
        service.failUnregistration = true
        let controller = LoginItemController(defaults: defaults, service: service)
        controller.setEnabled(false)
        #expect(controller.isEnabled && controller.errorMessage != nil)
    }
}

@MainActor
private final class FakeLoginItemService: LoginItemService {
    var status: SMAppService.Status = .notRegistered
    var registrations = 0
    var unregistrations = 0
    var failRegistration = false
    var failUnregistration = false

    func register() throws {
        registrations += 1
        if failRegistration { throw Failure.unavailable }
        status = .enabled
    }

    func unregister() throws {
        unregistrations += 1
        if failUnregistration { throw Failure.unavailable }
        status = .notRegistered
    }

    func openSettings() {}
    private enum Failure: Error { case unavailable }
}
