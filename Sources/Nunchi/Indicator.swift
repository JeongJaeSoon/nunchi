import AppKit

/// A small translucent eye at the top of the screen being looked at, fading over when the gaze moves, so the reading
/// can be checked at a glance without the menu bar (which may be hidden by a menu bar manager). Click-through, and
/// shown above full-screen apps too.
final class Indicator {
    private static let size: CGFloat = 40
    private static let opacity: CGFloat = 0.55
    private var windows: [String: NSWindow] = [:]
    private var shown: String?

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "showIndicator") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "showIndicator")
            if !newValue { show(nil) }
        }
    }

    func show(_ screen: NSScreen?) {
        let want = enabled ? screen : nil
        guard want?.uuid != shown else { return }
        shown = want?.uuid
        if let want, windows[want.uuid] == nil { windows[want.uuid] = make(want) }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            for (key, w) in windows {
                if key == want?.uuid { w.orderFrontRegardless() }
                w.animator().alphaValue = key == want?.uuid ? Self.opacity : 0
            }
        }
    }

    /// Screens were added, removed or rearranged: drop the windows so they're rebuilt at the new frames.
    func reset() {
        windows.values.forEach { $0.orderOut(nil) }
        windows = [:]
        shown = nil
    }

    /// Centred just under the menu bar.
    private func make(_ screen: NSScreen) -> NSWindow {
        let v = screen.visibleFrame
        let rect = NSRect(x: v.midX - Self.size / 2, y: v.maxY - Self.size - 10, width: Self.size, height: Self.size)
        let w = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        w.setFrame(rect, display: false)
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.overlayWindow)))
        w.isOpaque = false
        w.backgroundColor = .clear
        w.ignoresMouseEvents = true
        w.hasShadow = false
        w.alphaValue = 0
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let bubble = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: Self.size, height: Self.size))
        bubble.material = .hudWindow
        bubble.state = .active
        bubble.wantsLayer = true
        bubble.layer?.cornerRadius = Self.size / 2
        let eye = NSImageView(frame: bubble.bounds.insetBy(dx: 9, dy: 9))
        eye.image = NSImage(systemSymbolName: "eye.fill", accessibilityDescription: "Looking here")
        eye.symbolConfiguration = .init(pointSize: 16, weight: .semibold)
        eye.contentTintColor = .white
        bubble.addSubview(eye)
        w.contentView = bubble
        return w
    }
}
