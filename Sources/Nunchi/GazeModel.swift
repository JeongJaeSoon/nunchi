import AppKit

/// Calibration samples for one sitting: screen uuid → feature rows.
typealias Session = [String: [[Double]]]

/// k-nearest-neighbour vote over every calibration sample, each feature scaled by its pooled spread within one
/// screen of one session. A per-screen centroid would put the boundary halfway between the screens' centres, which
/// with a taller upper screen lands inside it, so its bottom edge read as the lower screen; neighbours follow the
/// edge samples instead. Sessions taken in different postures simply add samples.
struct GazeModel {
    let sessions: [Session]
    private var samples: [(key: String, f: [Double])] = []
    private var scale: [Double] = []
    private(set) var accuracy = 0.0
    private static let k = 5

    /// Nil unless at least one session covers two screens.
    init?(sessions: [Session]) {
        let usable = sessions.map { $0.filter { $0.value.count >= 15 } }.filter { $0.count >= 2 }
        let groups = usable.flatMap { $0.map { (key: $0.key, rows: $0.value) } }
        guard let dim = groups.first?.rows.first?.count else { return nil }
        self.sessions = usable
        var sq = [Double](repeating: 0, count: dim)
        for g in groups {
            let mean = (0..<dim).map { i in g.rows.map { $0[i] }.reduce(0, +) / Double(g.rows.count) }
            for row in g.rows { for i in 0..<dim { sq[i] += (row[i] - mean[i]) * (row[i] - mean[i]) } }
            samples += g.rows.map { (g.key, $0) }
        }
        scale = sq.map { max(($0 / Double(max(1, samples.count - groups.count))).squareRoot(), 1e-6) }
        // leave-one-out, or every sample would find itself
        let keys = Set(groups.map(\.key))
        let hits = samples.indices.filter { classify(samples[$0].f, among: keys, skipping: $0) == samples[$0].key }.count
        accuracy = Double(hits) / Double(samples.count)
    }

    func classify(_ f: [Double], among keys: Set<String>) -> String? {
        classify(f, among: keys, skipping: nil)
    }

    private func classify(_ f: [Double], among keys: Set<String>, skipping skip: Int?) -> String? {
        guard f.count == scale.count else { return nil }
        let near = samples.indices.lazy.filter { $0 != skip && keys.contains(samples[$0].key) }
            .map { (key: samples[$0].key, d: distance(f, samples[$0].f)) }
            .sorted { $0.d < $1.d }.prefix(Self.k)
        let votes = Dictionary(grouping: near, by: \.key).mapValues(\.count)
        guard let top = votes.values.max() else { return nil }
        // a tie goes to whichever tied screen has the single nearest sample
        return near.first { votes[$0.key] == top }?.key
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
