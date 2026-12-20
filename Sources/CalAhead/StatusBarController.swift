import AppKit
import Combine
import CalAheadCore
import SwiftUI
import KeyboardShortcuts

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private enum MenuBarMetrics {
        static let titleHorizontalPadding: CGFloat = 24
        static let imageTitleSpacing: CGFloat = 6
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let appState: AppState
    private var settingsWindow: SettingsWindowController?
    private var cancellables = Set<AnyCancellable>()
    private var sizing = StatusItemSizing()
    private var layoutTask: Task<Void, Never>?
    private var lastVisibleRightEdge: CGFloat?
    private var supportsWindowLayout: Bool {
        // macOS 27 hosts the real item in MenuBarAgent. The local button window
        // can remain visible with proxy coordinates even when the item overflows.
        if #available(macOS 27, *) { return false }
        return true
    }

    override init() {
        appState = AppState()
        super.init()

        configureStatusItem()
        observeMenuBarLayout()
        configurePopover()
        bindState()
        appState.configureReminders()
        appState.showSettings = { [weak self] in self?.showSettingsFromMenu() }
        appState.revealPopover = { [weak self] in self?.presentPopover(preserveSelection: true) }
        KeyboardShortcuts.onKeyUp(for: .openCalendar) { [weak self] in self?.togglePopover() }
        KeyboardShortcuts.onKeyUp(for: .joinMeeting) { [weak self] in
            guard let self, let event = self.appState.displayedMeeting else { return }
            self.appState.join(event)
        }

        if ProcessInfo.processInfo.arguments.contains("--demo") { appState.isDemo = true }
        Task {
            await appState.start()
            if ProcessInfo.processInfo.arguments.contains("--settings") {
                showSettingsFromMenu()
            }
        }
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else {
            return
        }

        button.image = Self.menuBarColumnImage()
        button.imagePosition = .imageLeading
        button.font = .systemFont(ofSize: 13, weight: .semibold)
        button.cell?.lineBreakMode = .byTruncatingTail
        button.target = self
        button.action = #selector(handleStatusButtonClick)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        applyStatusTitle("Calendar")
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.delegate = self
        popover.contentSize = NSSize(width: PopoverLayout.width, height: PopoverLayout.height)
        popover.contentViewController = NSHostingController(rootView: PopoverRootView(state: appState))
    }

    private func bindState() {
        appState.$statusTitle
            .receive(on: DispatchQueue.main)
            .sink { [weak self] title in
                self?.applyStatusTitle(title)
            }
            .store(in: &cancellables)

        appState.settings.$menuBarWidth
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.sizing.reset()
                self.applyStatusTitle(self.appState.statusTitle)
            }.store(in: &cancellables)
    }

    private func applyStatusTitle(_ title: String) {
        guard let button = statusItem.button else {
            return
        }

        let font = button.font ?? .systemFont(ofSize: 13, weight: .semibold)
        let limit = sizing.lengthLimit(availableLength: availableStatusItemLength(),
            preferredWidth: appState.settings.menuBarWidth)
        let available = limit - MenuBarMetrics.titleHorizontalPadding
            - (button.image?.size.width ?? 0) - MenuBarMetrics.imageTitleSpacing
        let preservingCountdown = appState.settings.titleStyle == .eventAndCountdown
        let candidate = sizing.title(title, preservingCountdown: preservingCountdown)
        let fitted = StatusTitleFitting.fit(candidate, preservingCountdown: preservingCountdown,
            maximumWidth: available) { ($0 as NSString).size(withAttributes: [.font: font]).width }
        if button.title != fitted { button.title = fitted }
        button.toolTip = appState.statusTooltip
        button.setAccessibilityLabel(appState.statusTooltip)
        let length = fitted.isEmpty ? NSStatusBar.system.thickness
            : min(Self.statusItemLength(for: fitted, button: button), limit)
        if statusItem.length != length { statusItem.length = length }
        scheduleLayoutCheck()
    }

    private static func statusItemLength(for title: String, button: NSStatusBarButton) -> CGFloat {
        let font = button.font ?? .systemFont(ofSize: 13, weight: .semibold)
        let titleWidth = (title as NSString).size(withAttributes: [.font: font]).width
        let imageWidth = button.image?.size.width ?? 0
        let spacing = imageWidth > 0 && !title.isEmpty ? MenuBarMetrics.imageTitleSpacing : 0
        let preferredLength = ceil(titleWidth + imageWidth + spacing + MenuBarMetrics.titleHorizontalPadding)

        return preferredLength
    }

    /// The right edge stays anchored when our title shrinks. On notched screens
    /// it gives a useful boundary budget, without inspecting other apps' items.
    private func availableStatusItemLength() -> Double? {
        guard supportsWindowLayout else { return nil }
        guard let button = statusItem.button, let window = button.window,
              window.occlusionState.contains(.visible), let screen = window.screen,
              let rightArea = screen.auxiliaryTopRightArea else { return nil }
        // Status-item windows include shadow margins. Use the actual button
        // edge so those margins do not consume the clearance at the notch.
        let buttonFrame = window.convertToScreen(button.convert(button.bounds, to: nil))
        return StatusItemSizing.availableLength(itemRightEdge: buttonFrame.maxX,
            areaMinX: rightArea.minX, areaMaxX: rightArea.maxX)
    }

    private func observeMenuBarLayout() {
        guard supportsWindowLayout else { return }
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification,
                     NSWindow.didChangeScreenNotification, NSWindow.didChangeOcclusionStateNotification] {
            NotificationCenter.default.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] notification in
                    guard let self, let window = notification.object as? NSWindow,
                          window === self.statusItem.button?.window else { return }
                    if name == NSWindow.didChangeScreenNotification {
                        self.sizing.reset()
                        self.lastVisibleRightEdge = nil
                    }
                    self.scheduleLayoutCheck()
                }.store(in: &cancellables)
        }
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification),
                   NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.sizing.reset()
                self.lastVisibleRightEdge = nil
                self.applyStatusTitle(self.appState.statusTitle)
            }.store(in: &cancellables)
    }

    private func scheduleLayoutCheck() {
        guard supportsWindowLayout else { return }
        layoutTask?.cancel()
        layoutTask = Task { [weak self] in
            // Let AppKit settle its layout before checking, including at launch.
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            self?.checkMenuBarLayout()
        }
    }

    private func checkMenuBarLayout() {
        guard let window = statusItem.button?.window, statusItem.isVisible else { return }
        if !window.occlusionState.contains(.visible) {
            if sizing.reduceForOcclusion(menuBarVisible: NSMenu.menuBarVisible()) {
                applyStatusTitle(appState.statusTitle)
            }
            return
        }

        let rightEdge = window.frame.maxX
        if let previous = lastVisibleRightEdge, rightEdge > previous + 12 {
            sizing.reset()
        }
        lastVisibleRightEdge = rightEdge
        // Stay at the successful fallback until external layout changes. This
        // prevents a hide/show loop when visibility returns after shortening.
        let oldTitle = statusItem.button?.title
        let oldLength = statusItem.length
        applyStatusTitle(appState.statusTitle)
        if oldTitle == statusItem.button?.title && oldLength == statusItem.length {
            layoutTask?.cancel()
            layoutTask = nil
        }
    }

    @objc private func handleStatusButtonClick() {
        let event = NSApp.currentEvent

        if event?.type == .rightMouseDown || event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showStatusMenu()
            return
        }

        togglePopover()
    }

    private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            presentPopover()
        }
    }

    private func presentPopover(preserveSelection: Bool = false) {
        guard let button = statusItem.button else {
            return
        }

        if popover.isShown {
            popover.performClose(nil)
        }

        if !preserveSelection { appState.selectedEvent = nil }

        Task {
            await appState.prepareForPresentation()
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showStatusMenu() {
        guard let button = statusItem.button else {
            return
        }

        if popover.isShown {
            popover.performClose(nil)
        }

        let menu = NSMenu()
        menu.addItem(menuItem(title: "Calendar", action: #selector(showCalendarFromMenu)))
        menu.addItem(menuItem(title: "Settings…", action: #selector(showSettingsFromMenu), key: ","))
        menu.addItem(.separator())
        menu.addItem(menuItem(title: "Quit CalAhead", action: #selector(quitApp), key: "q"))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    private func menuItem(title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private static func menuBarColumnImage() -> NSImage {
        let size = NSSize(width: 10, height: 18)
        let image = NSImage(size: size)

        image.lockFocus()
        NSColor.labelColor.setFill()
        let rect = NSRect(x: 2, y: 2, width: 4, height: 14)
        NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
        image.unlockFocus()

        image.isTemplate = true
        return image
    }

    @objc private func showCalendarFromMenu() {
        presentPopover()
    }

    @objc private func showSettingsFromMenu() {
        popover.performClose(nil)
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(state: appState)
        }
        settingsWindow?.show()
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quitApp() {
        appState.reminders?.cancelAll()
        NSApp.terminate(nil)
    }
}

extension KeyboardShortcuts.Name {
    static let openCalendar = Self("openCalendar")
    static let joinMeeting = Self("joinMeeting")
}
