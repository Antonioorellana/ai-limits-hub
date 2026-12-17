import AppKit
import SwiftUI
import Combine

final class FloatingHUDPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var viewModel: HubViewModel!
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var hudPanel: FloatingHUDPanel!
    private var hudHostingController: NSHostingController<FloatingHUDRootView>!
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var lastOptionTapTime: Date = .distantPast
    private var wasOptionDown: Bool = false
    private var isProgrammaticFrameChange: Bool = false

    private let originXKey = "AILimitsHub.hudOriginX"
    private let originYKey = "AILimitsHub.hudOriginY"
    private let hasSavedOriginKey = "AILimitsHub.hasSavedOrigin"

    func applicationDidFinishLaunching(_ notification: Notification) {
        viewModel = HubViewModel()

        setupStatusBarItem()
        setupFloatingHUDPanel()
        setupGhostModeEscapeMonitors()
        bindViewModel()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showAndUnlockHUD()
        return true
    }

    @objc private func showAndUnlockHUD() {
        viewModel.isGhostClickThrough = false
        viewModel.isHUDVisible = true
        syncHUDSizeAndKeepOnScreen()
        applyHUDWindowFlags()
    }

    @objc private func resetPositionAndShowHUD() {
        UserDefaults.standard.removeObject(forKey: hasSavedOriginKey)
        viewModel.isGhostClickThrough = false
        viewModel.isHUDVisible = true
        syncHUDSizeAndKeepOnScreen()
        snapHUD(to: .topRight)
        applyHUDWindowFlags()
    }

    private func setupGhostModeEscapeMonitors() {
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(unlockGhostAction),
            name: Notification.Name("com.local.ailimitshub.unlockGhost"),
            object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(showAndUnlockHUD),
            name: Notification.Name("com.local.ailimitshub.showHUD"),
            object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(resetPositionAndShowHUD),
            name: Notification.Name("com.local.ailimitshub.resetHUD"),
            object: nil
        )

        let handler: (NSEvent) -> Void = { [weak self] event in
            let flags = event.modifierFlags
            Task { @MainActor [weak self] in
                self?.handleModifierFlagsChanged(flags)
            }
        }
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: handler)
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            handler(event)
            return event
        }
    }

    private func handleModifierFlagsChanged(_ flags: NSEvent.ModifierFlags) {
        let relevant = flags.intersection([.option, .command, .control, .shift])
        let isOptionHeld = flags.contains(.option)

        if viewModel.isGhostClickThrough {
            hudPanel?.ignoresMouseEvents = !isOptionHeld
        }

        if relevant == .option && !wasOptionDown {
            let now = Date()
            if now.timeIntervalSince(lastOptionTapTime) < 0.45 {
                if viewModel.isGhostClickThrough {
                    viewModel.isGhostClickThrough = false
                }
                lastOptionTapTime = .distantPast
            } else {
                lastOptionTapTime = now
            }
        }
        wasOptionDown = isOptionHeld
    }

    // MARK: - Menu Bar Setup

    private func setupStatusBarItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        let popContent = MenuBarPopoverView(vm: viewModel) { [weak self] in
            self?.popover.performClose(nil)
        }
        popover.contentViewController = NSHostingController(rootView: popContent)

        if let button = statusItem.button {
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(handleStatusBarClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        updateStatusBarAppearance()
    }

    @objc private func handleStatusBarClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp {
            let menu = NSMenu()
            let toggleTitle = viewModel.isHUDVisible ? "Ocultar HUD Flotante" : "Mostrar HUD Flotante"
            menu.addItem(withTitle: toggleTitle, action: #selector(toggleHUDMenuAction), keyEquivalent: "h")
            menu.addItem(withTitle: "Centrar arriba a la derecha", action: #selector(resetPositionAndShowHUD), keyEquivalent: "0")
            if viewModel.isGhostClickThrough {
                menu.addItem(withTitle: "Desbloquear Modo Fantasma", action: #selector(unlockGhostAction), keyEquivalent: "u")
            }
            menu.addItem(NSMenuItem.separator())
            menu.addItem(withTitle: "Refrescar uso ahora", action: #selector(refreshMenuAction), keyEquivalent: "r")
            menu.addItem(withTitle: "Configuración...", action: #selector(openSettingsMenuAction), keyEquivalent: ",")
            menu.addItem(NSMenuItem.separator())
            menu.addItem(withTitle: "Salir de AI Limits Hub", action: #selector(quitMenuAction), keyEquivalent: "q")
            for item in menu.items { item.target = self }
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
            return
        }

        if popover.isShown {
            popover.performClose(sender)
        } else if let button = statusItem.button {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
        }
    }

    @objc private func toggleHUDMenuAction() {
        viewModel.isHUDVisible.toggle()
    }

    @objc private func unlockGhostAction() {
        viewModel.isGhostClickThrough = false
    }

    @objc private func refreshMenuAction() {
        viewModel.refreshNow()
    }

    @objc private func openSettingsMenuAction() {
        openSettingsWindow()
    }

    @objc private func quitMenuAction() {
        NSApplication.shared.terminate(nil)
    }

    private func updateStatusBarAppearance() {
        guard let button = statusItem?.button else { return }
        let health = viewModel.highestAlertSnapshot?.healthLevel ?? .calm

        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        let symbolName: String
        switch health {
        case .calm: symbolName = "gauge.with.dots.needle.33percent"
        case .moderate: symbolName = "gauge.with.dots.needle.67percent"
        case .critical: symbolName = "exclamationmark.triangle.fill"
        }

        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "AI Limits Hub")?.withSymbolConfiguration(symbolConfig) {
            img.isTemplate = (health == .calm)
            if health != .calm {
                let tint: NSColor = (health == .critical) ? .systemRed : .systemOrange
                let tintedConfig = NSImage.SymbolConfiguration(paletteColors: [tint])
                button.image = img.withSymbolConfiguration(tintedConfig) ?? img
            } else {
                button.image = img
            }
        }

        let summary = viewModel.menuBarSummaryText
        if summary.isEmpty {
            button.title = ""
            button.imagePosition = .imageOnly
        } else {
            button.imagePosition = .imageLeading
            let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
            button.attributedTitle = NSAttributedString(
                string: " \(summary)",
                attributes: [.font: font]
            )
        }
    }

    // MARK: - Floating Desktop HUD Panel Setup

    private func setupFloatingHUDPanel() {
        let rootView = FloatingHUDRootView(vm: viewModel)
        hudHostingController = NSHostingController(rootView: rootView)
        hudHostingController.sizingOptions = [.intrinsicContentSize]

        let measured = hudHostingController.sizeThatFits(in: NSSize(width: 1200, height: 2400))
        let startSize = NSSize(
            width: max(measured.width, 368),
            height: max(measured.height, 260)
        )

        hudPanel = FloatingHUDPanel(
            contentRect: NSRect(origin: .zero, size: startSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        hudPanel.contentViewController = hudHostingController
        hudPanel.isFloatingPanel = true
        hudPanel.isOpaque = false
        hudPanel.backgroundColor = .clear
        hudPanel.hasShadow = true
        hudPanel.hidesOnDeactivate = false
        hudPanel.isMovableByWindowBackground = true
        hudPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        restoreOrSnapInitialOrigin()
        applyHUDWindowFlags()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(hudWindowDidMove(_:)),
            name: NSWindow.didMoveNotification,
            object: hudPanel
        )
    }

    @objc private func hudWindowDidMove(_ notification: Notification) {
        guard !isProgrammaticFrameChange else { return }
        let origin = hudPanel.frame.origin
        UserDefaults.standard.set(Double(origin.x), forKey: originXKey)
        UserDefaults.standard.set(Double(origin.y), forKey: originYKey)
        UserDefaults.standard.set(true, forKey: hasSavedOriginKey)
    }

    private func restoreOrSnapInitialOrigin() {
        let ideal = measuredIdealHUDSize()
        if UserDefaults.standard.bool(forKey: hasSavedOriginKey),
           let screen = NSScreen.main ?? NSScreen.screens.first {
            let vis = screen.visibleFrame
            var x = CGFloat(UserDefaults.standard.double(forKey: originXKey))
            var y = CGFloat(UserDefaults.standard.double(forKey: originYKey))
            x = min(max(x, vis.minX + 12), vis.maxX - ideal.width - 12)
            y = min(max(y, vis.minY + 12), vis.maxY - ideal.height - 12)
            isProgrammaticFrameChange = true
            hudPanel.setFrame(NSRect(x: x, y: y, width: ideal.width, height: ideal.height), display: true)
            isProgrammaticFrameChange = false
            return
        }
        snapHUD(to: .topRight)
    }

    private func measuredIdealHUDSize() -> NSSize {
        guard let controller = hudHostingController else {
            return NSSize(width: 368, height: 420)
        }
        // Refresh rootView reference so NSHostingController evaluates latest @ObservedObject state
        controller.rootView = FloatingHUDRootView(vm: viewModel)
        let ideal = controller.sizeThatFits(in: NSSize(width: 1400, height: 3000))
        return NSSize(
            width: ceil(max(ideal.width, 180)),
            height: ceil(max(ideal.height, 44))
        )
    }

    private func snapHUD(to corner: HUDCorner) {
        guard let screen = hudPanel?.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let vis = screen.visibleFrame
        let size = measuredIdealHUDSize()
        let margin: CGFloat = 16

        let newOrigin: NSPoint
        switch corner {
        case .topRight:
            newOrigin = NSPoint(x: vis.maxX - size.width - margin, y: vis.maxY - size.height - margin)
        case .topLeft:
            newOrigin = NSPoint(x: vis.minX + margin, y: vis.maxY - size.height - margin)
        case .bottomRight:
            newOrigin = NSPoint(x: vis.maxX - size.width - margin, y: vis.minY + margin)
        case .bottomLeft:
            newOrigin = NSPoint(x: vis.minX + margin, y: vis.minY + margin)
        }

        isProgrammaticFrameChange = true
        hudPanel.setFrame(NSRect(origin: newOrigin, size: size), display: true)
        isProgrammaticFrameChange = false

        UserDefaults.standard.set(Double(newOrigin.x), forKey: originXKey)
        UserDefaults.standard.set(Double(newOrigin.y), forKey: originYKey)
        UserDefaults.standard.set(true, forKey: hasSavedOriginKey)
    }

    private func syncHUDSizeAndKeepOnScreen() {
        // Never resize while the user is actively pressing or dragging the mouse
        guard NSEvent.pressedMouseButtons == 0 else { return }
        guard let hudPanel = hudPanel else { return }

        let ideal = measuredIdealHUDSize()
        let oldFrame = hudPanel.frame
        let screen = hudPanel.screen ?? NSScreen.main ?? NSScreen.screens.first

        var newX = oldFrame.origin.x
        var newY = oldFrame.maxY - ideal.height // Keep top edge anchored so cards expand downward

        if let vis = screen?.visibleFrame {
            if oldFrame.midX > vis.midX {
                newX = oldFrame.maxX - ideal.width
            }
            newX = min(max(newX, vis.minX + 10), max(vis.minX + 10, vis.maxX - ideal.width - 10))
            newY = min(max(newY, vis.minY + 10), max(vis.minY + 10, vis.maxY - ideal.height - 10))
        }

        let targetFrame = NSRect(x: round(newX), y: round(newY), width: ideal.width, height: ideal.height)
        if abs(oldFrame.origin.x - targetFrame.origin.x) < 1,
           abs(oldFrame.origin.y - targetFrame.origin.y) < 1,
           abs(oldFrame.width - targetFrame.width) < 1,
           abs(oldFrame.height - targetFrame.height) < 1 {
            return
        }

        isProgrammaticFrameChange = true
        hudPanel.setFrame(targetFrame, display: true, animate: false)
        hudPanel.invalidateShadow()
        isProgrammaticFrameChange = false
    }

    private func applyHUDWindowFlags() {
        guard let hudPanel = hudPanel else { return }
        hudPanel.level = viewModel.alwaysOnTop ? .floating : .normal
        hudPanel.ignoresMouseEvents = viewModel.isGhostClickThrough

        if viewModel.isHUDVisible {
            syncHUDSizeAndKeepOnScreen()
            hudPanel.orderFrontRegardless()
        } else {
            hudPanel.orderOut(nil)
        }
    }

    // MARK: - Settings Window

    private func openSettingsWindow() {
        if let win = settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            win.makeKeyAndOrderFront(nil)
            return
        }

        let settingsView = SettingsWindowView(vm: viewModel)
        let hosting = NSHostingController(rootView: settingsView)
        let win = NSWindow(contentViewController: hosting)
        win.title = "AI Limits Hub — Configuración"
        win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        win.setContentSize(NSSize(width: 680, height: 600))
        win.center()
        win.isReleasedWhenClosed = false
        self.settingsWindow = win

        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    // MARK: - Bindings

    private func bindViewModel() {
        viewModel.onHUDStyleChanged = { [weak self] in
            DispatchQueue.main.async {
                self?.applyHUDWindowFlags()
            }
        }

        viewModel.onMenuBarTitleChanged = { [weak self] in
            DispatchQueue.main.async {
                self?.updateStatusBarAppearance()
                self?.syncHUDSizeAndKeepOnScreen()
            }
        }

        viewModel.onSnapToCorner = { [weak self] corner in
            DispatchQueue.main.async {
                self?.snapHUD(to: corner)
                self?.applyHUDWindowFlags()
            }
        }

        viewModel.onOpenSettingsWindow = { [weak self] in
            DispatchQueue.main.async {
                self?.openSettingsWindow()
            }
        }

        viewModel.$calibratingProvider
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                    self?.syncHUDSizeAndKeepOnScreen()
                }
            }
            .store(in: &cancellables)

        viewModel.$displayMode
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                    self?.syncHUDSizeAndKeepOnScreen()
                }
            }
            .store(in: &cancellables)

        viewModel.$snapshots
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                    self?.syncHUDSizeAndKeepOnScreen()
                }
            }
            .store(in: &cancellables)
    }
}

// MARK: - CLI Diagnostic Dump & App Entrypoint

struct DiagnosticJSONReport: Codable {
    struct Item: Codable {
        let provider: String
        let plan: String
        let localDetected: Bool
        let sourceSummary: String
        let primaryWindow: String
        let primaryPromptsUsed: Int
        let primaryPromptsLimit: Int
        let primaryPercent: Double
        let primaryTokensIn: Int
        let primaryTokensOut: Int
        let primaryTokensCache: Int
        let resetCountdown: String
        let secondaryWindow: String
        let secondaryPercent: Double
        let secondaryResetCountdown: String
        let primarySource: String
        let secondarySource: String
        let topModels: [String]
    }
    let generatedAt: String
    let items: [Item]
}

@main
struct AILimitsHubEntry {
    private static var retainedDelegate: AppDelegate?

    static func main() {
        if CommandLine.arguments.contains("--dump-json") {
            runDiagnosticDump()
            return
        }
        if CommandLine.arguments.contains("--reset-position") {
            runResetPosition()
            return
        }
        if CommandLine.arguments.contains("--unlock") || CommandLine.arguments.contains("--show") {
            runForceUnlockGhostMode()
            return
        }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = MainActor.assumeIsolated { AppDelegate() }
        retainedDelegate = delegate
        app.delegate = delegate
        app.run()
    }

    private static func runResetPosition() {
        UserDefaults.standard.removeObject(forKey: "AILimitsHub.hasSavedOrigin")
        runForceUnlockGhostMode()
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.local.ailimitshub.resetHUD"),
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    private static func runForceUnlockGhostMode() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let configURL = appSupport.appendingPathComponent("AILimitsHub/config.json")
        if let data = try? Data(contentsOf: configURL),
           var state = try? JSONDecoder().decode(PersistedAppState.self, from: data) {
            state.isGhostClickThrough = false
            state.isHUDVisible = true
            if let out = try? JSONEncoder().encode(state) {
                try? out.write(to: configURL, options: .atomic)
            }
        }
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.local.ailimitshub.showHUD"),
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        print("HUD visible y Modo Fantasma desactivado.")
    }

    private static func runDiagnosticDump() {
        let scanner = UsageScanner()
        let now = Date()
        let iso = ISO8601DateFormatter()

        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let configURL = appSupport.appendingPathComponent("AILimitsHub/config.json")
        let savedState: PersistedAppState? = {
            guard let d = try? Data(contentsOf: configURL) else { return nil }
            return try? JSONDecoder().decode(PersistedAppState.self, from: d)
        }()

        var items: [DiagnosticJSONReport.Item] = []
        for provider in AIProviderID.allCases {
            let cfg = savedState?.providers[provider.rawValue] ?? ProviderConfig.makeDefault(for: provider)
            let presets = PlanPreset.presets(for: provider)
            let plan = presets.first(where: { $0.id == cfg.selectedPlanId }) ?? PlanPreset.defaultPreset(for: provider)
            let raw = scanner.scan(provider: provider, now: now)
            let snap = MainActor.assumeIsolated {
                HubViewModel.buildSnapshot(provider: provider, plan: plan, config: cfg, raw: raw, now: now)
            }
            let countdown = MainActor.assumeIsolated {
                HubViewModel.formatCountdown(to: snap.primaryResetDate, from: now)
            }
            items.append(DiagnosticJSONReport.Item(
                provider: provider.displayName,
                plan: plan.name,
                localDetected: snap.isLocalSourceDetected,
                sourceSummary: snap.localSourceCountText,
                primaryWindow: snap.primaryWindowLabel,
                primaryPromptsUsed: snap.primaryUsedPrompts,
                primaryPromptsLimit: snap.primaryLimitPrompts,
                primaryPercent: round(snap.primaryPercent * 10) / 10.0,
                primaryTokensIn: snap.primaryTokensIn,
                primaryTokensOut: snap.primaryTokensOut,
                primaryTokensCache: snap.primaryTokensCache,
                resetCountdown: countdown,
                secondaryWindow: plan.secondaryLabel,
                secondaryPercent: round(snap.secondaryPercent * 10) / 10.0,
                secondaryResetCountdown: MainActor.assumeIsolated {
                    HubViewModel.formatCountdown(to: snap.secondaryResetDate, from: now)
                },
                primarySource: snap.primarySource.rawValue,
                secondarySource: snap.secondarySource.rawValue,
                topModels: snap.topModels
            ))
        }

        let report = DiagnosticJSONReport(generatedAt: iso.string(from: now), items: items)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(report), let str = String(data: data, encoding: .utf8) {
            print(str)
        }
    }
}
