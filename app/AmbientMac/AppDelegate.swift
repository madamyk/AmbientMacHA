import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let engine = EngineController()
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let workspaceNotificationCenter = NSWorkspace.shared.notificationCenter

    private let previewView = ColorPreviewView(frame: .zero)
    private var previewItem: NSMenuItem!

    private var startStopItem: NSMenuItem!
    private var sendHAItem: NSMenuItem!

    private var modeEdgesItem: NSMenuItem!
    private var modeFullItem: NSMenuItem!

    private var displayMenuItem: NSMenuItem!

    private var fpsSlider: SliderMenuItemView!
    private var smoothingSlider: SliderMenuItemView!
    private var edgeSlider: SliderMenuItemView!
    private var transitionSlider: SliderMenuItemView!

    private var settingsWindow: SettingsWindowController?
    private var logsWindow: LogsWindowController?
    private var logBuffer: [String] = []
    private let logLimit = 100

    private var currentHex: String = "#000000"
    private var lastWarningMessage: String = ""
    private var lastWarningTime: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        Defaults.register()
        setupStatusItem()
        setupMenu()
        wireEngine()
        wireSystemLifecycle()
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let image = NSImage(systemSymbolName: "lightbulb.fill", accessibilityDescription: "Ambient") {
            image.isTemplate = true
            statusItem.button?.image = image
            statusItem.button?.imagePosition = .imageOnly
        } else {
            statusItem.button?.title = "Ambient"
        }
        statusItem.menu = menu
    }

    private func setupMenu() {
        previewItem = NSMenuItem()
        previewView.frame = NSRect(x: 0, y: 0, width: 300, height: 34)
        previewItem.view = previewView
        menu.addItem(previewItem)

        startStopItem = NSMenuItem(title: "Start", action: #selector(toggleEngine), keyEquivalent: "")
        startStopItem.target = self
        menu.addItem(startStopItem)

        sendHAItem = NSMenuItem(title: "Send to Home Assistant", action: #selector(toggleSendHA), keyEquivalent: "")
        sendHAItem.target = self
        sendHAItem.state = Defaults.sendHA ? .on : .off
        menu.addItem(sendHAItem)

        menu.addItem(NSMenuItem.separator())

        modeEdgesItem = NSMenuItem(title: "Edges L/R", action: #selector(selectMode(_:)), keyEquivalent: "")
        modeEdgesItem.target = self
        modeEdgesItem.representedObject = "edges_lr"

        modeFullItem = NSMenuItem(title: "Full Screen", action: #selector(selectMode(_:)), keyEquivalent: "")
        modeFullItem.target = self
        modeFullItem.representedObject = "full"

        menu.addItem(modeEdgesItem)
        menu.addItem(modeFullItem)
        syncModeState()

        displayMenuItem = NSMenuItem(title: "Display", action: nil, keyEquivalent: "")
        let displayMenu = NSMenu()
        let displayCount = max(1, NSScreen.screens.count)
        for idx in 1...displayCount {
            let item = NSMenuItem(title: "Display \(idx)", action: #selector(selectDisplay(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = idx
            displayMenu.addItem(item)
        }
        displayMenuItem.submenu = displayMenu
        menu.addItem(displayMenuItem)
        syncDisplayState()

        menu.addItem(NSMenuItem.separator())

        fpsSlider = SliderMenuItemView(title: "FPS", min: 1, max: 15, value: Defaults.fps)
        fpsSlider.slider.target = self
        fpsSlider.slider.action = #selector(fpsChanged)
        let fpsItem = NSMenuItem()
        fpsItem.view = fpsSlider
        menu.addItem(fpsItem)

        smoothingSlider = SliderMenuItemView(title: "Smoothing", min: 0.05, max: 0.6, value: Defaults.smoothing)
        smoothingSlider.slider.target = self
        smoothingSlider.slider.action = #selector(smoothingChanged)
        let smoothingItem = NSMenuItem()
        smoothingItem.view = smoothingSlider
        menu.addItem(smoothingItem)

        edgeSlider = SliderMenuItemView(title: "Edge Thickness", min: 0.05, max: 0.25, value: Defaults.edgeThickness)
        edgeSlider.slider.target = self
        edgeSlider.slider.action = #selector(edgeChanged)
        let edgeItem = NSMenuItem()
        edgeItem.view = edgeSlider
        menu.addItem(edgeItem)

        transitionSlider = SliderMenuItemView(title: "Transition", min: 0.0, max: 2.0, value: Defaults.transition)
        transitionSlider.slider.target = self
        transitionSlider.slider.action = #selector(transitionChanged)
        let transitionItem = NSMenuItem()
        transitionItem.view = transitionSlider
        menu.addItem(transitionItem)

        menu.addItem(NSMenuItem.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let logsItem = NSMenuItem(title: "Logs…", action: #selector(openLogs), keyEquivalent: "")
        logsItem.target = self
        menu.addItem(logsItem)

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        previewView.updateStatus("Stopped")
    }

    private func wireEngine() {
        engine.onStatus = { [weak self] status in
            if status.type == "debug", let message = status.message {
                self?.showWarning(message)
            }
            if status.type == "status", let hex = status.hex, let rgb = status.rgb, rgb.count == 3 {
                let color = NSColor(calibratedRed: CGFloat(rgb[0]) / 255.0,
                                    green: CGFloat(rgb[1]) / 255.0,
                                    blue: CGFloat(rgb[2]) / 255.0,
                                    alpha: 1.0)
                self?.currentHex = hex
                self?.previewView.updateColor(color, hex: hex)
                self?.previewView.updateStatus("Running")
            }
        }
        engine.onStopped = { [weak self] in
            self?.startStopItem.title = "Start"
            self?.previewView.updateStatus("Stopped")
        }
        engine.onWarning = { [weak self] message in
            self?.showWarning(message)
        }
    }

    private func wireSystemLifecycle() {
        workspaceNotificationCenter.addObserver(self,
                                                selector: #selector(handleSessionDidResignActive),
                                                name: NSWorkspace.sessionDidResignActiveNotification,
                                                object: nil)
        workspaceNotificationCenter.addObserver(self,
                                                selector: #selector(handleWillSleep),
                                                name: NSWorkspace.willSleepNotification,
                                                object: nil)
        workspaceNotificationCenter.addObserver(self,
                                                selector: #selector(handleScreensDidSleep),
                                                name: NSWorkspace.screensDidSleepNotification,
                                                object: nil)
        workspaceNotificationCenter.addObserver(self,
                                                selector: #selector(handleWillPowerOff),
                                                name: NSWorkspace.willPowerOffNotification,
                                                object: nil)
    }

    @objc private func handleSessionDidResignActive(_ notification: Notification) {
        stopEngineForSystemEvent("session locked or switched")
    }

    @objc private func handleWillSleep(_ notification: Notification) {
        stopEngineForSystemEvent("Mac is going to sleep")
    }

    @objc private func handleScreensDidSleep(_ notification: Notification) {
        stopEngineForSystemEvent("display went to sleep")
    }

    @objc private func handleWillPowerOff(_ notification: Notification) {
        stopEngineForSystemEvent("Mac is powering off")
    }

    private func stopEngineForSystemEvent(_ reason: String) {
        let run = {
            guard self.engine.isRunning else { return }
            self.engine.stop()
            self.startStopItem.title = "Start"
            self.previewView.updateStatus("Stopped")
            self.showWarning("Engine stopped automatically (\(reason)).")
        }
        if Thread.isMainThread {
            run()
        } else {
            DispatchQueue.main.async { run() }
        }
    }

    private func currentConfig() -> EngineConfig {
        Defaults.currentConfig()
    }

    private func syncModeState() {
        let mode = Defaults.mode
        modeEdgesItem.state = mode == "edges_lr" ? .on : .off
        modeFullItem.state = mode == "full" ? .on : .off
    }

    private func syncDisplayState() {
        let selected = Defaults.displayIndex
        displayMenuItem.submenu?.items.forEach { item in
            if let idx = item.representedObject as? Int {
                item.state = idx == selected ? .on : .off
            }
        }
    }

    @objc private func toggleEngine() {
        if engine.isRunning {
            engine.stop()
            startStopItem.title = "Start"
            previewView.updateStatus("Stopped")
        } else {
            engine.start(with: currentConfig())
            startStopItem.title = "Stop"
            previewView.updateStatus("Running")
            engine.sendConfig(currentConfig())
        }
    }

    @objc private func toggleSendHA() {
        let enabling = !Defaults.sendHA
        if enabling {
            let token = KeychainHelper.loadToken() ?? ""
            if Defaults.haURL.isEmpty || Defaults.entityId.isEmpty || token.isEmpty {
                showAlert("Set HA URL, Entity ID, and Token in Settings before enabling Send to Home Assistant.")
                return
            }
        }
        Defaults.sendHA.toggle()
        sendHAItem.state = Defaults.sendHA ? .on : .off
        engine.sendConfig(currentConfig())
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let mode = sender.representedObject as? String else { return }
        Defaults.mode = mode
        syncModeState()
        engine.sendConfig(currentConfig())
    }

    @objc private func selectDisplay(_ sender: NSMenuItem) {
        guard let idx = sender.representedObject as? Int else { return }
        Defaults.displayIndex = idx
        syncDisplayState()
        engine.sendConfig(currentConfig())
    }

    @objc private func fpsChanged() {
        Defaults.fps = fpsSlider.slider.doubleValue
        fpsSlider.updateValueLabel(Defaults.fps)
        engine.sendConfig(currentConfig())
    }

    @objc private func smoothingChanged() {
        Defaults.smoothing = smoothingSlider.slider.doubleValue
        smoothingSlider.updateValueLabel(Defaults.smoothing)
        engine.sendConfig(currentConfig())
    }

    @objc private func edgeChanged() {
        Defaults.edgeThickness = edgeSlider.slider.doubleValue
        edgeSlider.updateValueLabel(Defaults.edgeThickness)
        engine.sendConfig(currentConfig())
    }

    @objc private func transitionChanged() {
        Defaults.transition = transitionSlider.slider.doubleValue
        transitionSlider.updateValueLabel(Defaults.transition)
        engine.sendConfig(currentConfig())
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController()
        }
        settingsWindow?.showWindow(nil)
        settingsWindow?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func openLogs() {
        if logsWindow == nil {
            logsWindow = LogsWindowController()
            for line in logBuffer {
                logsWindow?.append(line)
            }
        }
        logsWindow?.showWindow(nil)
        logsWindow?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quitApp() {
        engine.stop()
        NSApp.terminate(nil)
    }

    private func showWarning(_ message: String) {
        let run = {
            let now = Date().timeIntervalSince1970
            if message == self.lastWarningMessage && (now - self.lastWarningTime) < 3.0 {
                return
            }
            self.lastWarningMessage = message
            self.lastWarningTime = now
            let line = "WARN: \(message)"
            self.logBuffer.append(line)
            if self.logBuffer.count > self.logLimit {
                self.logBuffer.removeFirst(self.logBuffer.count - self.logLimit)
            }
            self.logsWindow?.append(line)
        }
        if Thread.isMainThread {
            run()
        } else {
            DispatchQueue.main.async { run() }
        }
    }

    private func showAlert(_ message: String) {
        let run = {
            let alert = NSAlert()
            alert.messageText = "AmbientMac"
            alert.informativeText = message
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
        if Thread.isMainThread {
            run()
        } else {
            DispatchQueue.main.async { run() }
        }
    }
}
