import AppKit

/// Walks a dot over each screen in turn and records face features while the user follows it with their eyes.
/// Points near the edges matter most: the bottom of the upper screen and the top of the lower one are what get confused.
final class Calibration {
    private static let points: [CGPoint] = [
        CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.08, y: 0.08), CGPoint(x: 0.5, y: 0.05), CGPoint(x: 0.92, y: 0.08),
        CGPoint(x: 0.92, y: 0.92), CGPoint(x: 0.5, y: 0.95), CGPoint(x: 0.08, y: 0.92),
        // right at the top and bottom edges, where one screen meets the next
        CGPoint(x: 0.3, y: 0.99), CGPoint(x: 0.7, y: 0.01),
    ]
    private let screens = NSScreen.ordered
    private var windows: [NSWindow] = []
    private var collecting: String?
    private var samples: Session = [:]

    func add(_ f: [Double]) {
        if let k = collecting { samples[k, default: []].append(f) }
    }

    func run(done: @escaping (Session) -> Void) {
        windows = screens.map { s in
            let w = NSWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.setFrame(s.frame, display: false)
            w.level = .screenSaver
            w.isOpaque = false
            w.backgroundColor = NSColor.black.withAlphaComponent(0.8)
            w.ignoresMouseEvents = true
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.contentView = DotView()
            w.orderFrontRegardless()
            return w
        }
        var steps: [(TimeInterval, () -> Void)] = [(0, { self.show(nil, on: 0) }), (1.5, {})]
        for (i, s) in screens.enumerated() {
            for p in Self.points {
                steps.append((0, { self.show(p, on: i) }))
                steps.append((0.4, { self.collecting = s.uuid }))
                steps.append((0.7, { self.collecting = nil }))
            }
        }
        steps.append((0, {
            self.windows.forEach { $0.orderOut(nil) }
            self.windows = []
            done(self.samples)
        }))
        play(steps[...])
    }

    private func play(_ steps: ArraySlice<(TimeInterval, () -> Void)>) {
        guard let (delay, action) = steps.first else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            action()
            self.play(steps.dropFirst())
        }
    }

    private func show(_ p: CGPoint?, on index: Int) {
        for (i, w) in windows.enumerated() {
            guard let v = w.contentView as? DotView else { continue }
            v.dot = i == index ? p : nil
            v.message = i == index ? "Follow the dot with your eyes" : nil
            v.needsDisplay = true
        }
    }
}

private final class DotView: NSView {
    var dot: CGPoint?
    var message: String?

    override func draw(_ dirtyRect: NSRect) {
        if let message {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 28, weight: .medium), .foregroundColor: NSColor.white]
            let s = NSAttributedString(string: message, attributes: attrs)
            s.draw(at: NSPoint(x: bounds.midX - s.size().width / 2, y: bounds.midY + 80))
        }
        guard let dot else { return }
        // calibration points are given top-down; AppKit views are bottom-up
        let c = NSPoint(x: bounds.width * dot.x, y: bounds.height * (1 - dot.y))
        NSColor.systemRed.setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 14, y: c.y - 14, width: 28, height: 28)).fill()
    }
}
