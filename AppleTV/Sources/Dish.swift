import Foundation

enum DishError: Error { case invalid, unsupported, unavailable }

struct Connection {
    let hardware, firmware: String?
    let gpsSatellites: Int?
    let uptime: Int
    let outage: Bool
    let outageCause: String?
    let download, upload, loss: Double
    let latency, quality, obstructed: Double?
    let ethernet: Int
    let heating, blocked: Bool?
    let warnings: [String]?
    let azimuth, elevation: Double?
    let readAt: Date

    var elapsed: String {
        let days = uptime / 86400
        return (days > 0 ? "\(days)d " : "") + "\(uptime / 3600 % 24)h \(uptime / 60 % 60)m"
    }
}

struct Interruption: Identifiable {
    let id: UInt64
    let length: UInt64
    let reason: String
    var date: Date { Date(timeIntervalSince1970: Double(id) / 1e9) }
    var seconds: Double { Double(length) / 1e9 }
    var duration: String {
        if seconds < 1 { return String(format: "%.0f ms", seconds * 1000) }
        if seconds < 60 { return String(format: "%.3f s", seconds) }
        let tenths = Int((seconds * 10).rounded())
        return String(format: "%dm %04.1fs", tenths / 600, Double(tenths % 600) / 10)
    }
}

struct History {
    let download, upload, latency, loss: [Double?]
    let power: [Double?]
    var averageWatts: Double? {
        let samples = power.suffix(900).compactMap { $0 }
        guard !samples.isEmpty else { return nil }
        return samples.reduce(0, +) / Double(samples.count)
    }
    let events: [Interruption]
    let since: Date?
    let readAt: Date
}

struct SkyMap {
    let rows, columns: Int
    let samples: [Double?]
    let radiusDegrees: Double
    let northUp: Bool
    let readAt = Date()
}

// Skip unrequested payloads, including identifiers and location.
private struct Message {
    var integers: [Int: UInt64] = [:]
    var floats: [Int: Double] = [:]
    var chunks: [Int: [[UInt8]]] = [:]

    init(_ bytes: [UInt8], keep: Set<Int>) throws {
        var i = 0
        func number() throws -> UInt64 {
            var n: UInt64 = 0
            for shift in stride(from: 0, through: 63, by: 7) {
                guard i < bytes.count else { throw DishError.invalid }
                let b = bytes[i]
                i += 1
                guard shift < 63 || b <= 1 else { throw DishError.invalid }
                n |= UInt64(b & 127) << shift
                if b < 128 { return n }
            }
            throw DishError.invalid
        }
        while i < bytes.count {
            let tag = try number()
            guard tag >= 8, tag <= UInt32.max else { throw DishError.invalid }
            let key = Int(tag >> 3)
            switch tag & 7 {
            case 0:
                let v = try number()
                if keep.contains(key) { integers[key] = v }
            case 1: i += 8
            case 2:
                let n = try number()
                guard n <= bytes.count - i else { throw DishError.invalid }
                if keep.contains(key) { chunks[key, default: []].append(Array(bytes[i..<i + Int(n)])) }
                i += Int(n)
            case 5:
                guard i + 4 <= bytes.count else { throw DishError.invalid }
                if keep.contains(key) { floats[key] = Self.float(bytes, i, signed: key == 1011) }
                i += 4
            default: throw DishError.invalid
            }
            guard i <= bytes.count else { throw DishError.invalid }
        }
    }

    static func float(_ b: [UInt8], _ i: Int, signed: Bool = false) -> Double? {
        let bits = (0..<4).reduce(UInt32(0)) { $0 | (UInt32(b[i + $1]) << ($1 * 8)) }
        let value = Double(Float(bitPattern: bits))
        return value.isFinite && (signed || value >= 0) ? value : nil
    }
    func text(_ key: Int) -> String? {
        guard let raw = chunks[key]?.first, !raw.isEmpty, raw.count <= 256 else { return nil }
        return String(bytes: raw, encoding: .utf8)
    }
    func nested(_ key: Int, _ keep: Set<Int>) throws -> Message? {
        try chunks[key]?.first.map { try Message($0, keep: keep) }
    }
    func flag(_ key: Int) -> Bool { integers[key, default: 0] != 0 }
    func samples(_ key: Int, factor: Double, current: UInt64) throws -> [Double?] {
        guard let parts = chunks[key] else { return [] }
        let raw = parts.flatMap { $0 }
        guard !raw.isEmpty, raw.count % 4 == 0 else { throw DishError.invalid }
        let capacity = raw.count / 4
        let count = Int(min(current, UInt64(capacity)))
        let start = Int(current % UInt64(capacity))
        return (0..<count).map { idx in
            let slot = (start + capacity - count + idx) % capacity
            return Self.float(raw, slot * 4).map { $0 * factor }
        }
    }
}

struct Dish {
    // The only destination for dish queries. No redirects, cookies, credentials, or third-party services.
    private static let endpoint = URL(string: "http://192.168.100.1:9201/SpaceX.API.Device.Device/Handle")!
    private final class LocalOnly: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) { completionHandler(nil) }
    }
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.urlCredentialStorage = nil
        c.timeoutIntervalForRequest = 4
        c.timeoutIntervalForResource = 6
        return URLSession(configuration: c, delegate: LocalOnly(), delegateQueue: nil)
    }()
    enum Query: Int {
        case status = 1004
        case history = 1007
        case sky = 2008
    }
    private static func call(_ op: Query) async throws -> [UInt8] {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/grpc-web+proto", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "X-Grpc-Web")
        // Each allowed request has a two-byte protobuf tag and an empty body.
        let tag = op.rawValue * 8 + 2
        request.httpBody = Data([0, 0, 0, 0, 3, UInt8(tag & 127) | 128, UInt8(tag >> 7), 0])
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw DishError.unavailable }
        return try frame([UInt8](data))
    }
    static func frame(_ bytes: [UInt8]) throws -> [UInt8] {
        guard bytes.count >= 10, bytes.count <= 2_000_000, bytes[0] == 0 else { throw DishError.invalid }
        func size(_ pos: Int) -> Int { bytes[pos + 1...pos + 4].reduce(0) { $0 * 256 + Int($1) } }
        let end = 5 + size(0)
        guard end + 5 <= bytes.count, bytes[end] == 128, end + 5 + size(end) == bytes.count else {
            throw DishError.invalid
        }
        let trailers = String(decoding: bytes[(end + 5)...], as: UTF8.self).lowercased()
        guard trailers.components(separatedBy: "\r\n").contains("grpc-status: 0") else {
            throw DishError.unsupported
        }
        return Array(bytes[5..<end])
    }
    static func status() async throws -> Connection { try await connection(call(.status)) }
    static func history() async throws -> History { try await decodeHistory(call(.history)) }

    static func sky() async throws -> SkyMap { try await decodeMap(call(.sky)) }
    static func decodeMap(_ bytes: [UInt8]) throws -> SkyMap {
        let root = try Message(bytes, keep: [2008])
        guard let map = try root.nested(2008, [1, 2, 3, 5, 6]),
            let rows = map.integers[1], let cols = map.integers[2],
            (1...512).contains(rows), (1...512).contains(cols),
            let raw = map.chunks[3]?.flatMap({ $0 }), raw.count == Int(rows * cols * 4),
            let radius = map.floats[5], radius > 0, radius <= 90
        else { throw DishError.invalid }
        let values = stride(from: 0, to: raw.count, by: 4).map { Message.float(raw, $0) }
        return SkyMap(
            rows: Int(rows), columns: Int(cols), samples: values, radiusDegrees: radius,
            northUp: map.integers[6] == 1)
    }

    static func connection(_ bytes: [UInt8]) throws -> Connection {
        let root = try Message(bytes, keep: [2004])
        guard
            let s = try root.nested(
                2004, [1, 2, 1003, 1004, 1005, 1007, 1008, 1009, 1011, 1012, 1014, 1015, 1016, 1057]),
            let state = try s.nested(2, [1])
        else { throw DishError.unsupported }
        let interruption = try s.nested(1014, [2])
        let cause = interruption?.integers[2].flatMap { reasons[Int(clamping: $0)] }
        let info = try s.nested(1, [2, 3])
        let gps = try s.nested(1015, [2])
        let o = try s.nested(1004, [1, 5, 11])
        let alerts = [
            1: "Motor stuck", 2: "Thermal shutdown", 3: "Thermal throttling", 5: "Mast tilted", 6: "Slow Ethernet",
            10: "Power supply throttling", 18: "Slow Ethernet", 20: "Water detected", 23: "No Ethernet",
        ]
        let a = try s.nested(1005, Set(alerts.keys).union([9]))
        return Connection(
            hardware: info?.text(2), firmware: info?.text(3),
            gpsSatellites: gps?.integers[2].flatMap(Int.init(exactly:)),
            uptime: Int(clamping: state.integers[1] ?? 0), outage: interruption != nil, outageCause: cause,
            download: (s.floats[1007] ?? 0) / 1e6, upload: (s.floats[1008] ?? 0) / 1e6,
            loss: (s.floats[1003] ?? 0) * 100,
            latency: s.floats[1009], quality: s.floats[1057].map { $0 * 100 },
            obstructed: o?.flag(11) == true ? (o?.floats[1] ?? 0) * 100 : nil,
            ethernet: Int(clamping: s.integers[1016] ?? 0), heating: a?.flag(9), blocked: o?.flag(5),
            warnings: a.map { m in Set(alerts.compactMap { m.flag($0.key) ? $0.value : nil }).sorted() },
            azimuth: s.floats[1011].map { ($0 + 360).truncatingRemainder(dividingBy: 360) },
            elevation: s.floats[1012].flatMap { $0 <= 90 ? $0 : nil },
            readAt: Date())
    }
    static let reasons = [
        1: "Unknown", 2: "Startup", 3: "Stowed", 4: "Thermal shutdown", 5: "No schedule", 6: "No satellites",
        7: "Obstructed", 8: "No downlink", 9: "No ping replies", 10: "Sleeping", 11: "Motion restriction",
        19: "Sky search", 50: "Radio disabled",
    ]
    static func decodeHistory(_ bytes: [UInt8]) throws -> History {
        let root = try Message(bytes, keep: [2006])
        guard let h = try root.nested(2006, [1, 1001, 1002, 1003, 1004, 1011, 1012]) else {
            throw DishError.unsupported
        }
        let current = h.integers[1] ?? 0
        let log = try h.nested(1011, [1, 2, 3])
        let now = log?.integers[3] ?? 0
        var events = [UInt64: Interruption]()
        for event in log?.chunks[1] ?? [] {
            let e = try Message(event, keep: [2, 3, 4])
            guard let code = e.integers[2], let reason = reasons[Int(clamping: code)],
                let start = e.integers[3], start > 0, start <= now,
                let length = e.integers[4], length > 0, length <= now - start
            else { continue }
            events[start] = Interruption(id: start, length: length, reason: reason)
        }
        return try History(
            download: h.samples(1003, factor: 1e-6, current: current),
            upload: h.samples(1004, factor: 1e-6, current: current),
            latency: h.samples(1002, factor: 1, current: current),
            loss: h.samples(1001, factor: 100, current: current),
            power: h.samples(1012, factor: 1, current: current),
            events: events.values.sorted { $0.id > $1.id },
            since: log?.integers[2].map { Date(timeIntervalSince1970: Double($0) / 1e9) }, readAt: Date())
    }
}
