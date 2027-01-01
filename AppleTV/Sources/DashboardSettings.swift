import SwiftUI

extension ReadingKind {
    var icon: String {
        switch self {
        case .download: "arrow.down"
        case .upload: "arrow.up"
        case .latency: "waveform.path.ecg"
        case .loss: "chart.bar.xaxis"
        case .quality: "wifi"
        case .obstruction: "cloud.fill"
        case .power: "bolt.fill"
        case .gps: "location.fill"
        }
    }

    @MainActor func view(feed: Feed) -> Metric {
        let c = feed.current
        let value: (Color, String, String)
        switch self {
        case .download: value = (.aqua, fixed(c?.download, 2), "Mbps")
        case .upload: value = (.lilac, fixed(c?.upload, 2), "Mbps")
        case .latency: value = (.good, fixed(c?.latency), "ms")
        case .loss: value = (.amber, fixed(c?.loss, 2), "%")
        case .quality: value = (.good, fixed(c?.quality), "%")
        case .obstruction: value = (.amber, fixed(c?.obstructed, 2), "%")
        case .power: value = (.aqua, fixed(feed.historyError ? nil : feed.history?.averageWatts), "W")
        case .gps: value = (.lilac, c?.gpsSatellites.map(String.init) ?? "–", "")
        }
        return Metric(label: rawValue, icon: icon, color: value.0, number: value.1, unit: value.2)
    }
}

struct OverviewMetrics: View {
    let layout: OverviewLayout
    @ObservedObject var feed: Feed
    var body: some View {
        HStack(spacing: 0) {
            ForEach(layout.metrics.indices, id: \.self) { index in
                if index > 0 { Rectangle().fill(.white.opacity(0.13)).frame(width: 1, height: 95) }
                layout.metrics[index].view(feed: feed).accessibilityIdentifier("Overview metric \(index + 1)")
            }
        }.frame(height: 158).panel()
    }
}

struct DashboardSettings: View {
    @ObservedObject var feed: Feed
    let back: () -> Void
    @AppStorage("overviewLayout") private var layout = OverviewLayout()
    @State private var slot = 0
    @FocusState private var focus: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Text("Dashboard").font(.system(size: 60, weight: .semibold))
            Text(
                "Select a position on Overview, then choose a reading. Picking one already shown swaps positions."
            )
            .font(.system(size: 28)).foregroundStyle(Color.frost)
            OverviewMetrics(layout: layout, feed: feed)
            HStack(spacing: 0) {
                ForEach(layout.metrics.indices, id: \.self) { index in
                    let name = "Position \(index + 1)"
                    Button(name) { slot = index }
                        .remoteButton(selected: slot == index, focused: focus == name)
                        .focused($focus, equals: name).accessibilityIdentifier(name)
                        .frame(maxWidth: .infinity)
                }
            }.controlGroup()
            Text("Reading for position \(slot + 1)").font(.system(size: 33, weight: .semibold)).padding(.top, 12)
            VStack(spacing: 20) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { column in
                            let metric = ReadingKind.allCases[row * 4 + column]
                            Button {
                                layout.set(metric, at: slot)
                            } label: {
                                Label(metric.rawValue, systemImage: metric.icon).frame(width: 306)
                            }
                            .remoteButton(
                                selected: layout.metrics[slot] == metric, focused: focus == metric.rawValue
                            )
                            .focused($focus, equals: metric.rawValue).accessibilityIdentifier(
                                "Choose " + metric.rawValue
                            )
                            .frame(maxWidth: .infinity)
                        }
                    }.controlGroup()
                }
            }
            Text(
                "Average power uses up to 15 minutes of readings. Picture in Picture keeps its four network readings."
            )
            .font(.system(size: 26)).foregroundStyle(Color.frost)
            Button("Reset dashboard") {
                layout = OverviewLayout()
                slot = 0
            }.remoteButton().frame(maxWidth: .infinity, alignment: .leading).focusSection()
        }
        .frame(width: 1680).font(.system(size: 29, weight: .semibold)).controlSize(.small)
        .onAppear { focus = "Position 1" }
        .onExitCommand(perform: back)
    }
}

struct AlertBanner: View {
    let notice: OutageNotice
    var preview = false

    var body: some View {
        let restored = notice == .restored
        let tint: Color = restored ? .good : .amber
        HStack(spacing: 16) {
            Image(systemName: restored ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            if preview { Text("Test").fontWeight(.bold) }
            switch notice {
            case .offline(let cause): Text("Starlink outage  ·  " + cause)
            case .restored: Text("Starlink connection restored")
            }
        }
        .font(.system(size: 28, weight: .semibold)).foregroundStyle(tint)
        .padding(.horizontal, 28).frame(height: 62)
        .background(Color.ink, in: Capsule()).overlay(Capsule().strokeBorder(tint.opacity(0.7), lineWidth: 2))
        .accessibilityElement(children: .combine).accessibilityIdentifier(
            preview ? "Test banner" : "Outage banner"
        )
        .allowsHitTesting(false)
    }
}

struct AlertSettings: View {
    @ObservedObject var feed: Feed
    let back: () -> Void
    @AppStorage("alertDelay") private var delay = AlertDelay.five
    @AppStorage("muteRecovery") private var muted = false
    @State private var preview: OutageNotice?
    @State private var testID = 0
    @FocusState private var focus: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            Text("Outage alerts").font(.system(size: 60, weight: .semibold))
            Text(
                "Show a banner in Starlink when the dish reports an outage. Readings refresh about every 3 seconds."
            )
            .font(.system(size: 28)).foregroundStyle(Color.frost)
            VStack(alignment: .leading, spacing: 24) {
                Text("Alert after").font(.system(size: 32, weight: .medium))
                HStack(spacing: 20) {
                    ForEach(AlertDelay.allCases, id: \.self) { option in
                        Button(option.label) {
                            if delay != option {
                                delay = option
                                feed.clearAlert()
                                preview = nil
                            }
                        }
                        .remoteButton(selected: option == delay, focused: focus == option.label)
                        .focused($focus, equals: option.label).accessibilityIdentifier("Delay " + option.label)
                    }
                }.controlGroup()
                Divider()
                HStack(spacing: 24) {
                    Text("Connection restored").font(.system(size: 32, weight: .medium))
                    Spacer()
                    ForEach(["Show", "Hide"], id: \.self) { name in
                        Button(name) {
                            muted = name == "Hide"
                            if muted && feed.notice == .restored { feed.clearAlert() }
                        }.remoteButton(selected: muted == (name == "Hide"), focused: focus == name)
                            .focused($focus, equals: name).accessibilityIdentifier(name)
                    }
                }.focusSection()
            }.padding(36).panel()
            Label(
                "Picture in Picture uses an orange border for outages and green for recovery.", systemImage: "pip")
            Text(
                "Alerts stop when both the app and the floating window are closed. Missing dish readings never trigger an alert."
            )
            .font(.system(size: 26)).foregroundStyle(Color.frost)
            HStack(spacing: 24) {
                Button("Test alert") { testID += 1 }.remoteButton()
                Spacer()
                if let preview { AlertBanner(notice: preview, preview: true) }
            }.frame(height: 94).focusSection()
        }
        .frame(width: 1500).font(.system(size: 29, weight: .semibold)).controlSize(.small)
        .defaultFocus($focus, delay.label)
        .task {
            await Task.yield()
            if !Task.isCancelled { focus = delay.label }
        }
        .onExitCommand(perform: back)
        .task(id: testID) {
            guard testID > 0 else { return }
            preview = .offline("No downlink")
            do {
                try await Task.sleep(for: .seconds(4))
                if !muted && preview != nil {
                    preview = .restored
                    try await Task.sleep(for: .seconds(4))
                }
                preview = nil
            } catch {}
        }
    }
}
