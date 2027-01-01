import SwiftUI

enum ClockFormat: String, CaseIterable {
    case system = "Automatic"
    case twelve = "12-hour"
    case twentyFour = "24-hour"

    func time(_ date: Date, seconds: Bool = false, milliseconds: Bool = false) -> String {
        let withSeconds = seconds || milliseconds
        if self == .system {
            let style = Date.FormatStyle.dateTime.hour().minute()
            if milliseconds { return date.formatted(style.second().secondFraction(.fractional(3))) }
            return date.formatted(withSeconds ? style.second() : style)
        }
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        let hour = parts.hour ?? 0
        var text = self == .twelve ? String((hour + 11) % 12 + 1) : String(format: "%02d", hour)
        text += String(format: ":%02d", parts.minute ?? 0)
        if withSeconds { text += String(format: ":%02d", parts.second ?? 0) }
        if milliseconds {
            text += String(format: ".%03d", Int((date.timeIntervalSince1970 * 1000).rounded()) % 1000)
        }
        if self == .twelve { text += hour < 12 ? " AM" : " PM" }
        return text
    }
    func stamp(_ date: Date, milliseconds: Bool = false) -> String {
        date.formatted(.dateTime.month(.abbreviated).day()) + "  "
            + time(date, seconds: true, milliseconds: milliseconds)
    }
}

struct AppSettings: View {
    @ObservedObject var floating: FloatingMonitor
    @ObservedObject var feed: Feed
    @AppStorage("startupPage") private var startup = Page.overview
    @AppStorage("chartMinutes") private var minutes = 15
    @AppStorage("clockFormat") private var clock = ClockFormat.system
    var focus: FocusState<Target?>.Binding
    @AppStorage("overviewLayout") private var layout = OverviewLayout()
    @AppStorage("alertDelay") private var delay = AlertDelay.five
    private enum Detail: String, Identifiable {
        var id: Self { self }
        case pip = "Customize"
        case dashboard = "Edit metrics"
        case alerts = "Edit alerts"
    }
    @State private var detail: Detail?
    @State private var lastDetail = Detail.pip
    static let versionLabel: String = {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "Version \(version) (\(build))"
    }()

    static let firstControl = Target.preference(Detail.pip.rawValue)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Settings").font(.system(size: 52, weight: .semibold))
                Spacer()
                Text("Changes save automatically on this Apple TV.").font(.system(size: 27)).foregroundStyle(
                    Color.frost)
            }.frame(height: 84)
            VStack(spacing: 0) {
                link(
                    .pip, title: "Picture in Picture", icon: "pip",
                    summary: [
                        floating.style.layout.rawValue, floating.style.textSize.rawValue,
                        floating.style.appearance.rawValue,
                    ].joined(separator: "  ·  "))
                Divider()
                link(
                    .dashboard, title: "Dashboard", icon: "rectangle.3.group",
                    summary: layout.metrics.map(\.rawValue).joined(separator: "  ·  "))
                Divider()
                link(
                    .alerts, title: "Outage alerts", icon: "bell",
                    summary: delay.rawValue > 0 ? "After " + delay.label : delay.label)
                Divider()
                row("Startup tab", icon: "square.grid.2x2") {
                    ForEach(Page.allCases.filter { $0 != .settings }, id: \.self) { page in
                        option(page.rawValue, startup == page) { startup = page }
                    }
                }
                Divider()
                row("Default chart range", icon: "chart.xyaxis.line") {
                    ForEach(Page.ranges, id: \.self) { value in
                        option("\(value) min", minutes == value) { minutes = value }
                    }
                }
                Divider()
                row("Clock format", icon: "clock") {
                    ForEach(ClockFormat.allCases, id: \.self) { format in
                        option(format.rawValue, clock == format) { clock = format }
                    }
                    Spacer()
                    Text(clock.time(.now)).monospacedDigit().foregroundStyle(Color.frost)
                }
            }.font(.system(size: 30, weight: .medium)).padding(.horizontal, 36).padding(.vertical, 12)
                .panel()
            if detail == nil {
                Text(Self.versionLabel).font(.system(size: 24, weight: .medium))
                    .foregroundStyle(Color.frost).accessibilityIdentifier("App version")
            }
        }
        .padding(.top, 18)
        .onExitCommand { focus.wrappedValue = .page(.settings) }
        .accessibilityHidden(detail != nil)
        .fullScreenCover(item: $detail, onDismiss: { focus.wrappedValue = .preference(lastDetail.rawValue) }) {
            destination in
            ZStack {
                Color.ink.ignoresSafeArea()
                Image("Horizon").resizable().scaledToFill().opacity(0.28).ignoresSafeArea().allowsHitTesting(false)
                switch destination {
                case .pip: FloatingSettings(floating: floating, feed: feed, goBack: { detail = nil })
                case .dashboard: DashboardSettings(feed: feed, back: { detail = nil })
                case .alerts: AlertSettings(feed: feed, back: { detail = nil })
                }
            }.preferredColorScheme(.dark).overlay(alignment: .top) {
                if let notice = feed.notice { AlertBanner(notice: notice).padding(.top, 16) }
            }
        }
    }

    private func link(_ destination: Detail, title: String, icon: String, summary: String) -> some View {
        HStack {
            Image(systemName: icon).frame(width: 54).foregroundStyle(Color.aqua)
            Text(title)
            Spacer(minLength: 28)
            Text(summary).font(.system(size: 26)).foregroundStyle(Color.frost)
                .lineLimit(1).minimumScaleFactor(0.8)
            Button(destination.rawValue, systemImage: "chevron.right") {
                lastDetail = destination
                detail = destination
            }.controlSize(.small).remoteButton().focused(focus, equals: .preference(destination.rawValue))
                .accessibilityIdentifier(destination.rawValue)
        }.frame(height: 90).focusSection()
    }

    private func row<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content)
        -> some View
    {
        HStack {
            Image(systemName: icon).frame(width: 54).foregroundStyle(Color.aqua)
            Text(title).frame(width: 325, alignment: .leading)
            HStack(spacing: 18) { content() }.controlSize(.small).font(.system(size: 28, weight: .semibold))
                .controlGroup()
            Spacer(minLength: 0)
        }.frame(height: 90).focusSection()
    }

    private func option(_ name: String, _ chosen: Bool, _ action: @escaping () -> Void) -> some View {
        Button(name, action: action).remoteButton(
            selected: chosen, focused: focus.wrappedValue == .preference(name)
        )
        .focused(focus, equals: .preference(name)).accessibilityIdentifier("Preference " + name)
    }
}
