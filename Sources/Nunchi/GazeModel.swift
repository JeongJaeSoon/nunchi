import AppKit

/// Calibration samples for one sitting: screen uuid → feature rows.
typealias Session = [String: [[Double]]]

/// Nearest-centroid classifier with one centroid per screen per calibration session, each feature scaled by its
/// pooled within-group spread (diagonal LDA). Sessions taken in different postures each keep their own reference;
/// averaging them would give a centroid that fits neither posture.
struct GazeModel {
    let sessions: [Session]
    private var centroids: [(key: String, mean: [Double])] = []
    private var scale: [Double] = []
    private(set) var accuracy = 0.0

    /// Nil unless at least one session covers two screens.
    init?(sessions: [Session]) {
        let usable = sessions.map { $0.filter { $0.value.count >= 15 } }.filter { $0.count >= 2 }
        let groups = usable.flatMap { $0.map { (key: $0.key, rows: $0.value) } }
        guard let dim = groups.first?.rows.first?.count else { return nil }
        self.sessions = usable
        var sq = [Double](repeating: 0, count: dim)
        var n = 0
        for g in groups {
            let mean = (0..<dim).map { i in g.rows.map { $0[i] }.reduce(0, +) / Double(g.rows.count) }
            centroids.append((g.key, mean))
            for row in g.rows { for i in 0..<dim { sq[i] += (row[i] - mean[i]) * (row[i] - mean[i]) } }
            n += g.rows.count
        }
        scale = sq.map { max(($0 / Double(max(1, n - groups.count))).squareRoot(), 1e-6) }
        let keys = Set(groups.map(\.key))
        let hits = groups.reduce(0) { acc, g in acc + g.rows.filter { classify($0, among: keys) == g.key }.count }
        accuracy = Double(hits) / Double(n)
    }

    func classify(_ f: [Double], among keys: Set<String>) -> String? {
        guard f.count == scale.count else { return nil }
        return centroids.filter { keys.contains($0.key) }.min { distance(f, $0.mean) < distance(f, $1.mean) }?.key
    }

    private func distance(_ f: [Double], _ c: [Double]) -> Double {
        zip(zip(f, c), scale).reduce(0) { acc, x in
            let d = (x.0.0 - x.0.1) / x.1
            return acc + d * d
        }
    }

    private static let key = "calibrationSessions"

    static func load() -> GazeModel? {
        UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode([Session].self, from: $0) }
            .flatMap { GazeModel(sessions: $0) }
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(sessions), forKey: Self.key)
        UserDefaults.standard.removeObject(forKey: "gazeModel")  // pre-session format, which kept no samples
    }
}

extension NSScreen {
    /// Stable across reboots and rearrangements, unlike the CGDirectDisplayID.
    var uuid: String {
        let id = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "\(id)" }
        return CFUUIDCreateString(nil, u) as String
    }

    /// Top to bottom, then left to right.
    static var ordered: [NSScreen] {
        screens.sorted { $0.frame.maxY != $1.frame.maxY ? $0.frame.maxY > $1.frame.maxY : $0.frame.minX < $1.frame.minX }
    }
}
