import AppKit

struct Target {
    let pid: pid_t
    let window: AXUIElement
}

/// One press-and-hold of the shortcut: for as long as the key is held the window follows the gaze between screens.
/// A full-screen window leaves full screen on its first move (full-screen windows live in their own Space and ignore
/// frame changes) and goes back in on release, on whichever screen it ended up.
final class Drag {
    let target: Target
    private var on: NSScreen
    private var want: NSScreen
    private var wasFullScreen: Bool
    private var leaving = false
    private var ready: Bool
    private var released = false
    /// Frame per screen visited during this hold; reused because rescaling drifts a pixel per round trip.
    private var visited: [String: CGRect] = [:]

    init(_ target: Target, on screen: NSScreen) {
        self.target = target
        on = screen
        want = screen
        wasFullScreen = attr(target.window, "AXFullScreen") as Bool? == true
        ready = !wasFullScreen
    }

    func look(at screen: NSScreen) {
        want = screen
        if ready { return sync() }
        guard want != on, !leaving else { return }
        leaving = true
        Drag.setFullScreen(target, false) { [self] ok in
            leaving = false
            ready = ok
            if !ok { wasFullScreen = false }  // couldn't leave; leave it alone rather than toggle it later
            sync()
        }
    }

    func release() {
        released = true
        // still leaving full screen: the completion of look(at:) syncs and finishes
        if !leaving { finish() }
    }

    private func sync() {
        if ready, want != on {
            if let f = frame(target.window) { visited[on.uuid] = f }
            if let f = visited[want.uuid] {
                set(target.window, kAXSizeAttribute, f.size)
                set(target.window, kAXPositionAttribute, f.origin)
                set(target.window, kAXSizeAttribute, f.size)
            } else {
                Mover.moveFrame(target, from: on, to: want)
            }
            on = want
            Mover.focus(target)
        }
        if released { finish() }
    }

    private func finish() {
        guard wasFullScreen, ready else { return }
        wasFullScreen = false
        // give the last frame change a moment to land before the Space animation starts
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in
            Drag.setFullScreen(target, true) { [self] _ in Mover.focus(target) }
        }
    }

    /// AX reports the new state as soon as a transition starts, but the Space animation runs on for about a second
    /// and drops requests made meanwhile, so there is no signal to wait on: give it fixed time, then verify.
    private static func setFullScreen(_ t: Target, _ on: Bool, attempts: Int = 3, then: @escaping (Bool) -> Void) {
        AXUIElementSetAttributeValue(t.window, "AXFullScreen" as CFString, on ? kCFBooleanTrue : kCFBooleanFalse)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            let ok = attr(t.window, "AXFullScreen") as Bool? == on
            if !ok && attempts > 1 { return setFullScreen(t, on, attempts: attempts - 1, then: then) }
            then(ok)
        }
    }
}

/// Window lookup and frame moves in global CG coordinates (top-left of the primary display, y down), which is what
/// both CGWindowList and AX use.
enum Mover {
    static func frontWindow(on screen: NSScreen) -> Target? {
        let me = getpid()
        let area = cgRect(screen.frame)
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        // front to back; keyboard focus may be on the other screen, so this is not the frontmost app's focused window
        for info in list {
            guard info[kCGWindowLayer as String] as? Int == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: dict), r.width > 50, r.height > 50,
                  area.contains(CGPoint(x: r.midX, y: r.midY)) else { continue }
            let windows: [AXUIElement] = attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) ?? []
            // stop at the topmost window even if AX can't match it; falling through would move a window behind it
            return windows.first(where: { frame($0).map { close($0, r) } ?? false }).map { Target(pid: pid, window: $0) }
        }
        return nil
    }

    /// Scales the window by the screens' size ratio and keeps its relative position in the free space around it,
    /// so a maximized window stays maximized and moving there and back restores the original frame.
    static func moveFrame(_ t: Target, from src: NSScreen, to dst: NSScreen) {
        guard let f = frame(t.window) else { return }
        let s = cgRect(src.visibleFrame), d = cgRect(dst.visibleFrame)
        let size = CGSize(width: min(f.width * d.width / s.width, d.width), height: min(f.height * d.height / s.height, d.height))
        func place(_ pos: CGFloat, _ len: CGFloat, _ from: (CGFloat, CGFloat), _ to: (CGFloat, CGFloat), _ newLen: CGFloat) -> CGFloat {
            let free = from.1 - len
            let ratio = free > 0 ? min(max((pos - from.0) / free, 0), 1) : 0.5
            return to.0 + ratio * max(to.1 - newLen, 0)
        }
        let origin = CGPoint(x: place(f.minX, f.width, (s.minX, s.width), (d.minX, d.width), size.width),
                             y: place(f.minY, f.height, (s.minY, s.height), (d.minY, d.height), size.height))
        // size first so the position isn't clamped by the old size, and again because some apps cap the size to the
        // screen the window was on when it was set
        set(t.window, kAXSizeAttribute, size)
        set(t.window, kAXPositionAttribute, origin)
        set(t.window, kAXSizeAttribute, size)
    }

    static func focus(_ t: Target) {
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(t.pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(t.window, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(t.window, kAXRaiseAction as CFString)
    }

    private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 4 && abs(a.minY - b.minY) < 4 && abs(a.width - b.width) < 4 && abs(a.height - b.height) < 4
    }
}

func cgRect(_ r: NSRect) -> CGRect {
    let h = NSScreen.screens[0].frame.height
    return CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
}

func attr<T>(_ el: AXUIElement, _ name: String) -> T? {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success, let v else { return nil }
    return v as? T
}

func children(_ el: AXUIElement) -> [AXUIElement] { attr(el, kAXChildrenAttribute) ?? [] }
func title(_ el: AXUIElement) -> String { attr(el, kAXTitleAttribute) ?? "" }

func frame(_ el: AXUIElement) -> CGRect? {
    guard let p: AXValue = attr(el, kAXPositionAttribute), let s: AXValue = attr(el, kAXSizeAttribute) else { return nil }
    var origin = CGPoint.zero, size = CGSize.zero
    guard AXValueGetValue(p, .cgPoint, &origin), AXValueGetValue(s, .cgSize, &size) else { return nil }
    return CGRect(origin: origin, size: size)
}

private func set(_ el: AXUIElement, _ name: String, _ point: CGPoint) {
    var v = point
    if let value = AXValueCreate(.cgPoint, &v) { AXUIElementSetAttributeValue(el, name as CFString, value) }
}

private func set(_ el: AXUIElement, _ name: String, _ size: CGSize) {
    var v = size
    if let value = AXValueCreate(.cgSize, &v) { AXUIElementSetAttributeValue(el, name as CFString, value) }
}
