import AppKit
import SwiftUI
import Combine
import Observation

public enum AppIconPreference: String, CaseIterable, Identifiable, Sendable {
    case automatic = "auto"
    case dark = "dark"
    case light = "light"

    public var id: String { rawValue }

    @MainActor
    public func displayName(loc: LocalizationManager) -> String {
        switch self {
        case .automatic:
            return loc.english("Automatic (System)", portuguese: "Automático (Sistema)")
        case .dark:
            return loc.english("Dark Mode (Space Black)", portuguese: "Modo Escuro (Space Black)")
        case .light:
            return loc.english("Light Mode (Classic Silver)", portuguese: "Modo Claro (Classic Silver)")
        }
    }
}

@MainActor
@Observable
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public static var shared: AppDelegate?

    @ObservationIgnored private var appearanceObserver: AnyCancellable?
    private let prefKey = "monopod_app_icon_preference"
    @ObservationIgnored private var statusItem: NSStatusItem?
    private let popover = NSPopover()

    public var iconPreference: AppIconPreference {
        didSet {
            UserDefaults.standard.set(iconPreference.rawValue, forKey: prefKey)
            updateDockIcon()
        }
    }

    override public init() {
        let saved = UserDefaults.standard.string(forKey: prefKey) ?? AppIconPreference.automatic.rawValue
        self.iconPreference = AppIconPreference(rawValue: saved) ?? .automatic
        super.init()
        AppDelegate.shared = self
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        appearanceObserver = NSApp.publisher(for: \.effectiveAppearance)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateDockIcon()
            }

        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.updateDockIcon()
            }
        }

        updateDockIcon()
        setupMenuBarStatusItem()
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    private func setupMenuBarStatusItem() {
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: MonoPodMenuBarCompanionView(appState: AppState.shared)
        )

        updateMenuBarIconVisibility(AppState.shared.showMenuBarIcon)
    }

    public func updateMenuBarIconVisibility(_ visible: Bool) {
        if visible {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                if let button = item.button {
                    button.target = self
                    button.action = #selector(toggleMenuBarPopover(_:))
                    button.toolTip = "MonoPod"
                }
                statusItem = item
            }
            statusItem?.isVisible = true
            updateStatusItemIcon(hasDevice: AppState.shared.detector.selectedDevice != nil)
        } else {
            if popover.isShown {
                popover.performClose(nil)
            }
            if let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
            }
        }
    }

    func updateStatusItemIcon(hasDevice: Bool) {
        guard let button = statusItem?.button else { return }
        let symbolName = hasDevice ? "ipodshuffle.gen4" : "ipod"
        let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "MonoPod")
            ?? NSImage(systemSymbolName: "ipod", accessibilityDescription: "MonoPod")
        img?.isTemplate = true
        button.image = img
    }

    @objc private func toggleMenuBarPopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    public func updateDockIcon() {
        let isDark: Bool
        switch iconPreference {
        case .dark:
            isDark = true
        case .light:
            isDark = false
        case .automatic:
            let appName = NSApp.effectiveAppearance.name.rawValue.lowercased()
            isDark = appName.contains("dark")
        }

        let candidates = [
            (isDark ? "AppIcon-Dark" : "AppIcon-Light", "png"),
            (isDark ? "logo" : "logo-light", "png"),
            ("AppIcon", "icns")
        ]
        for (name, fileExtension) in candidates {
            if let url = Bundle.main.url(forResource: name, withExtension: fileExtension),
               let icon = NSImage(contentsOf: url) {
                NSApp.applicationIconImage = icon
                return
            }
        }
    }
}
