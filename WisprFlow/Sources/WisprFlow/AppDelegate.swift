import AppKit
import ServiceManagement
import WisprFlowCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusLine: NSMenuItem!
    private var launchAtLoginItem: NSMenuItem!

    private var controller: FlowController?
    private var hotkey: HotkeyMonitor?
    private var hud: NotchHUD?
    private var configError: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupLaunchAtLogin()

        // Resolve config (GROQ_API_KEY from env or ~/.wisprflow/config.json).
        let config: Config
        do {
            config = try Config.load()
        } catch {
            configError = "Set GROQ_API_KEY (env or ~/.wisprflow/config.json)"
            refreshStatus()
            return
        }

        // Wire the pipeline.
        let hud = NotchHUD(side: config.hudSide)
        let groq = GroqClient(config: config)
        let controller = FlowController(recorder: AudioRecorder(),
                                        groq: groq,
                                        inserter: TextInserter(),
                                        presenter: hud)
        self.hud = hud
        self.controller = controller

        let hotkey = HotkeyMonitor(
            onHoldStart: { [weak controller] in
                Task { @MainActor in controller?.beginListening(mode: .hold) }
            },
            onHoldEnd: { [weak controller] in
                Task { @MainActor in await controller?.endHold() }
            },
            onToggle: { [weak controller] in
                Task { @MainActor in await controller?.toggle() }
            })
        self.hotkey = hotkey

        Task { await requestPermissionsAndStart() }
    }

    private func requestPermissionsAndStart() async {
        // Microphone — only request proactively if a usage string exists (bundled app),
        // otherwise the recorder triggers the prompt on first use.
        if Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil {
            _ = await AudioRecorder.requestPermission()
        }
        // Input Monitoring (needed for the fn tap) and Accessibility (needed for ⌘V).
        if !HotkeyMonitor.inputMonitoringGranted { HotkeyMonitor.requestInputMonitoring() }
        if !TextInserter.accessibilityGranted { TextInserter.promptAccessibility() }

        let started = hotkey?.start() ?? false
        if !started {
            configError = "Grant Input Monitoring, then quit & reopen"
        }
        refreshStatus()
    }

    // MARK: Menu bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "waveform",
                                   accessibilityDescription: "Wispr Flow")
        }
        let menu = NSMenu()
        statusLine = NSMenuItem(title: "Starting…", action: nil, keyEquivalent: "")
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Hold fn to dictate · double-tap fn to toggle hands-free",
                                action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        launchAtLoginItem = NSMenuItem(title: "Launch at Login",
                                       action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        menu.addItem(launchAtLoginItem)
        menu.addItem(NSMenuItem(title: "Quit Wispr Flow",
                                action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu
        refreshStatus()
    }

    // MARK: Launch at login

    /// Enable launch-at-login by default the first time; respect the user's choice after.
    private func setupLaunchAtLogin() {
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "didInitLaunchAtLogin") {
            defaults.set(true, forKey: "didInitLaunchAtLogin")
            try? SMAppService.mainApp.register()
        }
        refreshLaunchAtLoginState()
    }

    private func refreshLaunchAtLoginState() {
        guard let item = launchAtLoginItem else { return }
        item.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            NSLog("WisprFlow: launch-at-login toggle failed: \(error)")
        }
        refreshLaunchAtLoginState()
    }

    private func refreshStatus() {
        guard let statusLine else { return }
        if let err = configError {
            statusLine.title = "⚠︎ \(err)"
            return
        }
        let mic = AudioRecorder.microphoneAuthorized ? "✓" : "✗"
        let input = HotkeyMonitor.inputMonitoringGranted ? "✓" : "✗"
        let ax = TextInserter.accessibilityGranted ? "✓" : "✗"
        statusLine.title = "Ready · Mic \(mic)  Input \(input)  Paste \(ax)"
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}
