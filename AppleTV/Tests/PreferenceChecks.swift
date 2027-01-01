import Foundation

@main enum PreferenceChecks {
    static func main() {
        var layout = OverviewLayout()
        layout.set(.upload, at: 0)
        precondition(layout.metrics == [.upload, .download, .latency, .loss])
        layout.set(.power, at: 2)
        precondition(layout.metrics == [.upload, .download, .power, .loss])
        precondition(OverviewLayout(rawValue: layout.rawValue) == layout)
        precondition(OverviewLayout(rawValue: "Download|Upload|Download|Packet loss") == nil)
        precondition(OverviewLayout(rawValue: "Download|Unknown|Latency|GPS satellites") == nil)

        var tracker = OutageTracker()
        func sample(
            _ t: TimeInterval, _ offline: Bool = true, cause: String? = "No downlink", delay: AlertDelay = .five,
            recovery: Bool = true
        ) -> OutageNotice? {
            tracker.sample(offline: offline, cause: offline ? cause : nil, at: t, delay: delay, recovery: recovery)
        }
        precondition(sample(0) == nil && sample(3) == nil)
        precondition(sample(6, false) == nil)
        precondition(sample(9) == nil && sample(12) == nil)
        precondition(sample(15) == .offline("No downlink"))
        precondition(sample(18) == .offline("No downlink"))
        precondition(sample(21, false) == .restored && sample(27, false) == .restored)
        precondition(sample(30, false) == nil)
        precondition(sample(33, cause: "Startup", delay: .immediate) == nil)
        precondition(sample(36, delay: .off) == nil)
        precondition(sample(39, cause: nil, delay: .immediate) == .offline("Connection interrupted"))
        precondition(sample(42, false, recovery: false) == nil)
        precondition(sample(45) == nil && sample(60) == nil)
        precondition(sample(65) == .offline("No downlink"))
        tracker = OutageTracker()
        precondition(sample(68, false) == nil)
        for delay in [AlertDelay.five, .fifteen, .thirty, .sixty] {
            tracker = OutageTracker()
            for second in 0..<delay.rawValue { precondition(sample(Double(second), delay: delay) == nil) }
            precondition(sample(Double(delay.rawValue), delay: delay) == .offline("No downlink"))
        }
        print("Dashboard storage, swaps, outage thresholds, startup, recovery and missing data checks passed.")
    }
}
