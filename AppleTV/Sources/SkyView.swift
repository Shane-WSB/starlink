import SwiftUI

struct SkyView: View {
    @AppStorage("clockFormat") private var clock = ClockFormat.system
    let connection: Connection?
    var focus: FocusState<Target?>.Binding
    @Environment(\.scenePhase) private var phase
    @State private var map: SkyMap?
    @State private var mapFailed = false
    @State private var reading: SkyFeed.Reading?
    @State private var confirm = false
    @State private var updating = false
    @State private var failed = false

    var body: some View {
        HStack(spacing: 24) {
            VStack(spacing: 10) {
                HStack {
                    Text("Obstruction map").font(.system(size: 34, weight: .semibold))
                    Spacer()
                    if let map {
                        Text(clock.time(map.readAt)).foregroundStyle(Color.frost)
                    }
                }
                if let map {
                    SkyChart(map: map, connection: connection, passes: reading?.passes ?? [])
                        .accessibilityLabel(map.northUp ? "North up, center overhead" : "Dish-relative map")
                } else {
                    Text(mapFailed ? "Map unavailable. Retrying…" : "Reading the dish…")
                        .foregroundStyle(Color.frost).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                HStack(spacing: 24) {
                    key(.aqua, "Clear")
                    key(.amber, "Weak")
                    key(.red, "Blocked")
                    key(.frost.opacity(0.45), "Unmeasured")
                    key(.white, "Estimated")
                }
            }.padding(34).frame(width: 936).panel()
            VStack(spacing: 22) {
                pointing
                estimates
            }
        }
        .font(.system(size: 25, weight: .medium)).frame(height: 790).padding(.top, 22)
        .task(id: phase) {
            guard phase == .active else {
                map = nil
                return
            }
            while !Task.isCancelled {
                do {
                    let next = try await Dish.sky()
                    try Task.checkCancellation()
                    map = next
                    mapFailed = false
                } catch {
                    if Task.isCancelled { return }
                    map = nil
                    mapFailed = true
                }
                try? await Task.sleep(for: .seconds(15))
            }
        }
        .task(id: phase) {
            guard phase == .active else {
                reading = nil
                return
            }
            while !Task.isCancelled {
                let next = await SkyFeed.shared.read()
                if Task.isCancelled { return }
                reading = next
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .alert("Download orbit data?", isPresented: $confirm) {
            Button("Cancel", role: .cancel) {}
            Button("Download once") {
                updating = true
                failed = false
                Task {
                    do { try await SkyFeed.shared.download() } catch { failed = true }
                    reading = await SkyFeed.shared.read()
                    updating = false
                }
            }
        } message: {
            Text(
                "CelesTrak will see your public IP address. The app downloads the worldwide Starlink catalog. Your location and dish readings stay on this Apple TV."
            )
        }
    }

    func key(_ color: Color, _ name: String) -> some View {
        HStack(spacing: 9) {
            Circle().fill(color).frame(width: 14, height: 14)
            Text(name).foregroundStyle(Color.frost)
        }
    }
    var pointing: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: "scope").foregroundStyle(Color.good)
                Text("Dish pointing").font(.system(size: 33, weight: .semibold))
                Spacer()
                if let blocked = connection?.obstructed {
                    Text("\(fixed(blocked,2))% obstructed").foregroundStyle(Color.frost)
                }
            }
            HStack {
                angle("Azimuth", connection?.azimuth)
                angle("Elevation", connection?.elevation)
            }
        }.padding(34).frame(height: 221).panel()
    }
    func angle(_ label: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).foregroundStyle(Color.frost)
            Text(value.map { fixed($0) + "°" } ?? "Unavailable").font(
                .system(size: value == nil ? 32 : 50, weight: .semibold)
            ).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    var estimates: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Estimated satellites").font(.system(size: 33, weight: .semibold))
                Spacer()
                if let reading, reading.status == nil {
                    Text("\(reading.passes.count) above 25°").foregroundStyle(Color.aqua)
                }
            }
            Text("The dish doesn’t identify its serving satellite.").foregroundStyle(Color.frost)
            if let reading, reading.status == nil, !reading.passes.isEmpty {
                VStack(spacing: 0) {
                    row("Highest overhead", "Azimuth", "Elevation").foregroundStyle(Color.frost)
                    ForEach(Array(reading.passes.prefix(4).enumerated()), id: \.element.id) { index, p in
                        Divider()
                        row("STARLINK-\(p.id)", fixed(p.azimuth, 0) + "°", fixed(p.elevation, 0) + "°")
                            .foregroundStyle(index == 0 ? Color.lilac : .white)
                    }
                }.monospacedDigit()
            } else {
                Spacer()
                Text(reading?.status ?? (reading == nil ? "Loading estimates…" : "No passes above 25°"))
                    .foregroundStyle(Color.frost)
            }
            Spacer(minLength: 0)
            HStack {
                if failed {
                    Text("Refresh failed").foregroundStyle(Color.amber)
                } else if let epoch = reading?.epoch {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Orbit data as of").foregroundStyle(Color.frost)
                        Text(epoch.formatted(.dateTime.month().day()) + "  " + clock.time(epoch))
                    }
                }
                Spacer()
                if let activity = reading?.activity {
                    Text(activity).foregroundStyle(reading?.problem == true ? Color.amber : .good)
                        .font(.system(size: 23, weight: .medium))
                }
                if reading?.canRefresh == true {
                    Button(updating ? "Updating…" : "Refresh orbits") { confirm = true }
                        .font(.system(size: 28, weight: .semibold)).controlSize(.small).remoteButton()
                        .focused(focus, equals: .refreshSky).disabled(updating)
                }
            }
        }.padding(34).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).panel()
    }
    func row(_ name: String, _ az: String, _ el: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(az).frame(width: 150, alignment: .trailing)
            Text(el).frame(width: 170, alignment: .trailing)
        }.frame(height: 51)
    }
}

private struct SkyChart: View {
    let map: SkyMap
    let connection: Connection?
    let passes: [Pass]
    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(center.x, center.y) - 42
            func point(_ az: Double, _ el: Double) -> CGPoint {
                let theta = az * .pi / 180
                let r = radius * (90 - el) / map.radiusDegrees
                return CGPoint(x: center.x + r * sin(theta), y: center.y - r * cos(theta))
            }
            func circle(_ p: CGPoint, _ r: Double) -> Path {
                Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            }
            func line(_ a: CGPoint, _ b: CGPoint, _ color: Color) {
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                ctx.stroke(path, with: .color(color), lineWidth: 1.5)
            }
            let edge = circle(center, radius)
            ctx.fill(edge, with: .color(.frost.opacity(0.12)))
            var clear = Path()
            var weak = Path()
            var blocked = Path()
            let dx = radius * 2 / Double(map.columns)
            let dy = radius * 2 / Double(map.rows)
            for (i, value) in map.samples.enumerated() {
                guard let value else { continue }
                let rect = CGRect(
                    x: center.x - radius + Double(i % map.columns) * dx,
                    y: center.y - radius + Double(i / map.columns) * dy, width: dx + 0.25, height: dy + 0.25)
                if value == 0 {
                    blocked.addRect(rect)
                } else if value < 1 {
                    weak.addRect(rect)
                } else {
                    clear.addRect(rect)
                }
            }
            ctx.fill(
                clear,
                with: .linearGradient(
                    Gradient(colors: [.aqua.opacity(0.66), .aqua.opacity(0.23)]),
                    startPoint: CGPoint(x: center.x, y: 0), endPoint: CGPoint(x: center.x, y: size.height)))
            ctx.fill(weak, with: .color(.amber))
            ctx.fill(blocked, with: .color(.red))
            for i in 1...4 {
                ctx.stroke(
                    circle(center, radius * Double(i) / 4), with: .color(.white.opacity(i == 4 ? 0.48 : 0.26)),
                    lineWidth: 1.5)
            }
            guard map.northUp else {
                ctx.draw(Text("Dish-relative map").foregroundStyle(.white), at: CGPoint(x: center.x, y: 18))
                return
            }
            for (i, label) in ["N", "E", "S", "W"].enumerated() {
                let az = Double(i) * 90
                line(center, point(az, 90 - map.radiusDegrees), .white.opacity(0.28))
                line(center, point(az + 45, 90 - map.radiusDegrees), .white.opacity(0.12))
                ctx.draw(
                    Text(label).font(.system(size: 26, weight: .bold)).foregroundStyle(
                        i == 0 ? Color.aqua : .frost),
                    at: point(az, 90 - map.radiusDegrees * (radius + 24) / radius))
            }
            for (index, p) in passes.enumerated().reversed() where p.elevation >= 90 - map.radiusDegrees {
                let pos = point(p.azimuth, p.elevation)
                let r: Double = index == 0 ? 9 : index < 4 ? 6 : 4
                ctx.fill(circle(pos, r + 2), with: .color(.ink.opacity(0.72)))
                ctx.fill(circle(pos, r), with: .color(index == 0 ? .lilac : .white.opacity(index < 4 ? 1 : 0.86)))
            }
            if let az = connection?.azimuth, let el = connection?.elevation, el >= 90 - map.radiusDegrees {
                let p = point(az, el)
                ctx.stroke(circle(p, 15), with: .color(.ink), lineWidth: 8)
                ctx.stroke(circle(p, 15), with: .color(.good), lineWidth: 4)
                ctx.fill(circle(p, 4), with: .color(.good))
            }
        }
    }
}
