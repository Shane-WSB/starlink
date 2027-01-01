import SwiftUI

@MainActor final class Feed: ObservableObject {
    @Published var current: Connection?
    @Published var history: History?
    @Published var statusError: String?
    @Published var historyError = false

    func watchStatus() async {
        while !Task.isCancelled {
            do {
                let reading = try await Dish.status()
                try Task.checkCancellation()
                current = reading
                statusError = nil
            } catch {
                if Task.isCancelled { return }
                current = nil
                statusError =
                    error is DishError
                    ? "The dish returned an unexpected response."
                    : "Check the local network and access to 192.168.100.1."
            }
            try? await Task.sleep(for: .seconds(3))
        }
    }
    func watchHistory() async {
        while !Task.isCancelled {
            do {
                let reading = try await Dish.history()
                try Task.checkCancellation()
                history = reading
                historyError = false
            } catch {
                if Task.isCancelled { return }
                historyError = true
            }
            try? await Task.sleep(for: .seconds(10))
        }
    }
}

extension Color {
    static let ink = Color(red: 5 / 255, green: 10 / 255, blue: 20 / 255)
    static let frost = Color(red: 0.67, green: 0.75, blue: 0.84)
    static let aqua = Color(red: 0.26, green: 0.83, blue: 1)
    static let lilac = Color(red: 0.71, green: 0.58, blue: 1)
    static let good = Color(red: 0.29, green: 0.94, blue: 0.68)
    static let amber = Color(red: 1, green: 0.72, blue: 0.39)
}
extension View {
    func panel() -> some View {
        background(
            RoundedRectangle(cornerRadius: 30).fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.072, green: 0.113, blue: 0.175).opacity(0.95),
                        Color(red: 0.042, green: 0.071, blue: 0.122).opacity(0.97),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(.white.opacity(0.105), lineWidth: 1.2))
    }
}
func fixed(_ value: Double?, _ places: Int = 1) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%.*f", places, value)
}
enum Page: String, CaseIterable {
    case overview = "Overview"
    case traffic = "Traffic"
    case outages = "Outages"
    case dish = "Dish"
    case sky = "Sky View"
}
enum Target: Hashable {
    case page(Page)
    case window(Int)
    case older, newer, refreshSky
}
extension View {
    @ViewBuilder func remoteButton(selected: Bool = false, focused: Bool = false) -> some View {
        if #available(tvOS 26.0, *) {
            self.buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .tint(selected && !focused ? Color.aqua : nil)
                .accessibilityAddTraits(selected ? .isSelected : [])
        } else {
            self.buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(selected && !focused ? Color.aqua : nil)
                .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    @ViewBuilder func controlGroup() -> some View {
        if #available(tvOS 26.0, *) {
            GlassEffectContainer { self }
        } else {
            self
        }
    }
}

@main struct StarlinkApp: App {
    var body: some Scene {
        WindowGroup { Monitor().preferredColorScheme(.dark) }
            .backgroundTask(.appRefresh(SkyFeed.taskID)) {
                await SkyFeed.shared.refreshIfDue()
            }
    }
}

struct Monitor: View {
    @Environment(\.scenePhase) var phase
    @StateObject private var feed = Feed()
    @State private var page = Page.overview
    @State private var interval = 15
    @State private var offset = 0
    @FocusState private var focus: Target?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                Color.ink
                Image("Horizon").resizable().frame(width: 1920, height: 640)
                    .opacity(page == .overview ? 1 : 0.23)
                VStack(spacing: 0) {
                    header.frame(height: 80).padding(.top, 54)
                    switch page {
                    case .overview: overview
                    case .traffic: traffic
                    case .outages: outages
                    case .dish: Diagnostics(feed: feed)
                    case .sky: SkyView(connection: feed.current, focus: $focus)
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 88)
            }
            .frame(width: 1920, height: 1080)
            .scaleEffect(min(proxy.size.width / 1920, proxy.size.height / 1080))
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .onMoveCommand { direction in
            // The controls sit to the right of the top tabs. Keep vertical moves
            // within the current screen regardless of the remote's focus angle.
            if direction == .down, case .page = focus {
                if page == .sky { focus = .refreshSky }
                if page == .traffic { focus = .window(interval) }
                if page == .outages, let count = feed.history?.events.count, count > 7 {
                    focus = offset + 7 < count ? .older : .newer
                }
            } else if direction == .up {
                focus = .page(page)
            }
        }
        .onAppear {
            if ProcessInfo.processInfo.environment["STARLINK_TAB"] == "sky" { page = .sky }
            focus = .page(page)
        }
        .onChange(of: focus) { old, target in
            if case .page(let p) = target {
                // tvOS may choose the tab geometrically nearest the lower control.
                // Up should always return to the tab owning that control.
                switch old {
                case .window, .older, .newer, .refreshSky:
                    if p != page {
                        focus = .page(page)
                        return
                    }
                default: break
                }
                if page != p { offset = 0 }
                page = p
            }
        }
        .onChange(of: phase) { _, state in
            if state != .active {
                feed.current = nil
                feed.history = nil
            }
        }
        .task(id: phase) { if phase == .active { await feed.watchStatus() } }
        .task(id: phase) { if phase == .active { await feed.watchHistory() } }
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await SkyFeed.shared.refreshIfDue()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    var header: some View {
        ZStack {
            HStack(spacing: 16) {
                Image("StarlinkLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 284)
                    .accessibilityLabel("Starlink")
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { clock in
                    Text(clock.date, style: .time).font(.system(size: 31, weight: .medium)).monospacedDigit()
                        .fixedSize()
                }
            }
            HStack(spacing: 20) {
                ForEach(Page.allCases, id: \.self) { p in
                    Button(p.rawValue) { page = p }
                        .remoteButton(selected: page == p, focused: focus == .page(p))
                        .focused($focus, equals: .page(p)).accessibilityIdentifier(p.rawValue)
                }
            }.font(.system(size: 28, weight: .semibold)).controlSize(.small).controlGroup()
        }
    }

    var overview: some View {
        let c = feed.current
        let error = feed.statusError
        let status = c == nil ? (error == nil ? "Connecting" : "Unavailable") : c!.outage ? "Outage" : "Online"
        let tint: Color = c == nil ? .frost : c!.outage ? .amber : .good
        return VStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 15) {
                    Circle().fill(tint).frame(width: 17, height: 17).shadow(color: tint.opacity(0.65), radius: 10)
                    Text("DISH CONNECTION").font(.system(size: 23, weight: .semibold)).tracking(4).foregroundStyle(
                        tint)
                }
                Text(status).font(.system(size: 105, weight: .semibold)).tracking(-4)
                if let c {
                    Text("Uptime  \(c.elapsed)").font(.system(size: 32, weight: .medium)).foregroundStyle(
                        Color.frost)
                } else if let error {
                    Text(error + " Retrying…").font(.system(size: 26)).foregroundStyle(Color.frost).frame(
                        width: 770, alignment: .leading)
                } else {
                    Text("Reading your local dish…").font(.system(size: 30)).foregroundStyle(Color.frost)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 288)
            HStack(spacing: 0) {
                Metric(
                    label: "Download", icon: "arrow.down", color: .aqua, number: fixed(c?.download, 2),
                    unit: "Mbps")
                separator
                Metric(label: "Upload", icon: "arrow.up", color: .lilac, number: fixed(c?.upload, 2), unit: "Mbps")
                separator
                Metric(
                    label: "Latency", icon: "waveform.path.ecg", color: .good, number: fixed(c?.latency),
                    unit: "ms")
                separator
                Metric(
                    label: "Packet loss", icon: "chart.bar.xaxis", color: .amber, number: fixed(c?.loss, 2),
                    unit: "%")
            }.frame(height: 178).panel()
            HStack(spacing: 24) {
                TrafficPanel(history: feed.history, minutes: 15, stale: feed.historyError).frame(width: 976)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Recent outages").font(.system(size: 33, weight: .semibold))
                        Spacer()
                        if feed.historyError { Text("Stale").foregroundStyle(Color.amber).font(.system(size: 24)) }
                    }.padding(.bottom, 12)
                    if let events = feed.history?.events, !events.isEmpty {
                        ForEach(events.prefix(3)) { event in
                            Divider()
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(event.reason).font(.system(size: 28, weight: .medium))
                                    Text(
                                        event.date.formatted(
                                            .dateTime.month(.abbreviated).day().hour().minute().second())
                                    )
                                    .font(.system(size: 23)).foregroundStyle(Color.frost)
                                }
                                Spacer()
                                Text(event.duration).font(.system(size: 30, weight: .medium)).monospacedDigit()
                            }.frame(maxHeight: .infinity)
                        }
                    } else {
                        EmptyHistory(feed: feed)
                    }
                }.padding(.horizontal, 38).padding(.vertical, 28).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .panel()
            }.frame(height: 366)
        }
    }
    var separator: some View { Rectangle().fill(.white.opacity(0.13)).frame(width: 1, height: 95) }

    var traffic: some View {
        VStack(spacing: 24) {
            HStack {
                Text("Network traffic").font(.system(size: 52, weight: .semibold))
                Spacer()
                HStack(spacing: 20) {
                    ForEach([1, 5, 15], id: \.self) { m in
                        Button("\(m) min") { interval = m }
                            .remoteButton(selected: interval == m, focused: focus == .window(m))
                            .focused($focus, equals: .window(m))
                    }
                }.font(.system(size: 28, weight: .semibold)).controlSize(.small).controlGroup()
            }.frame(height: 88)
            TrafficPanel(history: feed.history, minutes: interval, stale: feed.historyError, detail: true).frame(
                height: 370)
            HStack(spacing: 24) {
                DetailChart(
                    title: "Latency", samples: feed.history?.latency ?? [], color: .good, unit: "ms",
                    minutes: interval)
                DetailChart(
                    title: "Packet loss", samples: feed.history?.loss ?? [], color: .amber, unit: "%",
                    minutes: interval)
            }.frame(height: 304)
        }.padding(.top, 38)
    }

    var outages: some View {
        let events = feed.history?.events ?? []
        let count = events.count
        let start = min(offset, max(0, (count - 1) / 7 * 7))
        let stop = min(start + 7, count)
        return VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Outage history").font(.system(size: 52, weight: .semibold))
                Spacer()
                if count > 0 {
                    Text("\(start+1)–\(stop) of \(count)").font(.system(size: 28)).foregroundStyle(Color.frost)
                        .padding(.trailing, 18)
                }
                if count > 7 {
                    HStack(spacing: 20) {
                        Button("Newer") {
                            offset = max(0, start - 7)
                            if offset == 0 { focus = .older }
                        }
                        .remoteButton().focused($focus, equals: .newer)
                        .disabled(start == 0)
                        Button("Older") {
                            offset = min(start + 7, count - 1)
                            if offset + 7 >= count { focus = .newer }
                        }
                        .remoteButton().focused($focus, equals: .older)
                        .disabled(stop == count)
                    }.font(.system(size: 28, weight: .semibold)).controlSize(.small).controlGroup()
                }
            }.frame(height: 84)
            HStack {
                if feed.current?.outage == true { Text("Outage in progress").foregroundStyle(Color.amber) }
                if feed.historyError {
                    Text("History unavailable. Retrying…").foregroundStyle(Color.amber)
                } else if let date = feed.history?.since {
                    Text("Dish log since \(date.formatted(date:.abbreviated,time:.shortened))")
                }
                Spacer()
                Text("Local time  ·  \(TimeZone.current.abbreviation() ?? TimeZone.current.identifier)")
            }.font(.system(size: 28)).foregroundStyle(Color.frost)
            VStack(spacing: 0) {
                tableRow(["Started", "Ended", "Cause", "Duration"], heading: true)
                if count > 0 {
                    ForEach(events[start..<stop]) { e in
                        Divider()
                        tableRow(
                            [stamp(e.date), stamp(e.date.addingTimeInterval(e.seconds)), e.reason, e.duration],
                            heading: false)
                    }
                } else {
                    EmptyHistory(feed: feed).frame(height: 240)
                }
            }.padding(.horizontal, 40).padding(.vertical, 10).panel()
        }.padding(.top, 38)
    }

    func stamp(_ d: Date) -> String {
        let rounded = Date(timeIntervalSince1970: (d.timeIntervalSince1970 * 1000).rounded() / 1000)
        return rounded.formatted(
            .dateTime.month(.abbreviated).day().hour().minute().second().secondFraction(.fractional(3)))
    }
    func tableRow(_ values: [String], heading: Bool) -> some View {
        HStack(spacing: 10) {
            Text(values[0]).frame(width: 459, alignment: .leading)
            Text(values[1]).frame(width: 459, alignment: .leading)
            Text(values[2]).frame(maxWidth: .infinity, alignment: .leading)
            Text(values[3]).frame(width: 250, alignment: .trailing)
        }.font(.system(size: heading ? 26 : 30, weight: heading ? .semibold : .regular)).monospacedDigit()
            .foregroundStyle(heading ? Color.frost : .white).lineLimit(1).minimumScaleFactor(0.75)
            .frame(height: heading ? 68 : 80)
    }
}
struct EmptyHistory: View {
    @ObservedObject var feed: Feed
    var body: some View {
        Text(
            feed.historyError
                ? "Unable to read the dish log."
                : feed.history == nil ? "Reading history…" : "No completed outages in the dish log."
        )
        .font(.system(size: 28)).foregroundStyle(Color.frost).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
