import SwiftUI
import UIKit

struct CountdownDisplay: View {
    let components: CountdownComponents
    var compact = false

    var body: some View {
        HStack(alignment: .top, spacing: compact ? 5 : 8) {
            unit(components.days, label: "ДНИ")
            separator
            unit(components.hours, label: "ЧАСЫ")
            separator
            unit(components.minutes, label: "МИН")
            separator
            unit(components.seconds, label: "СЕК")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenTime)
    }

    private var spokenTime: Text {
        guard !components.isFinished else { return Text("Момент настал") }
        let duration = Duration.seconds(components.totalSeconds)
        let units = duration.formatted(.units(allowed: [.days, .hours, .minutes, .seconds], width: .wide))
        return Text("Осталось: \(units)")
    }

    private func unit(_ value: Int, label: LocalizedStringKey) -> some View {
        VStack(spacing: 8) {
            Text(String(format: "%02d", value))
                .font(.system(size: compact ? 28 : 44, weight: .light, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.45)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .tracking(1.5)
                .opacity(0.55)
        }
    }

    private var separator: some View {
        Text(":")
            .font(.system(size: compact ? 24 : 34, weight: .ultraLight))
            .opacity(0.3)
            .padding(.top, compact ? 0 : 4)
            .accessibilityHidden(true)
    }
}

struct EventHero: View {
    let event: CountdownEvent
    let now: Date

    private var targetDate: Date { event.nextOccurrence(after: now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Image(systemName: event.symbol)
                    .font(.system(size: 24, weight: .medium))
                    .frame(width: 52, height: 52)
                    .background(.white.opacity(0.28), in: RoundedRectangle(cornerRadius: 18))
                Spacer()
                Label(targetDate > now ? "В ПРЕДВКУШЕНИИ" : "МОМЕНТ НАСТАЛ", systemImage: "circle.fill")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1)
                    .labelStyle(StatusLabelStyle())
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(event.title)
                    .font(.system(size: 29, weight: .semibold, design: .rounded))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(targetDate.formatted(.dateTime.day().month(.wide).year().hour().minute().second()))
                    .font(.subheadline)
                    .opacity(0.65)
                if let zone = event.eventTimeZone, zone != .current {
                    Text(EventTime.label(for: zone, at: targetDate))
                        .font(.caption).opacity(0.8)
                    Text(targetDate, format: Date.FormatStyle(date: .abbreviated, time: .standard, timeZone: zone))
                        .font(.caption.monospacedDigit())
                }
                if event.repeatsAnnually {
                    Label("Повторяется каждый год", systemImage: "repeat")
                        .font(.system(size: 10, weight: .medium))
                        .opacity(0.7)
                }
            }
            CountdownDisplay(components: event.remaining(at: now))
            GeometryReader { geometry in
                Capsule().fill((event.photoData == nil ? Palette.ink : .white).opacity(0.15))
                Capsule().fill((event.photoData == nil ? Palette.ink : .white).opacity(0.7))
                    .frame(width: max(0, geometry.size.width * event.progress(at: now)))
            }
            .frame(height: 3)
            .accessibilityHidden(true)
        }
        .padding(24)
        .foregroundStyle(event.photoData == nil ? Palette.ink : .white)
        .background {
            RoundedRectangle(cornerRadius: 30)
                .fill(LinearGradient(colors: [event.theme.color, event.theme.color.opacity(0.82)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    if let data = event.photoData { HeroPhoto(data: data).equatable() }
                }
                .overlay(alignment: .topTrailing) {
                    Circle().stroke(.white.opacity(0.12), lineWidth: 45)
                        .frame(width: 220, height: 220).offset(x: 90, y: -100)
                        .clipped()
                }
                .clipShape(RoundedRectangle(cornerRadius: 30))
        }
        .contentShape(RoundedRectangle(cornerRadius: 30))
    }
}

private struct HeroPhoto: View, Equatable {
    let data: Data

    var body: some View {
        GeometryReader { geometry in
            if let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                    .overlay(.black.opacity(0.58))
            } else {
                Color.black.opacity(0.58)
            }
        }
    }
}

private struct StatusLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 5))
            configuration.title
        }
    }
}
