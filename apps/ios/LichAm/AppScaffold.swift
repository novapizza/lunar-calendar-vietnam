import SwiftUI

private struct NavItem {
    let tab: Tab
    let label: String
    let icon: String
    let iconOn: String
}

private let nav = [
    NavItem(tab: .today, label: "Hôm nay", icon: "calendar", iconOn: "calendar"),
    NavItem(tab: .calendar, label: "Lịch", icon: "square.grid.2x2", iconOn: "square.grid.2x2.fill"),
    NavItem(tab: .events, label: "Sự kiện", icon: "sparkles", iconOn: "sparkles"),
]

extension EnvironmentValues {
    /// The window is 600 pt wide or more (Android's 600 dp): the rail instead of the tab bar, and the
    /// screens' two-pane layouts and tablet type scale.
    @Entry var wideLayout = false
}

/// Android's AppScaffold: on phones a floating bar (a glass pill with the three tabs, the active one
/// widened with its label, and the logo button beside it, which opens Tiện ích), a slim left rail on
/// windows from 600 pt (iPad), as the web app. Tabs change with a fade and a slight scale.
struct AppScaffold: View {
    @Environment(AppState.self) private var state
    @Environment(\.colors) private var c

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 600
            let screen = ZStack {
                Group {
                    switch state.tab {
                    case .today: TodayScreen()
                    case .calendar: CalendarScreen()
                    case .events: EventsScreen()
                    case .tools: ToolsScreen()
                    }
                }
                .id(state.tab)
                .transition(.asymmetric(
                    insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.06)).combined(with: .scale(scale: 0.97)),
                    removal: .opacity.animation(.easeIn(duration: 0.09))))
            }
            .environment(\.wideLayout, wide)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Scrolled content stops under the status bar (as Android's statusBarsPadding), not behind it.
            .clipped()
            if wide {
                HStack(spacing: 0) {
                    Rail()
                    Rectangle().fill(c.line).frame(width: 1).ignoresSafeArea()
                    screen
                }
            } else {
                // The content runs under the bar (it floats); scroll views get a bottom margin so their
                // end stops above it. (A safe-area padding clipped them at the bar's top edge instead,
                // simulator 2026-11-29: the screens' GeometryReader ends at the safe area.)
                ZStack(alignment: .bottom) {
                    screen.contentMargins(.bottom, barHeight + barMargin * 2, for: .scrollContent)
                    FloatingBar().padding(.bottom, barMargin)
                }
            }
        }
        .background(c.bg.ignoresSafeArea())
        .foregroundStyle(c.fg)
        // The event sheets (list, detail, editor) in one system sheet; swiping it down closes them all.
        .sheet(isPresented: Binding(get: { state.sheet != nil }, set: { if !$0 { state.closeAllSheets() } })) {
            AppSheets()
                .environment(state)
                .environment(\.colors, c)
                .presentationDragIndicator(.visible)
                .sheetSurface(c)
        }
    }
}

private let barHeight: CGFloat = 64
private let barMargin: CGFloat = 8

/// The phone's floating bar: the tabs in a glass pill, the active one on a brand pill that slides to
/// it and widens to show its label; the logo button (Tiện ích) beside it.
private struct FloatingBar: View {
    @Environment(AppState.self) private var state
    @Environment(\.colors) private var c
    @Namespace private var ns

    var body: some View {
        // One glass layer for the pill and the logo button (8 < the 10 pt gap: they stay apart).
        GlassGroup(spacing: 8) { bar }
            .padding(.horizontal, 16)
    }

    private var bar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(nav, id: \.tab) { item in
                    BarItem(item: item, active: state.tab == item.tab, ns: ns) { withAnimation(.spatial) { state.selectTab(item.tab) } }
                        .accessibilityIdentifier("tab-\(item.tab.rawValue.lowercased())")
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, minHeight: barHeight, maxHeight: barHeight)
            .glassBackground(in: Capsule(), line: c.line)
            .webShadow(c.shadowTint, float: true)
            ToolsButton(active: state.tab == .tools) { withAnimation(.spatial) { state.selectTab(.tools) } }
        }
    }
}

/// A tab in the floating bar: the icon alone, or on the brand pill with its label when active (it
/// then takes the room the others leave).
private struct BarItem: View {
    let item: NavItem
    let active: Bool
    let ns: Namespace.ID
    let action: () -> Void
    @Environment(\.colors) private var c

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: active ? item.iconOn : item.icon)
                    .font(.system(size: 18, weight: active ? .semibold : .regular))
                if active {
                    Text(item.label).font(AppFont.sans(13, .bold)).lineLimit(1).fixedSize()
                        .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
                }
            }
            .foregroundStyle(active ? c.onBrand : c.fg2)
            .frame(maxWidth: active ? .infinity : 52, maxHeight: .infinity)
            .background {
                if active { Capsule().fill(c.brand).matchedGeometryEffect(id: "pill", in: ns) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressSpring(scale: 0.9))
        .accessibilityLabel(item.label)
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
    }
}

/// The logo on its lacquer, 64 pt: a rounded square that rounds off further when Tiện ích is open.
/// On iOS 26 the lacquer is glass tinted with it, in the bar's glass container.
private struct ToolsButton: View {
    let active: Bool
    let action: () -> Void
    @Environment(\.colors) private var c

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: active ? 32 : 20, style: .continuous)
        Button(action: action) {
            Group {
                if #available(iOS 26, *) {
                    logo.glassEffect(.regular.tint(c.logo).interactive(), in: shape)
                } else {
                    logo.background(c.logo).clipShape(shape).webShadow(c.shadowTint, float: true)
                }
            }
            .animation(.spatial, value: active)
        }
        .buttonStyle(PressSpring(scale: 0.9))
        .accessibilityLabel("Tiện ích và cài đặt")
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
    }

    private var logo: some View {
        Image("LogoMark").resizable().frame(width: 56, height: 56)
            .frame(width: barHeight, height: barHeight)
    }
}

/// The rail (88 pt): the logo (Tiện ích) on top, then the three tabs.
private struct Rail: View {
    @Environment(AppState.self) private var state
    @Environment(\.colors) private var c

    var body: some View {
        VStack(spacing: 8) {
            Button { state.selectTab(.tools) } label: {
                Logo(active: state.tab == .tools, size: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tiện ích và cài đặt")
            Spacer().frame(height: 16)
            ForEach(nav, id: \.tab) { item in
                TabButton(item: item, active: state.tab == item.tab) { state.selectTab(item.tab) }
                    .padding(.horizontal, 8)
                    .accessibilityIdentifier("tab-\(item.tab.rawValue.lowercased())")
            }
            Spacer()
        }
        .padding(.top, 20)
        .frame(width: 88)
        .background(c.surface.ignoresSafeArea())
    }
}

private struct TabButton: View {
    let item: NavItem
    let active: Bool
    let action: () -> Void
    @Environment(\.colors) private var c

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: active ? item.iconOn : item.icon)
                    .font(.system(size: 18, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? c.brand : c.fg2)
                    .frame(width: 56, height: 32)
                    .background(Capsule().fill(active ? c.brandSoft : .clear))
                Text(item.label)
                    .font(AppFont.sans(11, active ? .bold : .medium))
                    .foregroundStyle(active ? c.fg : c.fg2)
            }
            .padding(.top, 8)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// The logo on the palette's lacquer (rounded 12); active: a 2 pt brand ring around it.
struct Logo: View {
    let active: Bool
    let size: CGFloat
    @Environment(\.colors) private var c

    var body: some View {
        Image("LogoMark")
            .resizable()
            .frame(width: size, height: size)
            .background(c.logo)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(4)
            .overlay {
                if active { RoundedRectangle(cornerRadius: 16).stroke(c.brand, lineWidth: 2) }
            }
    }
}
