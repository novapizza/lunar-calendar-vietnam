import SwiftUI
import UIKit
import LunarCore

// The web's building blocks, as Android's ui/Components.kt: card, section label, icon tile, row,
// badge, buttons. Sizes are the web's Tailwind classes.

let weekdayNames = ["Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy", "Chủ Nhật"]

extension SolarDate {
    var weekdayName: String { weekdayNames[weekdayIndex] }
    /// "Thứ Bảy, 21/11/2026"
    var longLabel: String { "\(weekdayName), \(day)/\(month)/\(year)" }
}

/// Emoji of a chi (shared/data/calendar.json), as on the web and Android.
func chiEmoji(_ chi: String) -> String? { CalendarData.calendar.chiEmoji[chi] }

extension LichAmColors {
    /// The event's colour token (shared/design/events.md: gold, brand, lunar, good, clash).
    func event(_ token: String?) -> Color {
        switch token { case "brand": brand; case "lunar": lunar; case "good": good; case "clash": clash; default: gold }
    }

    func eventSoft(_ token: String?) -> Color {
        switch token { case "brand": brandSoft; case "lunar": lunarSoft; case "good": goodSoft; case "clash": clashSoft; default: goldSoft }
    }
}

extension Color {
    /// [self] moved [t] of the way to [other] (Compose's lerp), in sRGB.
    func mix(_ other: Color, _ t: Double) -> Color {
        var (r1, g1, b1, a1, r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0, 0, 0, 0, 0)
        UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let f = CGFloat(t)
        return Color(.sRGB, red: r1 + (r2 - r1) * f, green: g1 + (g2 - g1) * f, blue: b1 + (b2 - b1) * f, opacity: a1 + (a2 - a1) * f)
    }
}

extension View {
    /// --shadow-card (0 1px 2px tint/5%, 0 4px 16px -4px tint/8%); [float] = --shadow-float.
    func webShadow(_ tint: Color, float: Bool = false) -> some View {
        Group {
            if float {
                shadow(color: tint.opacity(0.22), radius: 16, x: 0, y: 8)
            } else {
                shadow(color: tint.opacity(0.05), radius: 1, x: 0, y: 1)
                    .shadow(color: tint.opacity(0.08), radius: 6, x: 0, y: 4)
            }
        }
    }
}

/// `.card`: surface, radius 20, shadow-card.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    var color: Color? = nil
    @ViewBuilder let content: Content
    @Environment(\.colors) private var c

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(color ?? c.surface))
            .webShadow(c.shadowTint)
    }
}

/// `.section-label`: 11, semibold, uppercase, tracking 0.08em, fg-3.
struct SectionLabel: View {
    let text: String
    var icon: String? = nil
    @Environment(\.colors) private var c

    var body: some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).font(.system(size: 12, weight: .medium)) }
            Text(text.uppercased()).font(AppFont.sans(11, .semibold)).tracking(11 * 0.08)
        }
        .foregroundStyle(c.fg3)
    }
}

/// Rounded square tile with an icon (w-10 h-10 rounded-2xl by default).
struct IconTile: View {
    let icon: String
    let bg: Color
    let fg: Color
    var size: CGFloat = 40
    var iconSize: CGFloat = 17
    var radius: CGFloat = 16

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: iconSize, weight: .medium))
            .foregroundStyle(fg)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: radius).fill(bg))
    }
}

/// The web's `Row`: px-4 py-3, tile, title text-sm semibold, detail text-xs.
struct InfoRow: View {
    let icon: String
    let bg: Color
    let fg: Color
    let title: String
    var detail: String? = nil
    @Environment(\.colors) private var c

    var body: some View {
        HStack(spacing: 12) {
            IconTile(icon: icon, bg: bg, fg: fg)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(AppFont.sans(14, .semibold)).foregroundStyle(c.fg)
                if let detail { Text(detail).font(AppFont.sans(12)).foregroundStyle(c.fg2).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

struct Hairline: View {
    @Environment(\.colors) private var c
    var body: some View { Rectangle().fill(c.line).frame(height: 1) }
}

/// Small pill badge: text-[11px] bold, px-2.5 py-1.
struct Badge: View {
    let text: String
    let fg: Color
    let bg: Color

    var body: some View {
        Text(text).font(AppFont.sans(11, .bold)).foregroundStyle(fg).lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(bg))
    }
}

/// `.icon-btn`: 40 × 40 round, icon in fg-2; [glass]: on a Liquid Glass disc (buttons that float over
/// the page or the lacquer).
struct IconBtn: View {
    let icon: String
    let label: String
    var tint: Color? = nil
    var iconSize: CGFloat = 18
    var glass: IconGlass = .none
    let action: () -> Void
    @Environment(\.colors) private var c

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .medium))
                .foregroundStyle(tint ?? c.fg2)
                .frame(width: 40, height: 40)
                .glassCircle(glass, line: c.line)
                .contentShape(Circle())
        }
        .buttonStyle(PressSpring(scale: 0.9))
        .accessibilityLabel(label)
    }
}

/// `.chip`: rounded-full px-3.5 py-2, text-sm semibold, surface, shadow-card; icon 15 in brand.
struct Chip: View {
    let text: String
    var icon: String? = nil
    var textColor: Color? = nil
    let action: () -> Void
    @Environment(\.colors) private var c

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(c.brand) }
                Text(text).font(AppFont.sans(14, .semibold)).foregroundStyle(textColor ?? c.fg).lineLimit(1)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(c.surface))
            .webShadow(c.shadowTint)
        }
        .buttonStyle(PressSpring(scale: 0.94))
    }
}

/// `.btn-soft` small: px-3 py-1.5 text-xs semibold, brand on brand-soft.
struct SoftButton: View {
    let text: String
    var icon: String? = nil
    let action: () -> Void
    @Environment(\.colors) private var c

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 13, weight: .semibold)) }
                Text(text).font(AppFont.sans(12, .semibold))
            }
            .foregroundStyle(c.brand)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12).fill(c.brandSoft))
        }
        .buttonStyle(PressSpring(scale: 0.94))
    }
}

// MARK: - Motion and shapes (Android's Material 3 Expressive pass, 2026-11-29)

/// Springs as Android's: spatial (position, size) and effects (colour, opacity).
extension Animation {
    static let spatial = Animation.spring(response: 0.42, dampingFraction: 0.72)
    static let effects = Animation.spring(response: 0.3, dampingFraction: 1)
}

/// A button that shrinks a little while pressed and springs back (Android's pressSpring).
struct PressSpring: ButtonStyle {
    var scale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

/// A rounded rectangle whose corners are [percent] of its shorter side, animatable: selected cells
/// morph from a rounded square (25) to a circle (50), as Android's toggleShape.
struct MorphRect: InsettableShape {
    var percent: CGFloat
    var inset: CGFloat = 0

    var animatableData: CGFloat {
        get { percent }
        set { percent = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        return Path(roundedRect: r, cornerRadius: min(r.width, r.height) * percent / 100, style: .continuous)
    }

    func inset(by amount: CGFloat) -> MorphRect {
        var s = self
        s.inset += amount
        return s
    }
}

extension View {
    /// Liquid Glass in [shape] on iOS 26 (interactive: it reacts to touches); before, a thin material
    /// with a hairline, so the bar still floats over the content.
    @ViewBuilder func glassBackground<S: Shape>(in shape: S, line: Color) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(shape.fill(.ultraThinMaterial)).overlay(shape.stroke(line, lineWidth: 1))
        }
    }
}

/// The disc behind a round button: none, regular glass (over the page) or clear glass (over the
/// lacquer, which should show through).
enum IconGlass { case none, regular, clear }

extension View {
    /// [kind] of glass in a circle on iOS 26. Before: [fallback] if given, else a thin material (regular)
    /// or a faint white disc (clear), each with a hairline.
    @ViewBuilder func glassCircle(_ kind: IconGlass, line: Color, fallback: Color? = nil) -> some View {
        switch kind {
        case .none:
            self
        case .regular:
            if #available(iOS 26, *) {
                glassEffect(.regular.interactive(), in: Circle())
            } else if let fallback {
                background(Circle().fill(fallback))
            } else {
                background(Circle().fill(.ultraThinMaterial)).overlay(Circle().stroke(line, lineWidth: 1))
            }
        case .clear:
            if #available(iOS 26, *) {
                glassEffect(.clear.interactive(), in: Circle())
            } else {
                background(Circle().fill(.white.opacity(0.12))).overlay(Circle().stroke(.white.opacity(0.18), lineWidth: 1))
            }
        }
    }

    /// The app's bottom sheets: the system's Liquid Glass sheet on iOS 26 (its own background and
    /// corners); before, the surface colour with 28 pt corners.
    @ViewBuilder func sheetSurface(_ c: LichAmColors) -> some View {
        if #available(iOS 26, *) {
            self
        } else {
            presentationBackground(c.surface).presentationCornerRadius(28)
        }
    }

    /// [color] behind the view before iOS 26 only (on iOS 26 the glass sheet behind it shows).
    @ViewBuilder func backgroundBeforeGlass(_ color: Color) -> some View {
        if #available(iOS 26, *) { self } else { background(color) }
    }
}

/// Glass shapes that sit together (the floating bar and the logo button): on iOS 26 one container,
/// so they are drawn as one layer of glass and blend when they come within [spacing].
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 0
    @ViewBuilder let content: Content

    var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

/// Choices side by side on a track, the chosen one on a thumb that slides to it with a spring
/// (Android's ChoiceGroup). [label] names each choice for VoiceOver; [id] its accessibility id.
struct ChoiceGroup<T: Hashable, Item: View>: View {
    let options: [T]
    let selected: T?
    let onSelect: (T) -> Void
    var corner: CGFloat = 12
    var track: Color? = nil
    var thumb: Color? = nil
    var thumbShadow = true
    let label: (T) -> String
    var id: (T) -> String? = { _ in nil }
    @ViewBuilder let item: (T, Bool) -> Item
    @Namespace private var ns
    @Environment(\.colors) private var c

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { o in
                let active = o == selected
                Button { withAnimation(.spatial) { onSelect(o) } } label: {
                    item(o, active)
                        .frame(maxWidth: .infinity)
                        .background {
                            if active {
                                RoundedRectangle(cornerRadius: max(corner - 4, 4), style: .continuous)
                                    .fill(thumb ?? c.surface)
                                    .webShadow(thumbShadow ? c.shadowTint : .clear)
                                    .matchedGeometryEffect(id: "thumb", in: ns)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring(scale: 0.92))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(o))
                .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier(id(o) ?? "")
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(track ?? c.surface2))
    }
}
