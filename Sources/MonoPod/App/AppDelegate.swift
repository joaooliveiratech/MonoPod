import AppKit
import SwiftUI
import Foundation
import Combine

public enum AppIconPreference: String, CaseIterable, Identifiable, Sendable {
    case automatic = "auto"
    case dark = "dark"
    case light = "light"

    public var id: String { rawValue }

    @MainActor
    public func displayName(loc: LocalizationManager) -> String {
        switch self {
        case .automatic:
            return loc.language == .portuguese ? "Automático (Sistema)" : "Automatic (System)"
        case .dark:
            return loc.language == .portuguese ? "Modo Escuro (Space Black)" : "Dark Mode (Space Black)"
        case .light:
            return loc.language == .portuguese ? "Modo Claro (Classic Silver)" : "Light Mode (Classic Silver)"
        }
    }
}

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    public static var shared: AppDelegate?

    private var appearanceObserver: AnyCancellable?
    private var deviceObserver: AnyCancellable?
    private let prefKey = "monopod_app_icon_preference"
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()

    @Published public var iconPreference: AppIconPreference {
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

        deviceObserver = AppState.shared.detector.$selectedDevice
            .receive(on: DispatchQueue.main)
            .sink { [weak self] device in
                self?.updateStatusItemIcon(hasDevice: device != nil)
            }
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

    private func updateStatusItemIcon(hasDevice: Bool) {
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

        let resName = isDark ? "AppIcon-Dark" : "AppIcon-Light"

        // 1. Try AppIcon-Dark.png / AppIcon-Light.png
        if let url = Bundle.main.url(forResource: resName, withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = img
            return
        }

        if let resourcePath = Bundle.main.resourcePath {
            let directURL = URL(fileURLWithPath: resourcePath).appendingPathComponent("\(resName).png")
            if let img = NSImage(contentsOf: directURL) {
                NSApp.applicationIconImage = img
                return
            }
        }

        // 2. Fallback to logo.png / logo-light.png
        let logoName = isDark ? "logo" : "logo-light"
        if let url = Bundle.main.url(forResource: logoName, withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = img
            return
        }
        if let resourcePath = Bundle.main.resourcePath {
            let directURL = URL(fileURLWithPath: resourcePath).appendingPathComponent("\(logoName).png")
            if let img = NSImage(contentsOf: directURL) {
                NSApp.applicationIconImage = img
                return
            }
        }

        // 3. Fallback to AppIcon.icns
        if let icnsURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let img = NSImage(contentsOf: icnsURL) {
            NSApp.applicationIconImage = img
            return
        }
    }
}
