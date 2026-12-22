import EventKit
import Foundation
import CalAheadCore
import Testing
@testable import CalAhead

@MainActor
struct CalendarPermissionTests {
    @Test func successfulGrantWithStaleStatusAdvancesAndFinishesOnboarding() async throws {
        let name = testDefaultsName("CalAhead.PermissionGrant")
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { removeTestDefaults(defaults, named: name) }
        var requests = 0
        let permissions = EventKitCalendarService(authorizationStatus: { .notDetermined }, requestAccess: { completion in
            requests += 1
            DispatchQueue.global().async { completion(true, nil) }
        })
        let service = PermissionSetupCalendarService(permissions: permissions)
        let state = AppState(settings: AppSettings(defaults: defaults), service: service)
        await state.refresh()
        #expect(state.accessState == .notDetermined)
        state.finishOnboarding()
        #expect(!state.settings.onboardingComplete)
        #expect(!state.settings.remindersEnabled)

        await state.requestCalendarAccess()
        #expect(state.accessState == .fullAccess)
        #expect(state.calendars.map(\.id) == ["work"])
        #expect(state.settings.selectedCalendarIDs == ["work"])
        state.finishOnboarding()
        #expect(state.settings.onboardingComplete)
        let reopened = AppSettings(defaults: defaults)
        #expect(reopened.onboardingComplete)
        #expect(!reopened.remindersEnabled)

        await state.refresh()
        await state.requestCalendarAccess()
        #expect(state.accessState == .fullAccess)
        #expect(requests == 1)
    }

    @Test(arguments: [EKAuthorizationStatus.denied, .restricted, .writeOnly])
    func explicitPermissionLossOverridesEarlierGrant(_ revoked: EKAuthorizationStatus) async {
        var status = EKAuthorizationStatus.notDetermined
        let service = EventKitCalendarService(authorizationStatus: { status }, requestAccess: { $0(true, nil) })
        #expect(await service.requestFullAccess() == .fullAccess)
        #expect(service.currentAccessState() == .fullAccess)

        status = revoked
        #expect(!service.currentAccessState().canReadEvents)
        status = .notDetermined
        #expect(service.currentAccessState() == .notDetermined)
    }

    @Test(arguments: [true, false])
    func permissionReplyCanArriveOnWorkerQueue(_ granted: Bool) async {
        let service = EventKitCalendarService(
            authorizationStatus: { granted ? .fullAccess : .denied },
            requestAccess: { completion in
                DispatchQueue.global().async {
                    #expect(!Thread.isMainThread)
                    completion(granted, nil)
                }
            })
        let result = await service.requestFullAccess()
        MainActor.assertIsolated()
        #expect(result == (granted ? .fullAccess : .denied))
    }

    @Test func permissionErrorOnWorkerQueueIsReportedWithoutCrashing() async {
        let error = NSError(domain: "CalendarPermissionTests", code: 42,
                            userInfo: [NSLocalizedDescriptionKey: "Permission service unavailable"])
        let service = EventKitCalendarService(authorizationStatus: { .notDetermined },
            requestAccess: { completion in
                DispatchQueue.global().async { completion(false, error) }
            })
        #expect(await service.requestFullAccess() == .failed("Permission service unavailable"))
    }
}

@MainActor
private final class PermissionSetupCalendarService: CalendarService {
    let permissions: EventKitCalendarService
    init(permissions: EventKitCalendarService) { self.permissions = permissions }
    func currentAccessState() -> CalendarAccessState { permissions.currentAccessState() }
    func requestFullAccess() async -> CalendarAccessState { await permissions.requestFullAccess() }
    func calendars() async -> [CalendarInfo] { [.init(id: "work", title: "Work", colorHex: "#0088FF")] }
    func events(from: Date, to: Date, selectedCalendarIDs: Set<String>) async -> [AppEvent] { [] }
    func openCalendar(for event: AppEvent?) {}
    func openCalendarPrivacySettings() {}
}
