import SwiftUI
import LunarCore

/// Hôm nay (Android's TodayScreen, the web's views/TodayView.tsx): the selected day as a tear-off
/// calendar sheet, then its assessment, events, activities and giờ hoàng đạo. One column on phones;
/// wide (iPad), two panes as Android's TwoPanes(1.15, 1): the sheet stays put, fitted to the pane's
/// height, and only the day's cards scroll.
struct TodayScreen: View {
    @Environment(AppState.self) private var state
    @Environment(\.wideLayout) private var wide

    var body: some View {
        // The clock for "Giờ …" and the hour now, on the minute.
        TimelineView(.everyMinute) { context in
            let now = context.date
            if wide {
                GeometryReader { geo in
                    HStack(alignment: .top, spacing: 24) {
                        VStack(spacing: 0) {
                            TearOffSheet(now: now, maxHeight: geo.size.height - 32 - 16)
                            Spacer(minLength: 0)
                        }
                        .padding(.top, 32)
                        .frame(width: (geo.size.width - 48 - 24) * 1.15 / 2.15)
                        // The peeled paper may leave the sheet: over the cards, not under them.
                        .zIndex(1)
                        ScrollView {
                            VStack(spacing: 16) { dayCards(now) }
                                .padding(EdgeInsets(top: 32, leading: 0, bottom: 40, trailing: 0))
                        }
                        .scrollClipDisabled()
                    }
                    .padding(.horizontal, 24)
                }
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        TearOffSheet(now: now).zIndex(1)
                        dayCards(now)
                    }
                    .padding(EdgeInsets(top: 16, leading: 16, bottom: 40, trailing: 16))
                }
            }
        }
    }

    @ViewBuilder private func dayCards(_ now: Date) -> some View {
        let info = state.selectedInfo
        let viewingToday = state.selectedDate == today(now)
        Assessment(info: info)
        DayEventsCard(day: state.selectedDate)
        Activities(info: info)
        GioHoangDaoCard(info: info, hourChi: viewingToday ? DayFacts.chiOfHour(Calendar.current.component(.hour, from: now)) : nil)
    }
}

private struct Assessment: View {
    let info: DayInfo
    @Environment(AppState.self) private var state
    @Environment(\.colors) private var c

    var body: some View {
        let (icon, label, bg, fg): (String, String, Color, Color) = switch info.rating {
        case .good: ("hand.thumbsup", "Ngày tốt", c.goodSoft, c.good)
        case .bad: ("hand.thumbsdown", "Ngày xấu", c.badSoft, c.bad)
        case .neutral: ("minus", "Ngày bình thường", c.surface2, c.fg2)
        }
        let menh = state.menh
        Card(padding: 0) {
            InfoRow(icon: icon, bg: bg, fg: fg, title: label, detail: "Trực \(info.truc)")
            Hairline()
            HStack(spacing: 12) {
                Text(state.userChi.flatMap(chiEmoji) ?? "🧧")
                    .font(.system(size: 18))
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 16).fill(c.surface2))
                VStack(alignment: .leading, spacing: 0) {
                    Text("Tuổi của bạn").font(AppFont.sans(14, .semibold)).foregroundStyle(c.fg)
                    Text(menh.map { "Mệnh \($0.element.info.name) · \($0.napAm)" } ?? "Báo ngày xung tuổi")
                        .font(AppFont.sans(12)).foregroundStyle(c.fg2).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { state.selectTab(.tools) } label: {
                    Text(menh?.canChi ?? "Nhập ngày sinh")
                        .font(AppFont.sans(14, .semibold)).foregroundStyle(c.fg).lineLimit(1)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 12).fill(c.surface2))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            if Zodiac.clashes(state.userChi, info), let chi = state.userChi {
                Hairline()
                InfoRow(icon: "exclamationmark.circle", bg: c.clashSoft, fg: c.clash, title: "Xung với tuổi \(chi)", detail: "Nên cân nhắc việc quan trọng")
            }
        }
    }
}

/// The SF Symbol of each activity key of shared/data/calendar.json (also Tìm ngày tốt's choices), as
/// the web's ACTIVITY_ICONS.
func activityIcon(_ key: String) -> String {
    switch key {
    case "wedding": "heart"
    case "moving": "hammer"
    case "opening": "storefront"
    case "haircut": "scissors"
    case "travel": "airplane"
    case "school": "graduationcap"
    case "office": "briefcase"
    case "meeting": "person.2"
    case "medical": "stethoscope"
    case "bed": "bed.double"
    case "worship": "flame"
    case "planting": "leaf"
    default: "calendar.badge.checkmark"
    }
}

/// "Việc nên làm": the activities that suit the day only (user, 2026-12-05: the unsuitable ones are
/// not listed), and the Trừ note.
struct Activities: View {
    let info: DayInfo
    @Environment(\.colors) private var c

    var body: some View {
        let suits = CalendarData.calendar.activities.filter { info.activities.contains($0.key) }
        Card {
            SectionLabel(text: "Việc nên làm")
            VStack(spacing: 8) {
                if suits.isEmpty {
                    Text("Ngày này không hợp việc nào trong danh sách.").font(AppFont.sans(14)).foregroundStyle(c.fg2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(suits, id: \.key) { a in
                    HStack(spacing: 12) {
                        IconTile(icon: activityIcon(a.key), bg: c.goodSoft, fg: c.good, size: 36, iconSize: 16, radius: 12)
                        Text(a.label).font(AppFont.sans(14, .semibold)).foregroundStyle(c.fg)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.top, 12)
            if info.truc == "Trừ" {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkles").font(.system(size: 12)).foregroundStyle(c.gold).padding(.top, 2)
                    Text("Ngày Trừ: tốt để dọn dẹp, chữa bệnh, giải toả mâu thuẫn.").font(AppFont.sans(12)).foregroundStyle(c.fg2)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(c.surface2))
                .padding(.top, 12)
            }
        }
    }
}

/// Giờ hoàng đạo: brand-soft card, one row of six tiles; the hour now in brand with a ring.
struct GioHoangDaoCard: View {
    let info: DayInfo
    let hourChi: Int?
    @Environment(\.colors) private var c

    var body: some View {
        Card(color: c.brandSoft) {
            HStack(spacing: 8) {
                Image(systemName: "clock").font(.system(size: 14, weight: .medium)).foregroundStyle(c.brand)
                Text("Giờ hoàng đạo").font(AppFont.sans(14, .semibold)).foregroundStyle(c.fg)
            }
            // Emoji clamp(18, 6vw, 28) as the web.
            let emoji = min(max(UIScreen.main.bounds.width * 0.06, 18), 28)
            HStack(alignment: .top, spacing: 6) {
                ForEach(info.gioHoangDao, id: \.chiIndex) { h in
                    let now = h.chiIndex == hourChi
                    VStack(spacing: 0) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(now ? c.brand : c.surface)
                            .webShadow(c.shadowTint)
                            .aspectRatio(1, contentMode: .fit)
                            .overlay { Text(chiEmoji(h.chi) ?? "🕒").font(.system(size: emoji)) }
                            .padding(now ? 4 : 0)
                            .overlay { if now { RoundedRectangle(cornerRadius: 16).stroke(c.brand, lineWidth: 2) } }
                            .frame(maxWidth: 56)
                        Text(h.chi).font(AppFont.sans(14, .semibold)).foregroundStyle(now ? c.brand : c.fg).padding(.top, 6)
                        Text(h.label).font(AppFont.sans(11, now ? .semibold : .regular))
                            .foregroundStyle(now ? c.brand : c.fg2).lineLimit(1).fixedSize()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 12)
        }
    }
}
