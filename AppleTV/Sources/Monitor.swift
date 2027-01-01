import SwiftUI

@MainActor final class Feed: ObservableObject {
    @Published var current: Connection?
    @Published var history: History?
    @Published var statusError: String?
    @Published var historyError = false

    @Published private(set) var notice: OutageNotice?
    private var tracker = OutageTracker()

    func clearAlert() {
        tracker = OutageTracker()
        notice = nil
    }

    func watchStatus() async {
        while !Task.isCancelled {
            do {
                let reading = try await Dish.status()
                try Task.checkCancellation()
                current = reading
                let defaults = UserDefaults.standard
                let delay =
                    (defaults.object(forKey: "alertDelay") as? Int).flatMap(AlertDelay.init(rawValue:)) ?? .five
                notice = tracker.sample(
                    offline: reading.outage, cause: reading.outageCause,
                    at: ProcessInfo.processInfo.systemUptime, delay: delay,
                    recovery: !defaults.bool(forKey: "muteRecovery"))
                statusError = nil
            } catch {
                if Task.isCancelled { return }
                clearAlert()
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
    case settings = "Settings"
    static let ranges = [1, 5, 15]
    var icon: String {
        switch self {
        case .overview: "square.grid.2x2.fill"
        case .traffic: "chart.xyaxis.line"
        case .outages: "exclamationmark.triangle.fill"
        case .dish: "antenna.radiowaves.left.and.right"
        case .sky: "moon.stars.fill"
        case .settings: "gearshape.fill"
        }
    }
}
enum Target: Hashable {
    case page(Page)
    case window(Int)
    case older, newer, refreshSky, pip
    case preference(String)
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
    @StateObject private var floating = FloatingMonitor()
    @StateObject private var feed = Feed()
    @AppStorage("overviewLayout") private var layout = OverviewLayout()
    @State private var testPiP = ProcessInfo.processInfo.environment["STARLINK_START_PIP"] == "1"
    @AppStorage("chartMinutes") private var chartMinutes = 15
    @AppStorage("clockFormat") private var clock = ClockFormat.system
    @State private var page =
        Page(rawValue: UserDefaults.standard.string(forKey: "startupPage") ?? "") ?? .overview
    @State private var interval = UserDefaults.standard.object(forKey: "chartMinutes") as? Int ?? 15
    @State private var offset = 0
    @FocusState private var focus: Target?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                Color.ink
                Image("Horizon").resizable().frame(width: 1920, height: 640)
                    .opacity(page == .overview ? 1 : 0.23)
                VStack(spacing: 0) {
                    header.frame(height: 44).padding(.top, 46)
                    switch page {
                    case .overview: overview
                    case .traffic: traffic
                    case .outages: outages
                    case .dish: Diagnostics(feed: feed)
                    case .sky: SkyView(connection: feed.current, focus: $focus)
                    case .settings: AppSettings(floating: floating, feed: feed, focus: $focus)
                    }
                    Spacer(minLength: 0)
                    bottomBar.frame(height: 100).padding(.bottom, 46)
                }.padding(.horizontal, 88)
                if floating.running {
                    LivePreview(display: floating.display)
                        .frame(
                            width: 234 * CGFloat(floating.style.layout.width)
                                / CGFloat(floating.style.layout.height), height: 234
                        )
                        .opacity(floating.active ? 0 : 1).allowsHitTesting(false)
                        .padding(.top, 158)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .frame(width: 1920, height: 1080)
            .scaleEffect(min(proxy.size.width / 1920, proxy.size.height / 1080))
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .onMoveCommand { direction in
            if direction == .up, case .page = focus {
                if page == .settings { focus = AppSettings.firstControl }
                if page == .sky { focus = .refreshSky }
                if page == .traffic { focus = .window(interval) }
                if page == .outages, let count = feed.history?.events.count, count > 7 {
                    focus = offset + 7 < count ? .older : .newer
                }
            } else if direction == .down, page != .settings {
                focus = .page(page)
            }
        }
        .defaultFocus($focus, .page(page))
        .onChange(of: chartMinutes) { _, newValue in interval = newValue }
        .onAppear {
            switch ProcessInfo.processInfo.environment["STARLINK_TAB"] {
            case "settings": page = .settings
            case "sky": page = .sky
            case "dish": page = .dish
            default: break
            }
            focus = .page(page)
        }
        .onChange(of: focus) { old, target in
            // Keep vertical movement within the active tab even when tvOS
            // resolves the nearest control before delivering the move command.
            switch (old, target) {
            case (.page(.settings), .preference), (.pip, .preference):
                if target != AppSettings.firstControl { focus = AppSettings.firstControl }
            case (.window, .page), (.older, .page), (.newer, .page), (.refreshSky, .page), (.preference, .page),
                (.window, .pip), (.older, .pip), (.newer, .pip), (.refreshSky, .pip), (.preference, .pip):
                if target != .page(page) {
                    focus = .page(page)
                    return
                }
            default: break
            }
            if case .page(let p) = target {
                if page != p { offset = 0 }
                page = p
            }
        }
        .onChange(of: phase) { _, state in
            if state != .active {
                if !floating.running { feed.current = nil }
                feed.history = nil
            }
        }
        .task(id: phase == .active || floating.running) {
            if phase == .active || floating.running {
                await feed.watchStatus()
            } else {
                feed.current = nil
                feed.clearAlert()
            }
        }
        .alert(
            "Picture in Picture",
            isPresented: Binding(get: { floating.failure != nil }, set: { if !$0 { floating.failure = nil } })
        ) {
            Button("OK", role: .cancel) { floating.failure = nil }
        } message: {
            Text(floating.failure ?? "")
        }
        .task(id: phase) {
            if phase == .active && testPiP {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled {
                    testPiP = false
                    floating.toggle(feed: feed)
                }
            }
        }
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
            if let notice = feed.notice { AlertBanner(notice: notice) }
            HStack(spacing: 16) {
                Image("StarlinkLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 284)
                    .accessibilityLabel("Starlink")
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { clock in
                    Text(self.clock.time(clock.date)).font(.system(size: 31, weight: .medium)).monospacedDigit()
                        .fixedSize().opacity(floating.active ? 0 : 1)
                }
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 6) {
            ForEach(Page.allCases, id: \.self) { p in
                barButton(p.rawValue, icon: p.icon, target: .page(p), selected: page == p) {
                    if p == .settings { focus = AppSettings.firstControl } else { page = p }
                }
                .accessibilityIdentifier(p.rawValue)
                .accessibilityAddTraits(page == p ? .isSelected : [])
            }
            // This is an action, so moving focus onto it leaves the current page open.
            barButton(
                floating.active ? "Stop PiP" : "Picture in Picture",
                icon: floating.active ? "pip.exit" : "pip.enter", target: .pip, selected: floating.active
            ) {
                floating.toggle(feed: feed)
            }
            .accessibilityLabel(floating.active ? "Stop Picture in Picture" : "Picture in Picture")
            .accessibilityIdentifier("Floating monitor")
        }.padding(8).tabMaterial()
    }

    private func barButton(
        _ title: String, icon: String, target: Target, selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let focused = focus == target
        return Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 30, weight: .medium)).frame(height: 34)
                Text(title).font(.system(size: 23, weight: .semibold)).lineLimit(1)
            }
            .frame(width: target == .pip ? 232 : 164, height: 84)
            .foregroundStyle(focused ? Color.ink : selected ? Color.aqua : Color.white)
            .background(focused ? Color.white : selected ? Color.aqua.opacity(0.14) : .clear, in: Capsule())
        }.buttonStyle(TabStyle()).focused($focus, equals: target)
            .accessibilityLabel(title)
    }

    var overview: some View {
        let c = feed.current
        let error = feed.statusError
        let tint: Color = c.map { $0.outage ? .amber : .good } ?? .frost
        return VStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 15) {
                    Circle().fill(tint).frame(width: 17, height: 17).shadow(color: tint.opacity(0.65), radius: 10)
                    Text("DISH CONNECTION").font(.system(size: 23, weight: .semibold)).tracking(4).foregroundStyle(
                        tint)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Dish connection")
                .accessibilityValue(
                    c.map { $0.outage ? "Outage" : "Online" } ?? (error == nil ? "Connecting" : "Unavailable"))
                if let c {
                    if c.outage {
                        Text(c.outageCause.map { "Outage  ·  " + $0 } ?? "Outage")
                            .font(.system(size: 36, weight: .semibold)).foregroundStyle(Color.amber)
                    } else {
                        Text("Uptime  \(c.elapsed)").font(.system(size: 34, weight: .medium))
                            .foregroundStyle(Color.frost)
                    }
                } else if let error {
                    Text(error + " Retrying…").font(.system(size: 26)).foregroundStyle(Color.frost).frame(
                        width: 770, alignment: .leading)
                } else {
                    Text("Reading your local dish…").font(.system(size: 30)).foregroundStyle(Color.frost)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 156)
            OverviewMetrics(layout: layout, feed: feed)
            HStack(spacing: 24) {
                TrafficPanel(history: feed.history, minutes: chartMinutes, stale: feed.historyError).frame(
                    width: 976)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Recent outages").font(.system(size: 33, weight: .semibold))
                        Spacer()
                        if feed.historyError { Text("Stale").foregroundStyle(Color.amber).font(.system(size: 24)) }
                    }.padding(.bottom, 12)
                    if let events = feed.history?.events, !events.isEmpty {
                        ForEach(events.prefix(4)) { event in
                            Divider()
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(event.reason).font(.system(size: 28, weight: .medium))
                                    Text(clock.stamp(event.date))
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
            }.frame(height: 448)
        }
    }

    var traffic: some View {
        VStack(spacing: 24) {
            HStack {
                Text("Network traffic").font(.system(size: 52, weight: .semibold))
                Spacer()
                HStack(spacing: 20) {
                    ForEach(Page.ranges, id: \.self) { m in
                        Button("\(m) min") { interval = m }
                            .remoteButton(selected: interval == m, focused: focus == .window(m))
                            .focused($focus, equals: .window(m))
                    }
                }.font(.system(size: 28, weight: .semibold)).controlSize(.small).controlGroup()
            }.frame(height: 88)
            TrafficPanel(history: feed.history, minutes: interval, stale: feed.historyError, detail: true).frame(
                height: 350)
            HStack(spacing: 24) {
                DetailChart(
                    title: "Latency", samples: feed.history?.latency ?? [], color: .good, unit: "ms",
                    minutes: interval)
                DetailChart(
                    title: "Packet loss", samples: feed.history?.loss ?? [], color: .amber, unit: "%",
                    minutes: interval)
            }.frame(height: 296)
        }.padding(.top, 18)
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
                    Text(
                        "Dish log since \(date.formatted(date: .abbreviated, time: .omitted))  \(clock.time(date))"
                    )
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
        }.padding(.top, 18)
    }

    func stamp(_ d: Date) -> String {
        let rounded = Date(timeIntervalSince1970: (d.timeIntervalSince1970 * 1000).rounded() / 1000)
        return clock.stamp(rounded, milliseconds: true)
    }
    func tableRow(_ values: [String], heading: Bool) -> some View {
        HStack(spacing: 10) {
            Text(values[0]).frame(width: 459, alignment: .leading)
            Text(values[1]).frame(width: 459, alignment: .leading)
            Text(values[2]).frame(maxWidth: .infinity, alignment: .leading)
            Text(values[3]).frame(width: 250, alignment: .trailing)
        }.font(.system(size: heading ? 26 : 30, weight: heading ? .semibold : .regular)).monospacedDigit()
            .foregroundStyle(heading ? Color.frost : .white).lineLimit(1).minimumScaleFactor(0.75)
            .frame(height: heading ? 62 : 72)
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

private struct TabStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.94 : 1)
    }
}
extension View {
    @ViewBuilder fileprivate func tabMaterial() -> some View {
        if #available(tvOS 26.0, *) {
            self.glassEffect(.regular, in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
    }
}
