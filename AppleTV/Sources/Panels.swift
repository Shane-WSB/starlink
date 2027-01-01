import SwiftUI

struct Metric: View {
    let label: String
    let icon: String
    let color: Color
    let number: String
    let unit: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(color).font(.system(size: 27, weight: .bold))
                Text(label).foregroundStyle(Color.frost).font(.system(size: 28, weight: .medium))
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(number).font(.system(size: 56, weight: .semibold)).monospacedDigit()
                Text(unit).font(.system(size: 28, weight: .medium)).foregroundStyle(Color.frost)
            }.lineLimit(1).minimumScaleFactor(0.74)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 42)
            .accessibilityElement(children: .combine)
    }
}

struct TrafficPanel: View {
    let history: History?
    let minutes: Int
    let stale: Bool
    var detail = false
    var body: some View {
        VStack(spacing: 24) {
            HStack(spacing: 26) {
                Text(detail ? "Throughput" : "Traffic").font(.system(size: 33, weight: .semibold))
                if stale { Text("Stale").foregroundStyle(Color.amber).font(.system(size: 24)) }
                Spacer()
                key(.aqua, "Download")
                key(.lilac, "Upload")
            }
            if let h = history {
                Plot(series: [h.download, h.upload], colors: [.aqua, .lilac], unit: "Mbps", minutes: minutes)
            } else {
                Text(stale ? "Traffic history unavailable" : "Reading traffic…").font(.system(size: 27))
                    .foregroundStyle(Color.frost).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.padding(.horizontal, 38).padding(.vertical, 28).panel()
    }
    func key(_ c: Color, _ text: String) -> some View {
        HStack(spacing: 10) {
            Circle().fill(c).frame(width: 13, height: 13)
            Text(text).foregroundStyle(Color.frost).font(.system(size: 24, weight: .medium))
        }
    }
}

struct DetailChart: View {
    let title: String
    let samples: [Double?]
    let color: Color
    let unit: String
    let minutes: Int
    var body: some View {
        let v = samples.suffix(minutes * 60).compactMap { $0 }
        return VStack(spacing: 18) {
            HStack {
                Text(title).font(.system(size: 32, weight: .semibold))
                Spacer()
                Text("Avg  " + fixed(v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)) + " " + unit)
                    .font(.system(size: 26)).foregroundStyle(color)
            }
            Plot(series: [samples], colors: [color], unit: unit, minutes: minutes)
        }.padding(.horizontal, 38).padding(.vertical, 28).panel()
    }
}

struct Plot: View {
    let series: [[Double?]]
    let colors: [Color]
    let unit: String
    let minutes: Int
    var body: some View {
        let count = minutes * 60
        let visible = series.map { Array($0.suffix(count)) }
        let peak = visible.flatMap { $0 }.compactMap { $0 }.max() ?? 0
        let pow10 = pow(10.0, floor(log10(max(peak, 1))))
        let cap = ceil(max(peak, 1) / pow10 * 2) * pow10 / 2
        return Canvas { context, size in
            let w = size.width
            let h = size.height - 57
            func label(_ string: String, _ x: CGFloat, _ y: CGFloat, _ anchor: UnitPoint) {
                context.draw(
                    Text(string).font(.system(size: 22, weight: .medium)).foregroundColor(.frost),
                    at: CGPoint(x: x, y: y), anchor: anchor)
            }
            let left: CGFloat = unit == "Mbps" ? 143 : 104
            for level in 0...2 {
                let y = 15 + h * (1 - Double(level) / 2)
                let n = cap * Double(level) / 2
                let text = fixed(n, n == floor(n) ? 0 : 1)
                label(text + (level == 2 ? " " + unit : ""), 0, y, .leading)
                var path = Path()
                path.move(to: CGPoint(x: left, y: y))
                path.addLine(to: CGPoint(x: w, y: y))
                context.stroke(
                    path, with: .color(.white.opacity(0.15)),
                    style: StrokeStyle(lineWidth: 1.5, dash: level == 0 ? [] : [5, 7]))
            }
            for index in 0...3 {
                let seconds = count * (3 - index) / 3
                let name = index == 3 ? "Now" : seconds % 60 == 0 ? "\(seconds/60)m" : "\(seconds)s"
                label(
                    name, left + (w - left) * Double(index) / 3, size.height,
                    index == 0 ? .bottomLeading : index == 3 ? .bottomTrailing : .bottom)
            }
            for (idx, values) in visible.enumerated() {
                let color = colors[idx]
                var points = [CGPoint]()
                func drawSegment() {
                    guard let first = points.first, let last = points.last else { return }
                    var path = Path()
                    path.addLines(points)
                    var fill = path
                    fill.addLine(to: CGPoint(x: last.x, y: 15 + h))
                    fill.addLine(to: CGPoint(x: first.x, y: 15 + h))
                    fill.closeSubpath()
                    context.fill(
                        fill,
                        with: .linearGradient(
                            Gradient(colors: [color.opacity(0.33), color.opacity(0.025)]), startPoint: .zero,
                            endPoint: CGPoint(x: 0, y: h)))
                    context.stroke(
                        path, with: .color(color),
                        style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    points.removeAll(keepingCapacity: true)
                }
                for (i, v) in values.enumerated() {
                    guard let v else {
                        drawSegment()
                        continue
                    }
                    points.append(
                        CGPoint(
                            x: left + (w - left) * Double(i + count - values.count) / Double(count - 1),
                            y: 15 + h * (1 - v / cap)))
                }
                drawSegment()
            }
        }.accessibilityLabel("Past \(minutes) minutes, peak \(fixed(peak)) \(unit)")
    }
}

struct Diagnostics: View {
    @ObservedObject var feed: Feed
    var body: some View {
        let c = feed.current
        return VStack(alignment: .leading, spacing: 28) {
            Text("Dish health").font(.system(size: 52, weight: .semibold)).frame(height: 84)
            HStack(alignment: .top, spacing: 26) {
                VStack(spacing: 0) {
                    row("Connection", c.map { $0.outage ? "Outage" : "Online" } ?? "Unavailable")
                    row("Uptime", c?.elapsed ?? "—")
                    row("Signal quality", fixed(c?.quality) + "%")
                    row("Obstructed sky", fixed(c?.obstructed, 2) + "%")
                    row("Ethernet", c.map { "\($0.ethernet) Mbps" } ?? "—")
                    row("Heater", c?.heating.map { $0 ? "Heating" : "Off" } ?? "—")
                    row("Obstruction", c?.blocked.map { $0 ? "Blocked" : "Clear" } ?? "—", last: true)
                }.padding(.horizontal, 42).padding(.vertical, 14).panel()
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        Label("Alerts", systemImage: "exclamationmark.triangle").font(
                            .system(size: 34, weight: .semibold))
                        if let warnings = c?.warnings {
                            if warnings.isEmpty {
                                Text("No active alerts").foregroundStyle(Color.good)
                            } else {
                                Text(warnings.joined(separator: " · ")).foregroundStyle(Color.amber)
                            }
                        } else {
                            Text("Alert status unavailable").foregroundStyle(Color.frost)
                        }
                    }.font(.system(size: 30)).frame(maxWidth: .infinity, alignment: .leading).padding(40).panel()
                    VStack(alignment: .leading, spacing: 14) {
                        Label("Local connection", systemImage: "network").font(
                            .system(size: 34, weight: .semibold))
                        Text("192.168.100.1").font(.system(size: 32)).monospacedDigit()
                        Text(
                            feed.statusError
                                ?? "Reads directly from the dish. No cloud account or internet speed test is used."
                        )
                        .foregroundStyle(Color.frost).font(.system(size: 28)).fixedSize(
                            horizontal: false, vertical: true)
                        if let date = c?.readAt {
                            Text("Last reading  " + date.formatted(date: .omitted, time: .standard))
                                .foregroundStyle(Color.frost).font(.system(size: 26))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(40).panel()
                }
            }
        }.padding(.top, 38)
    }
    func row(_ name: String, _ value: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(name).foregroundStyle(Color.frost)
                Spacer()
                Text(value).fontWeight(.medium)
            }.font(.system(size: 31)).frame(height: 91)
            if !last { Divider() }
        }
    }
}
