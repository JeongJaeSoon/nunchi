import AppKit
import AVFoundation

/// Two things, both driven by which screen you're looking at:
/// - ⌃← / ⌃→ (the macOS shortcut) switch the Space of that screen: macOS switches the screen under the pointer, so
///   the pointer is moved there first.
/// - Holding the shortcut grabs that screen's front window and sends it to whichever screen you look at next.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let tracker = Tracker()
    private let keys = KeyTap()
    private var model = GazeModel.load()
    private var calibration: Calibration?
    private var looking: String?
    private var candidate: (key: String, count: Int)?
    private var hold: Drag?
    /// A ⌃←/⌃→ held back until fresh frames say which screen it's for.
    private var pendingSwitch: (key: CGEvent, fresh: [String])?
    private var pointer: [String: CGPoint] = [:]
    private let indicator = Indicator()
    private var paused = false
    private let power = Power()
    private var pauseOnBattery: Bool {
        get { UserDefaults.standard.object(forKey: "pauseOnBattery") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "pauseOnBattery") }
    }
    private var batteryPaused: Bool { pauseOnBattery && power.onBattery }
    /// Camera off: paused by hand or by running on battery.
    private var idle: Bool { paused || batteryPaused }
    private var recording = false
    private var cameraID: String? {
        get { UserDefaults.standard.string(forKey: "camera") }
        set { UserDefaults.standard.set(newValue, forKey: "camera") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        keys.shortcut = Shortcut.load()
        keys.onPress = { [weak self] in self?.pressed() }
        keys.onRelease = { [weak self] in
            self?.hold?.release()
            self?.hold = nil
        }
        keys.deferSpaceSwitch = { [weak self] key in self?.deferSpaceSwitch(key) ?? false }
        keys.beforeDockSwipe = { [weak self] e in self?.followGazeForSwipe(e) }
        tracker.onFeatures = { [weak self] f in self?.update(f) }
        status.button?.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Nunchi")
        status.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        refreshTitle()

        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
        startKeys()
        power.onChange = { [weak self] in self?.idleChanged() }
        power.start()
        AVCaptureDevice.requestAccess(for: .video) { ok in
            DispatchQueue.main.async { if ok { self.resume() } }
        }
        // no camera light while the screen is locked or asleep
        let ws = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            ws.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.tracker.stop() }
        }
        for n in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.resume() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            self?.indicator.reset()
            self?.refreshTitle()
        }
    }

    private func startKeys() {
        if !keys.start() { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.startKeys() } }
    }

    private func resume() {
        if !idle { tracker.start(cameraID: cameraID) }
    }

    private func idleChanged() {
        guard calibration == nil else { return }  // calibration keeps the camera until it ends
        idle ? tracker.stop() : resume()
        refreshTitle()
    }

    @objc private func togglePauseOnBattery() {
        pauseOnBattery.toggle()
        idleChanged()
    }

    /// Turning the head and pressing ⌃→ at once is common, and the settled reading trails the head by a few frames.
    /// So the key waits for two fresh frames taken after the press (~70 ms) and goes to the screen they agree on.
    private func deferSpaceSwitch(_ key: CGEvent) -> Bool {
        guard model != nil, !idle, calibration == nil else { return false }
        flushSpaceSwitch()  // a second press before the first was sent
        pendingSwitch = (key, [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            // no face in view, or the camera stalled: go with what we have
            if self?.pendingSwitch?.key === key { self?.flushSpaceSwitch() }
        }
        return true
    }

    /// The trackpad swipe between Spaces also switches the display under the pointer; send it where the eyes are.
    private func followGazeForSwipe(_ e: CGEvent) {
        guard model != nil, !idle, calibration == nil, let to = screen(looking) else { return }
        pointTo(to)
        if let now = CGEvent(source: nil)?.location { e.location = now }
    }

    private func flushSpaceSwitch() {
        guard let p = pendingSwitch else { return }
        pendingSwitch = nil
        pointTo(screen(p.fresh.last ?? looking))
        // the held-back key still carries the pointer position from when it was pressed, and a posted event puts the
        // pointer back there; give it the new one
        if let now = CGEvent(source: nil)?.location { p.key.location = now }
        KeyTap.post(p.key)
    }

    private func update(_ f: [Double]?) {
        guard let f else { return }
        calibration?.add(f)
        guard calibration == nil, let key = model?.classify(f, among: Set(NSScreen.screens.map(\.uuid))) else { return }
        if pendingSwitch != nil {
            pendingSwitch!.fresh.append(key)
            if pendingSwitch!.fresh.count >= 2 { flushSpaceSwitch() }
        }
        // two readings in a row (~70 ms) before switching, so one noisy frame can't move a window
        if key == looking {
            candidate = nil
            return
        }
        candidate = candidate?.key == key ? (key, candidate!.count + 1) : (key, 1)
        guard candidate!.count >= 2 else { return }
        looking = key
        candidate = nil
        refreshTitle()
        if let to = screen(key) { hold?.look(at: to) }
    }

    private func pressed() {
        guard !idle, let from = screen(looking), let window = Mover.frontWindow(on: from) else { return NSSound.beep() }
        hold = Drag(window, on: from)
    }

    /// Moves the pointer to the screen, back to where it last was there.
    private func pointTo(_ to: NSScreen?) {
        let mouse = NSEvent.mouseLocation
        guard let to, !to.frame.contains(mouse) else { return }
        if let from = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            pointer[from.uuid] = CGPoint(x: mouse.x, y: NSScreen.screens[0].frame.height - mouse.y)
        }
        let area = cgRect(to.frame)
        CGWarpMouseCursorPosition(pointer[to.uuid].flatMap { area.contains($0) ? $0 : nil } ?? CGPoint(x: area.midX, y: area.midY))
    }

    private func screen(_ key: String?) -> NSScreen? {
        NSScreen.screens.first { $0.uuid == key }
    }

    private func refreshTitle() {
        let text: String
        if recording { text = "⌨︎…" }
        else if paused { text = "–" }
        else if batteryPaused { text = "🔋" }
        else if model == nil { text = "?" }
        else if let s = screen(looking), let i = NSScreen.ordered.firstIndex(of: s) {
            text = NSScreen.screens.count == 2 ? (i == 0 ? "↑" : "↓") : "\(i + 1)"
        } else { text = "·" }
        status.button?.title = " " + text
        indicator.show(idle || model == nil || calibration != nil ? nil : screen(looking))
    }

    @objc private func toggleIndicator() {
        indicator.enabled.toggle()
        refreshTitle()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let state = paused ? "Paused" : batteryPaused ? "Paused: on battery" : "Looking at: \(screen(looking)?.localizedName ?? "—")"
        menu.addItem(withTitle: state, action: nil, keyEquivalent: "")
        if let model {
            let fit = String(format: "Calibration: %d posture(s), fit %.0f%%", model.sessions.count, model.accuracy * 100)
            menu.addItem(withTitle: fit, action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        menu.addItem(item(model == nil ? "Calibrate…" : "Calibrate from Scratch…", #selector(calibrate)))
        if model != nil { menu.addItem(item("Add Another Posture…", #selector(addPosture))) }
        menu.addItem(withTitle: "Move shortcut: \(keys.shortcut.display) (hold)", action: nil, keyEquivalent: "")
        menu.addItem(item(recording ? "Press the new shortcut… (Esc cancels)" : "Record New Shortcut…", #selector(record)))
        if keys.shortcut != .standard { menu.addItem(item("Reset Shortcut to \(Shortcut.standard.display)", #selector(resetShortcut))) }
        let cams = NSMenu()
        let current = Tracker.cameras().first { $0.uniqueID == cameraID } ?? AVCaptureDevice.default(for: .video)
        for cam in Tracker.cameras() {
            let it = item(cam.localizedName, #selector(pickCamera(_:)))
            it.representedObject = cam.uniqueID
            it.state = cam.uniqueID == current?.uniqueID ? .on : .off
            cams.addItem(it)
        }
        let camItem = NSMenuItem(title: "Camera", action: nil, keyEquivalent: "")
        camItem.submenu = cams
        menu.addItem(camItem)
        let pause = item("Pause Tracking", #selector(togglePause))
        pause.state = paused ? .on : .off
        menu.addItem(pause)
        let battery = item("Pause on Battery", #selector(togglePauseOnBattery))
        battery.state = pauseOnBattery ? .on : .off
        menu.addItem(battery)
        let border = item("Show Eye on the Screen I'm Looking At", #selector(toggleIndicator))
        border.state = indicator.enabled ? .on : .off
        menu.addItem(border)
        menu.addItem(.separator())
        menu.addItem(item("Quit Nunchi", #selector(NSApplication.terminate(_:)), target: NSApp))
    }

    private func item(_ title: String, _ action: Selector, target: AnyObject? = nil) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: "")
        it.target = target ?? self
        return it
    }

    @objc private func calibrate() { runCalibration(keeping: []) }

    @objc private func addPosture() { runCalibration(keeping: model?.sessions ?? []) }

    private func runCalibration(keeping old: [Session]) {
        guard calibration == nil else { return }
        if paused { togglePause() }
        let c = Calibration()
        calibration = c
        // asked for by hand, so it runs on battery too
        tracker.start(cameraID: cameraID)
        c.run { [weak self] samples in
            guard let self else { return }
            calibration = nil
            if idle { tracker.stop() }
            // a session too thin to use (face lost, wrong camera) is dropped by the model; keep the old one then
            if let m = GazeModel(sessions: old + [samples]), m.sessions.count > old.count {
                model = m
                m.save()
            } else {
                NSSound.beep()
            }
            refreshTitle()
        }
    }

    @objc private func record() {
        recording = true
        refreshTitle()
        keys.onRecorded = { [weak self] s in
            guard let self else { return }
            recording = false
            if let s {
                keys.shortcut = s
                s.save()
            }
            refreshTitle()
        }
    }

    @objc private func resetShortcut() {
        keys.shortcut = .standard
        Shortcut.standard.save()
    }

    @objc private func pickCamera(_ sender: NSMenuItem) {
        cameraID = sender.representedObject as? String
        resume()
    }

    @objc private func togglePause() {
        paused.toggle()
        idle ? tracker.stop() : resume()
        refreshTitle()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
