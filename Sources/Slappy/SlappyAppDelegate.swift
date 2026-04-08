import AppKit
import Foundation

final class SlappyAppDelegate: NSObject, NSApplicationDelegate {
    private let audioLibrary  = AudioLibrary()
    private let soundPlayer   = SoundPlayer()
    private let impactMonitor = ImpactMonitor()
    private let logger        = AppLogger()
    private let dashboard     = DashboardWindowController()

    private var currentPack:   SoundPack?
    private var statusItem:    NSStatusItem?
    private var statusLineItem: NSMenuItem?
    private var toggleItem:    NSMenuItem?
    private var packItems:     [String: NSMenuItem] = [:]
    private var isListening    = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()
        wireCallbacks()
        setupDashboard()

        dashboard.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)

        do {
            try audioLibrary.prepare()
            currentPack = audioLibrary.packs.first(where: { $0.id == "female" }) ?? audioLibrary.packs.first
            refreshPackSelection()
            dashboard.configure(
                packs: audioLibrary.packs,
                selectedPackID: currentPack?.id,
                sensitivity: impactMonitor.sensitivity
            )
            setStatus("Ready")
            logger.log("Sound packs ready: \(audioLibrary.packs.map(\.name).joined(separator: ", "))")
        } catch {
            setStatus("Setup failed")
            logger.log("Startup failed: \(error.localizedDescription)")
            let alert = NSAlert(error: error)
            alert.runModal()
        }

        impactMonitor.start()
    }

    // MARK: - Wiring

    private func wireCallbacks() {
        logger.onAppend = { [weak self] line in
            self?.dashboard.appendLog(line)
        }

        audioLibrary.onLog = { [weak self] message in
            self?.logger.log(message)
        }

        impactMonitor.onLog = { [weak self] message in
            self?.logger.log(message)
        }

        soundPlayer.onLog = { [weak self] message in
            self?.logger.log(message)
        }

        impactMonitor.onLevelChange = { [weak self] level, detail in
            self?.dashboard.updateMeter(level: level, detail: detail)
        }

        impactMonitor.onImpact = { [weak self] intensity in
            guard let self, let pack = self.currentPack else { return }
            self.soundPlayer.playNext(from: pack, intensity: intensity)
            self.setStatus(String(format: "%@ %.0f%%", pack.name, intensity * 100))
            self.dashboard.flashImpact(intensity)
        }

        impactMonitor.onStatusChange = { [weak self] status in
            guard let self else { return }
            self.isListening = status == .listening
            self.toggleItem?.title = self.isListening ? "Pause Listening" : "Start Listening"
            self.dashboard.setListening(self.isListening)
            self.setStatus(status.rawValue)
        }
    }

    private func setupDashboard() {
        dashboard.onToggleListening = { [weak self] in self?.toggleListening() }
        dashboard.onTestSound       = { [weak self] in self?.testSound() }
        dashboard.onRevealSounds    = { [weak self] in self?.revealSoundFolder() }
        dashboard.onPackChanged     = { [weak self] id in self?.selectPack(withID: id) }
        dashboard.onSensitivityChanged = { [weak self] s in self?.setSensitivity(s) }
        dashboard.onClearLogs = { [weak self] in
            self?.logger.clear()
            self?.dashboard.setLogs("")
            self?.logger.log("Logs cleared")
        }
    }

    // MARK: - Menu bar

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "Slappy"
        let menu = NSMenu()

        let status = NSMenuItem(title: "Status: Booting", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        statusLineItem = status

        let toggle = NSMenuItem(title: "Start Listening", action: #selector(toggleListening), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)
        toggleItem = toggle

        let test = NSMenuItem(title: "Test Sound", action: #selector(testSound), keyEquivalent: "")
        test.target = self
        menu.addItem(test)

        let showWin = NSMenuItem(title: "Show Dashboard", action: #selector(showDashboard), keyEquivalent: "")
        showWin.target = self
        menu.addItem(showWin)

        let packMenu = NSMenu()
        for id in ["female", "male", "goat"] {
            let mi = NSMenuItem(title: id.capitalized, action: #selector(selectPack(_:)), keyEquivalent: "")
            mi.target = self; mi.representedObject = id
            packMenu.addItem(mi); packItems[id] = mi
        }
        let packRoot = NSMenuItem(title: "Pack", action: nil, keyEquivalent: "")
        packRoot.submenu = packMenu
        menu.addItem(packRoot)

        let sensMenu = NSMenu()
        for s in ImpactMonitor.Sensitivity.allCases {
            let mi = NSMenuItem(title: s.rawValue, action: #selector(selectSensitivity(_:)), keyEquivalent: "")
            mi.target = self; mi.representedObject = s.rawValue
            sensMenu.addItem(mi)
        }
        let sensRoot = NSMenuItem(title: "Sensitivity", action: nil, keyEquivalent: "")
        sensRoot.submenu = sensMenu
        menu.addItem(sensRoot)

        menu.addItem(.separator())
        let reveal = NSMenuItem(title: "Reveal Sound Folder", action: #selector(revealSoundFolder), keyEquivalent: "")
        reveal.target = self; menu.addItem(reveal)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self; menu.addItem(quit)

        item.menu = menu
        statusItem = item
    }

    // MARK: - Helpers

    private func setStatus(_ value: String) {
        statusLineItem?.title = "Status: \(value)"
        statusItem?.button?.title = isListening ? "Slappy On" : "Slappy"
        dashboard.setStatus(value)
    }

    private func refreshPackSelection() {
        for (id, item) in packItems { item.state = currentPack?.id == id ? .on : .off }
    }

    @objc private func toggleListening()     { impactMonitor.toggle() }
    @objc private func testSound()           { guard let p = currentPack else { return }; soundPlayer.playNext(from: p, intensity: 0.85); setStatus("Testing \(p.name)") }
    @objc private func selectPack(_ sender: NSMenuItem) { guard let id = sender.representedObject as? String else { return }; selectPack(withID: id) }
    @objc private func selectSensitivity(_ sender: NSMenuItem) { guard let r = sender.representedObject as? String, let s = ImpactMonitor.Sensitivity(rawValue: r) else { return }; setSensitivity(s) }
    @objc private func revealSoundFolder()   { NSWorkspace.shared.activateFileViewerSelecting([audioLibrary.baseDirectory]) }
    @objc private func showDashboard()       { dashboard.showWindow(nil); NSApp.activate(ignoringOtherApps: true) }
    @objc private func quitApp()             { NSApp.terminate(nil) }

    private func selectPack(withID id: String) {
        guard let pack = audioLibrary.packs.first(where: { $0.id == id }) else { return }
        currentPack = pack; refreshPackSelection()
        setStatus("Pack: \(pack.name)"); logger.log("Selected pack: \(pack.name)")
    }

    private func setSensitivity(_ s: ImpactMonitor.Sensitivity) {
        impactMonitor.sensitivity = s
        setStatus("Sensitivity: \(s.rawValue)"); logger.log("Sensitivity set to \(s.rawValue)")
    }
}
