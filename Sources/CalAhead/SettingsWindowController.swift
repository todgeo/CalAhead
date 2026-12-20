import AppKit
import SwiftUI

/// A standard Mac settings window: toolbar tabs, titled after the selected tab,
/// resizing to fit each pane like Calendar's own Settings.
@MainActor
final class SettingsWindowController: NSWindowController {
    private let tabs = SettingsTabViewController()

    init(state: AppState, loginItem: LoginItemController = .shared) {
        tabs.tabStyle = .toolbar
        for pane in SettingsPane.allCases {
            let view = SettingsPaneView(pane: pane, state: state, loginItem: loginItem)
            let host = NSHostingController(rootView: view)
            host.sizingOptions = [.preferredContentSize]
            let item = NSTabViewItem(viewController: host)
            item.label = pane.title
            item.identifier = pane.rawValue
            item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: item.label)
            tabs.addTabViewItem(item)
        }

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        super.init(window: window)
        tabs.selectedTabViewItemIndex = 0
        tabs.fitWindowToSelection(animated: false)
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ pane: SettingsPane? = nil) {
        if let pane, let index = SettingsPane.allCases.firstIndex(of: pane) {
            tabs.selectedTabViewItemIndex = index
        }
        tabs.fitWindowToSelection(animated: false)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

final class SettingsTabViewController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        fitWindowToSelection(animated: view.window?.isVisible == true)
    }

    /// A pane grows or shrinks when rows appear, such as the notification-settings row.
    override func preferredContentSizeDidChange(for viewController: NSViewController) {
        super.preferredContentSizeDidChange(for: viewController)
        guard viewController === tabViewItems[safe: selectedTabViewItemIndex]?.viewController else { return }
        fitWindowToSelection(animated: view.window?.isVisible == true)
    }

    /// Resizes the window to the selected pane, keeping its top edge in place.
    func fitWindowToSelection(animated: Bool) {
        guard let window = view.window,
              let item = tabViewItems[safe: selectedTabViewItemIndex],
              let controller = item.viewController else { return }
        window.title = item.label
        let size = Self.contentSize(of: controller)
        guard size.width > 0, size.height > 0 else { return }
        let contentRect = window.contentRect(forFrameRect: window.frame)
        var frame = window.frameRect(forContentRect: NSRect(x: contentRect.minX, y: contentRect.maxY - size.height,
                                                            width: size.width, height: size.height))
        // Stay on the current display, keeping the title bar reachable.
        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
            frame.size.height = min(frame.height, visible.height)
            frame.origin.y = max(visible.minY, min(frame.origin.y, visible.maxY - frame.height))
            frame.origin.x = max(visible.minX, min(frame.origin.x, visible.maxX - frame.width))
        }
        window.setFrame(frame, display: true, animate: animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
}

extension SettingsTabViewController {
    /// The pane's own size: each pane fixes its width, and short panes fit their content's height.
    static func contentSize(of controller: NSViewController) -> NSSize {
        controller.view.layoutSubtreeIfNeeded()
        let fitting = controller.view.fittingSize
        return NSSize(width: ceil(fitting.width), height: ceil(fitting.height))
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
