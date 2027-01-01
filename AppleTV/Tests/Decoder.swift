import Foundation

// Offline fixtures use only synthetic timestamps and numeric measurements.
@main enum DecoderTests {
    static func varint(_ x: UInt64) -> [UInt8] {
        var n = x
        var bytes = [UInt8]()
        while n >= 128 {
            bytes.append(UInt8(n & 127) | 128)
            n >>= 7
        }
        return bytes + [UInt8(n)]
    }
    static func field(_ tag: UInt64, _ n: UInt64) -> [UInt8] { varint(tag * 8) + varint(n) }
    static func data(_ tag: UInt64, _ b: [UInt8]) -> [UInt8] { varint(tag * 8 + 2) + varint(UInt64(b.count)) + b }
    static func event(_ code: UInt64, _ duration: UInt64) -> [UInt8] {
        data(1, field(2, code) + field(3, 1_775_000_000_000_000_000) + field(4, duration))
    }
    static func main() throws {
        let zero = data(2004, data(2, field(1, 100)))
        let ok = try Dish.connection(zero)
        precondition(!ok.outage && ok.uptime == 100 && ok.quality == nil && ok.warnings == nil)
        func decimal(_ key: UInt64, _ value: Float) -> [UInt8] {
            var n = value
            return varint(key * 8 + 5) + withUnsafeBytes(of: &n) { Array($0) }
        }
        let west = try Dish.connection(data(2004, data(2, []) + decimal(1011, -1.5) + decimal(1012, 62)))
        precondition(west.azimuth == 358.5 && west.elevation == 62)
        let cells: [Float] = [-1, 0, 0.5, 1]
        let pixels = data(3, cells.withUnsafeBytes { Array($0) })
        let grid = field(1, 2) + field(2, 2) + pixels + decimal(5, 80)
        let sky = try Dish.decodeMap(data(2008, grid + field(6, 1)))
        precondition(sky.northUp && sky.samples == [nil, 0, 0.5, 1])
        let relative = try Dish.decodeMap(data(2008, grid + field(6, 2)))
        precondition(!relative.northUp)
        precondition((try? Dish.decodeMap(data(2008, grid + field(1, 5)))) == nil)
        precondition(ok.hardware == nil && ok.firmware == nil && ok.gpsSatellites == nil)
        let version = data(2, Array("rev4".utf8)) + data(3, Array("1.0".utf8))
        let info = try Dish.connection(data(2004, data(1, version) + data(2, []) + data(1015, field(2, 16))))
        precondition(info.hardware == "rev4" && info.firmware == "1.0" && info.gpsSatellites == 16)
        let watts: [Float] = [30, .nan, -1, 40, 50]
        let readings = data(1012, watts.withUnsafeBytes { Array($0) })
        let power = try Dish.decodeHistory(data(2006, field(1, 5) + readings))
        precondition(power.averageWatts == 40)
        let partial = try Dish.decodeHistory(data(2006, field(1, 2) + readings))
        precondition(partial.averageWatts == 30)
        let offline = try Dish.connection(data(2004, data(2, []) + data(1014, [])))
        precondition(offline.outage && offline.outageCause == nil)
        let startup = try Dish.connection(data(2004, data(2, []) + data(1014, field(2, 2))))
        precondition(startup.outageCause == "Startup")
        let downlink = try Dish.connection(data(2004, data(2, []) + data(1014, field(2, 8))))
        precondition(downlink.outageCause == "No downlink")
        let completed = event(8, 420_007_820)
        let log =
            completed + completed + event(12, 500_000_000) + event(9, 0) + event(6, UInt64.max)
            + field(3, 1_775_000_002_000_000_000)
        let samples: [Float] = [0.25, 0.5, 0.75, 1]
        let packet = field(1, 6) + data(1001, samples.withUnsafeBytes { Array($0) }) + data(1011, log)
        let history = try Dish.decodeHistory(data(2006, packet))
        precondition(history.averageWatts == nil)
        precondition(history.loss == [75, 100, 25, 50])
        precondition(history.events.count == 1 && history.events[0].reason == "No downlink")
        precondition(history.events[0].duration == "420 ms")
        let trailer = Array("grpc-status: 0\r\n".utf8)
        let frame: [UInt8] = [0, 0, 0, 0, 1, 42, 128, 0, 0, 0, UInt8(trailer.count)] + trailer
        let message = try Dish.frame(frame)
        precondition(message == [42])
        for i in 0..<frame.count { precondition((try? Dish.frame(Array(frame.prefix(i)))) == nil) }
        for malformed: [UInt8] in [[0], [10, 12], Array(repeating: 255, count: 16), [13, 0, 1]] {
            precondition((try? Dish.connection(malformed)) == nil)
        }
        print("Status, event filters, ring buffer and malformed frame checks passed.")
    }
}
