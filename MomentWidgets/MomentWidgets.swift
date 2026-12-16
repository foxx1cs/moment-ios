import SwiftUI
import WidgetKit

struct MomentWidgets: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: SharedStore.widgetKind,
                               intent: CountdownConfiguration.self,
                               provider: CountdownProvider()) { entry in
            CountdownWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackdrop(entry: entry) }
        }
        .configurationDisplayName("Тот самый момент")
        .description("Отсчёт до секунды. Название и дату можно задать прямо в настройках виджета, без синхронизации с приложением.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct WidgetBackdrop: View {
    let entry: CountdownEntry

    var body: some View {
        let accent = entry.event?.theme.color ?? Palette.aqua
        switch entry.style {
        case .classic:
            Palette.night
        case .horizon:
            ZStack {
                LinearGradient(colors: [Color(red: 0.1, green: 0.06, blue: 0.25),
                                        Color(red: 0.47, green: 0.18, blue: 0.37), Palette.night],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                GeometryReader { geo in
                    Circle()
                        .fill(LinearGradient(colors: [.orange.opacity(0.65), .pink.opacity(0.15)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: geo.size.height * 0.74, height: geo.size.height * 0.74)
                        .position(x: geo.size.width * 0.86, y: geo.size.height * 0.46)
                    ForEach(0..<6) { index in
                        Rectangle()
                            .fill(.white.opacity(0.14 - Double(index) * 0.02))
                            .frame(height: 1)
                            .offset(y: geo.size.height * (0.50 + CGFloat(index * index) * 0.019))
                    }
                }
                LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.62)],
                               startPoint: .top, endPoint: .bottom)
            }
        case .orbit:
            RadialGradient(colors: [accent.opacity(0.34), .clear], center: .topTrailing,
                           startRadius: 0, endRadius: 200)
                .background(Palette.night)
        }
    }
}

struct CountdownWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: CountdownEntry

    private var primaryText: Color {
        family == .accessoryRectangular || !showsBackground ? .primary : .white
    }

    var body: some View {
        Group {
            if let event = entry.event {
                if family == .accessoryRectangular {
                    lockScreen(event)
                } else if entry.style == .classic {
                    homeScreen(event)
                } else {
                    customDesign(event)
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Label("Moment", systemImage: "sparkles").font(.headline)
                    Text(entry.unavailable
                         ? "События приложения требуют App Groups. Выберите «Вручную» и задайте название и дату в настройках виджета."
                         : entry.deleted ? "Событие удалено"
                         : entry.manual ? "Укажите дату и время"
                         : "Создайте событие")
                        .font(.caption)
                    if !entry.deleted && family != .accessoryRectangular {
                        Text("Зажмите → Изменить виджет").font(.caption2)
                    }
                    if entry.deleted && family != .accessoryRectangular {
                        Text("Выберите другое в настройках виджета").font(.caption2)
                    }
                }
                .foregroundStyle(primaryText)
                .widgetURL(URL(string: "moment://widgets"))
            }
        }
    }

    private func lockScreen(_ event: CountdownEvent) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(event.title, systemImage: event.symbol)
                .font(.system(size: 12, weight: .semibold)).lineLimit(1)
            timer(event, targetDate: entry.targetDate ?? event.date, size: 26)
            Text(elapsed(event) ? "ПРОШЛО" : "ЧАСЫ : МИН : СЕК")
                .font(.system(size: 8, weight: .medium)).opacity(0.7)
        }
        .widgetURL(eventURL(event))
    }

    private func homeScreen(_ event: CountdownEvent) -> some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 9 : 12) {
            HStack {
                Image(systemName: event.symbol).foregroundStyle(event.theme.color)
                if family == .systemMedium {
                    Text("MOMENT").font(.system(size: 9, weight: .bold)).tracking(2)
                        .foregroundStyle(event.theme.color)
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 10)).foregroundStyle(primaryText.opacity(0.72))
            }
            Text(event.title).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(primaryText).lineLimit(1)
            VStack(alignment: .leading, spacing: 4) {
                timer(event, targetDate: entry.targetDate ?? event.date,
                      size: family == .systemSmall ? 30 : 38)
                    .foregroundStyle(event.theme.color)
                Text(elapsed(event) ? "ПРОШЛО" : "ЧАСЫ : МИНУТЫ : СЕКУНДЫ")
                    .font(.system(size: family == .systemSmall ? 7 : 8, weight: .medium))
                    .tracking(0.5).foregroundStyle(primaryText.opacity(0.72))
            }
            if family == .systemMedium {
                Text((entry.targetDate ?? event.date).formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 10)).foregroundStyle(primaryText.opacity(0.72))
            }
        }
        .widgetURL(eventURL(event))
    }

    private func elapsed(_ event: CountdownEvent) -> Bool {
        event.countsUp && event.date <= entry.date
    }

    private func customDesign(_ event: CountdownEvent) -> some View {
        let compact = family == .systemSmall
        let orbit = entry.style == .orbit
        let target = entry.targetDate ?? event.date
        let diameter: CGFloat = compact ? 37 : 82
        let accent = showsBackground ? event.theme.color : .primary
        let emblem = ZStack {
            Circle().stroke(accent.opacity(0.25), lineWidth: 1.5)
            Circle().inset(by: diameter * 0.11).stroke(accent.opacity(0.45), lineWidth: 1)
            Circle().fill(accent).frame(width: diameter * 0.115)
                .offset(y: -diameter / 2).rotationEffect(.degrees(42))
            Image(systemName: event.symbol)
                .font(.system(size: diameter * 0.32, weight: .medium)).foregroundStyle(accent)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
        return HStack(spacing: compact ? 0 : 17) {
            if orbit && !compact { emblem }
            VStack(alignment: .leading, spacing: compact ? 5 : 8) {
                HStack(spacing: 6) {
                    if orbit && compact {
                        emblem
                    } else if !orbit {
                        Image(systemName: event.symbol).font(.headline)
                    }
                    Text(elapsed(event) ? "ПРОШЛО" : "ОСТАЛОСЬ")
                        .font(.system(size: 9, weight: .bold)).tracking(1).lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
                Text(event.title)
                    .font(.system(size: compact ? 15 : 19, weight: .semibold,
                                  design: orbit ? .rounded : .serif))
                    .lineLimit(1).minimumScaleFactor(0.7)
                timer(event, targetDate: target, size: compact ? 29 : 38)
                    .foregroundStyle(orbit ? accent : primaryText)
                Text(target.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: compact ? 10 : 12)).lineLimit(1)
                    .minimumScaleFactor(0.75).opacity(0.82)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(primaryText)
        .widgetURL(eventURL(event))
    }

    @ViewBuilder
    private func timer(_ event: CountdownEvent, targetDate: Date, size: CGFloat) -> some View {
        if elapsed(event) {
            Text(targetDate, style: .timer)
                .font(.system(size: size, weight: .medium, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.35)
                .multilineTextAlignment(.leading)
        } else if targetDate > entry.date {
            Text(timerInterval: entry.date...targetDate, countsDown: true, showsHours: true)
                .font(.system(size: size, weight: .light, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.35)
                .multilineTextAlignment(.leading)
        } else {
            Text("00:00:00")
                .font(.system(size: size, weight: .light, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.35)
                .accessibilityLabel("Момент настал")
        }
    }

    private func eventURL(_ event: CountdownEvent) -> URL? {
        if entry.manual { return URL(string: "moment://widgets") }
        return URL(string: "moment://event/\(event.id.uuidString)")
    }
}
