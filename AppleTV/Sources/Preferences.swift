import Foundation

enum AlertDelay: Int, CaseIterable {
    case off = -1
    case immediate = 0
    case five = 5
    case fifteen = 15
    case thirty = 30
    case sixty = 60
    var label: String {
        switch self {
        case .off: "Off"
        case .immediate: "Immediately"
        default: "\(rawValue) sec"
        }
    }
}

enum OutageNotice: Equatable, Sendable {
    case offline(String)
    case restored
}

// Count consecutive observations only. Pauses and missing readings are unknown,
// never evidence of either an outage or recovery.
struct OutageTracker {
    private var first: TimeInterval?
    private var previous: TimeInterval?
    private var alerted = false
    private var recoveryEnd: TimeInterval?

    mutating func sample(offline: Bool, cause: String?, at now: TimeInterval, delay: AlertDelay, recovery: Bool)
        -> OutageNotice?
    {
        if let previous, now < previous || now - previous > 10 { self = Self() }
        guard delay != .off, cause != "Startup" else {
            self = Self()
            return nil
        }
        previous = now
        if offline {
            recoveryEnd = nil
            if first == nil { first = now }
            guard now - (first ?? now) >= Double(delay.rawValue) else { return nil }
            alerted = true
            return .offline(cause ?? "Connection interrupted")
        }
        if alerted && recovery { recoveryEnd = now + 8 }
        first = nil
        alerted = false
        guard recovery, let end = recoveryEnd, now < end else {
            recoveryEnd = nil
            return nil
        }
        return .restored
    }
}

enum ReadingKind: String, CaseIterable {
    case download = "Download"
    case upload = "Upload"
    case latency = "Latency"
    case loss = "Packet loss"
    case quality = "Signal quality"
    case obstruction = "Obstructed sky"
    case power = "Avg. power"
    case gps = "GPS satellites"
}

struct OverviewLayout: RawRepresentable, Equatable {
    private(set) var metrics: [ReadingKind] = [.download, .upload, .latency, .loss]
    init() {}
    init?(rawValue: String) {
        let parts = rawValue.components(separatedBy: "|")
        let choices = parts.compactMap(ReadingKind.init(rawValue:))
        guard parts.count == 4, Set(choices).count == 4 else { return nil }
        metrics = choices
    }
    var rawValue: String { metrics.map(\.rawValue).joined(separator: "|") }
    mutating func set(_ metric: ReadingKind, at index: Int) {
        if let oldIndex = metrics.firstIndex(of: metric) {
            metrics.swapAt(oldIndex, index)
        } else {
            metrics[index] = metric
        }
    }
}
