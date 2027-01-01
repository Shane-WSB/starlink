import SwiftUI

struct DashboardStyle: Equatable, Sendable {
    enum Layout: String, CaseIterable, Sendable {
        case vertical = "Vertical"
        case slim = "Slim"
        case grid = "Grid"
        case wide = "Wide"
        var width: Int {
            switch self {
            case .vertical: 480
            case .slim: 416
            case .grid, .wide: 768
            }
        }
        var height: Int {
            switch self {
            case .vertical: 768
            case .slim: 832
            case .grid, .wide: 432
            }
        }
    }
    var layout: Layout = .vertical
    enum Appearance: String, CaseIterable, Sendable {
        case gray = "Gray glass"
        case blue = "Blue glass"
        case solid = "Solid"
    }
    var appearance: Appearance
    enum TextSize: String, CaseIterable, Sendable {
        case small = "Small"
        case standard = "Standard"
        case large = "Large"
        var points: (title: CGFloat, number: CGFloat, unit: CGFloat) {
            switch self {
            case .small: (35, 64, 29)
            case .standard: (42, 78, 34)
            case .large: (49, 94, 39)
            }
        }
    }
    var textSize: TextSize
    var color = true

    init(defaults: UserDefaults = .standard) {
        layout = Layout(rawValue: defaults.string(forKey: "pip.layout") ?? "") ?? .vertical
        if let saved = defaults.string(forKey: "pip.appearance") {
            // Includes the former Neutral glass option, regardless of its saved level.
            appearance = Appearance(rawValue: saved) ?? .gray
        } else {
            appearance = defaults.bool(forKey: "pip.solid") ? .solid : .gray
        }
        textSize =
            TextSize(rawValue: defaults.string(forKey: "pip.textSize") ?? "")
            ?? (defaults.bool(forKey: "pip.large") ? .large : .standard)
        color = !defaults.bool(forKey: "pip.mono")
    }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(layout.rawValue, forKey: "pip.layout")
        defaults.set(appearance.rawValue, forKey: "pip.appearance")
        defaults.set(textSize.rawValue, forKey: "pip.textSize")
        defaults.set(!color, forKey: "pip.mono")
    }
}

struct FloatingSettings: View {
    @ObservedObject var floating: FloatingMonitor
    @ObservedObject var feed: Feed
    let goBack: () -> Void
    @FocusState private var selected: String?

    private func choice(_ title: String, _ chosen: Bool, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .remoteButton(selected: chosen, focused: selected == title)
            .focused($selected, equals: title)
            .accessibilityIdentifier(title)
    }

    private func options<Content: View>(_ name: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 16) {
            Text(name).font(.system(size: 32, weight: .medium)).frame(width: 218, alignment: .leading)
            HStack(spacing: 20) { content() }.font(.system(size: 29, weight: .semibold)).controlSize(.small)
                .controlGroup()
            Spacer(minLength: 0)
        }.frame(height: 94)
    }

    var body: some View {
        let style = floating.style
        ZStack {
            Color.ink.ignoresSafeArea()
            Image("Horizon").resizable().scaledToFill().opacity(0.26).ignoresSafeArea().allowsHitTesting(false)
            HStack(spacing: 56) {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Picture in Picture").font(.system(size: 64, weight: .semibold))
                    Text("Changes save automatically on this Apple TV.").font(.system(size: 28)).foregroundStyle(
                        Color.frost)
                    VStack(spacing: 0) {
                        options("Layout") {
                            ForEach(DashboardStyle.Layout.allCases, id: \.self) { layout in
                                choice(layout.rawValue, style.layout == layout) { floating.style.layout = layout }
                            }
                        }
                        Divider()
                        options("Appearance") {
                            ForEach(DashboardStyle.Appearance.allCases, id: \.self) { appearance in
                                choice(appearance.rawValue, style.appearance == appearance) {
                                    floating.style.appearance = appearance
                                }
                            }
                        }
                        Divider()
                        options("Text size") {
                            ForEach(DashboardStyle.TextSize.allCases, id: \.self) { size in
                                choice(size.rawValue, style.textSize == size) { floating.style.textSize = size }
                            }
                        }
                        Divider()
                        options("Labels") {
                            choice("Color", style.color) { floating.style.color = true }
                            choice("White", !style.color) { floating.style.color = false }
                        }.focusSection()
                    }.padding(.horizontal, 32).padding(.vertical, 14).panel().padding(.vertical, 14)
                    VStack(alignment: .leading, spacing: 7) {
                        Label("Move the floating window", systemImage: "pip")
                            .font(.system(size: 28, weight: .semibold))
                        Text(
                            "Press TV, then choose Move to cycle through the four corners. Press Back to finish. For more menu space, try Wide."
                        )
                        .font(.system(size: 25)).foregroundStyle(Color.frost)
                        .fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(width: 960)
                VStack(spacing: 22) {
                    Text("Live preview").font(.system(size: 32, weight: .semibold))
                    if let image = CompactDashboard.preview(feed.current, style: style) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                            .frame(maxWidth: 590, maxHeight: 645)
                    }
                    Text("tvOS sets the window size.").font(.system(size: 25)).foregroundStyle(Color.frost)
                }.frame(width: 640, height: 810)
            }
        }
        .onAppear { selected = style.layout.rawValue }
        .onExitCommand { goBack() }
    }
}
