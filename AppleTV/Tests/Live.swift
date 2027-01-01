import Foundation

@main enum Live {
    static func main() async throws {
        let map = try await Dish.sky()
        print(
            "Map", map.rows, map.columns, "north up", map.northUp, "measured", map.samples.compactMap { $0 }.count)
        async let c = Dish.status()
        async let log = Dish.history()
        let (s, h) = try await (c, log)
        print("Dish", s.azimuth as Any, s.elevation as Any)
        print(
            "Outage:", s.outage, "Mbps:", s.download, s.upload, "latency:", s.latency ?? -1, "uptime:", s.elapsed)
        print(
            "Hardware", s.hardware ?? "—", "Firmware", s.firmware ?? "—", "GPS", s.gpsSatellites as Any,
            "Avg watts", h.averageWatts as Any, "samples", h.power.count)
        print("History:", h.download.count, h.upload.count, h.loss.count, h.latency.count)
        print("Last download samples:", h.download.suffix(3))
        print("Completed events:", h.events.count, h.events.first?.duration ?? "none", h.since as Any)
        precondition(h.download.count > 0 && h.upload.count == h.download.count)
    }
}
