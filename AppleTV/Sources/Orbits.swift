import Foundation

private let rad = Double.pi / 180
private let day = 86400.0

struct Observer {
    let latitude, longitude: Double
    init?(_ text: String) {
        let fields = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ",")
        guard fields.count == 2, let lat = Double(fields[0]), let lon = Double(fields[1]),
            abs(lat) <= 90, abs(lon) <= 180
        else { return nil }
        latitude = lat * rad
        longitude = lon * rad
    }
}

struct Pass: Identifiable {
    let id: String
    let azimuth, elevation: Double
}

// Short-term estimates for low-eccentricity orbits only. Public mean elements,
// Kepler propagation and secular J2 precession. This is not a link assignment.
struct OrbitCatalog {
    private struct Orbit {
        let name: String
        let epoch, motion, eccentricity, inclination, node, periapsis, anomaly, drift: Double
    }
    private let orbits: [Orbit]
    let epoch: Date
    static let lifetime = 3 * day
    func usable(at now: Date) -> Bool { abs(now.timeIntervalSince(epoch)) < Self.lifetime }

    init?(_ data: Data) {
        guard data.count < 8_000_000, let csv = String(data: data, encoding: .utf8) else { return nil }
        let lines = csv.split(whereSeparator: \.isNewline)
        guard let header = lines.first,
            header.hasPrefix(
                "OBJECT_NAME,OBJECT_ID,EPOCH,MEAN_MOTION,ECCENTRICITY,INCLINATION,RA_OF_ASC_NODE,ARG_OF_PERICENTER,MEAN_ANOMALY,"
            )
        else { return nil }
        let dateParser = Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .gmt)
        var entries = [Orbit]()
        for line in lines.dropFirst() {
            let f = line.split(separator: ",", omittingEmptySubsequences: false)
            guard f.count > 8, f[0].hasPrefix("STARLINK-"), let number = Int(f[0].dropFirst(9)), number > 0,
                let date = try? dateParser.parse(String(f[2]) + "Z"),
                let n = Double(f[3]), (13...17).contains(n),
                let e = Double(f[4]), (0..<0.03).contains(e),
                let i = Double(f[5]), (0...180).contains(i), let node = Double(f[6]),
                let w = Double(f[7]), let m = Double(f[8]),
                [node, w, m].allSatisfy({ (0...360).contains($0) })
            else { continue }
            let dot = f.count > 15 && header.contains(",BSTAR,MEAN_MOTION_DOT,") ? Double(f[15]) ?? 0 : 0
            entries.append(
                Orbit(
                    name: String(number), epoch: date.timeIntervalSince1970,
                    motion: n * 2 * .pi / day, eccentricity: e, inclination: i * rad,
                    node: node * rad, periapsis: w * rad, anomaly: m * rad,
                    drift: abs(dot) < 0.1 ? dot * 2 * .pi / (day * day) : 0))
        }
        guard !entries.isEmpty else { return nil }
        orbits = entries
        epoch = Date(timeIntervalSince1970: entries.map(\.epoch).sorted()[entries.count / 2])
    }

    func passes(over site: Observer, at now: Date) -> [Pass] {
        guard usable(at: now) else { return [] }
        let t = now.timeIntervalSince1970
        let days = t / day - 10957.5
        let sidereal = (280.46061837 + 360.98564736629 * days).truncatingRemainder(dividingBy: 360)
        let angle = sidereal * rad + site.longitude
        let ca = cos(angle)
        let sa = sin(angle)
        let cl = cos(site.latitude)
        let sl = sin(site.latitude)
        let normal = 6378.137 / sqrt(1 - 0.00669438 * sl * sl)
        let rho = normal * cl
        let height = normal * (1 - 0.00669438) * sl
        var result = [Pass]()
        for o in orbits {
            let dt = t - o.epoch
            guard abs(dt) < Self.lifetime else { continue }
            let e = o.eccentricity
            let ci = cos(o.inclination)
            let a = pow(398600.44 / (o.motion * o.motion), 1.0 / 3)
            let p = a * (1 - e * e)
            let j2 = 0.75 * 0.00108263 * pow(6378.137 / p, 2)
            let rotation = j2 * o.motion * dt
            let node = o.node - 2 * rotation * ci
            let w = o.periapsis + rotation * (5 * ci * ci - 1)
            let mean = o.anomaly + (o.motion + o.drift * dt) * dt
            var eccentric = mean
            for _ in 0..<4 { eccentric = mean + e * sin(eccentric) }
            let x = a * (cos(eccentric) - e)
            let y = a * sqrt(1 - e * e) * sin(eccentric)
            let along = x * cos(w) - y * sin(w)
            let across = y * cos(w) + x * sin(w)
            let px = along * cos(node) - across * ci * sin(node)
            let py = along * sin(node) + across * ci * cos(node)
            let dz = across * sin(o.inclination) - height
            let horizontal = px * ca + py * sa - rho
            let up = horizontal * cl + dz * sl
            guard up > 0 else { continue }
            let east = -px * sa + py * ca
            let north = dz * cl - horizontal * sl
            let elevation = atan2(up, hypot(east, north)) / rad
            if elevation >= 25 {
                let az = (atan2(east, north) / rad + 360).truncatingRemainder(dividingBy: 360)
                result.append(Pass(id: o.name, azimuth: az, elevation: elevation))
            }
        }
        return result.sorted { $0.elevation > $1.elevation }
    }
}
