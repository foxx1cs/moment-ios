import SwiftUI
import UIKit

struct CountdownDisplay: View {
    let event: CountdownEvent
    let now: Date
    var style: ClockStyle? = nil
    var animated = true
    var large = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var components: CountdownComponents { event.displayTime(at: now) }
    private var design: Font.Design { event.appearance.typeface.design }
    private var clock: ClockStyle { style ?? event.appearance.clock }
    private var time: String {
        String(format: "%02d:%02d:%02d", components.hours, components.minutes, components.seconds)
    }

    var body: some View {
        Group {
            switch clock {
            case .ring:
                ring.frame(maxWidth: large ? 460 : 210).frame(maxWidth: .infinity)
            case .minimal:
                minimal
            case .digital, .flip:
                GeometryReader { geometry in
                    let width = geometry.size.width
                    HStack(alignment: .top, spacing: width * 0.02) {
                        column(components.days, label: "ДНИ", width: width)
                        if clock == .digital { separator(width) }
                        column(components.hours, label: "ЧАСЫ", width: width)
                        if clock == .digital { separator(width) }
                        column(components.minutes, label: "МИН", width: width)
                        if clock == .digital { separator(width) }
                        column(components.seconds, label: "СЕК", width: width)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .aspectRatio(clock == .flip ? 3.25 : 3.95, contentMode: .fit)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenTime)
    }

    private var spokenTime: Text {
        if components.isFinished && !event.countsUp { return Text("Момент настал") }
        let duration = Duration.seconds(components.totalSeconds)
        let units = duration.formatted(.units(allowed: [.days, .hours, .minutes, .seconds], width: .wide))
        if event.countsUp { return Text("Прошло: \(units)") }
        return Text("Осталось: \(units)")
    }

    private func column(_ value: Int, label: LocalizedStringKey, width: CGFloat) -> some View {
        VStack(spacing: width * 0.018) {
            if clock == .flip {
                FlipTile(value: value, design: design, size: width * 0.15,
                         moving: animated && !reduceMotion)
                    .frame(height: width * 0.215)
            } else {
                Text(String(format: "%02d", value))
                    .font(.system(size: width * 0.145, weight: .light, design: design))
                    .monospacedDigit().minimumScaleFactor(0.28).lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: width * 0.17)
            }
            Text(label)
                .font(.system(size: min(18, max(9, width * 0.032)), weight: .semibold))
                .tracking(1).lineLimit(1).minimumScaleFactor(0.7).opacity(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private func separator(_ width: CGFloat) -> some View {
        Text(":")
            .font(.system(size: width * 0.105, weight: .ultraLight))
            .opacity(0.48).frame(width: width * 0.021, height: width * 0.17)
            .accessibilityHidden(true)
    }

    private var minimal: some View {
        VStack(spacing: 6) {
            if components.days > 0 {
                Text(Duration.seconds(components.days * 86_400).formatted(.units(allowed: [.days], width: .wide)))
                    .font(large ? .title : .headline).lineLimit(1).minimumScaleFactor(0.55)
            }
            Text(time).font(.system(size: large ? 170 : 76, weight: .light, design: design))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.15).allowsTightening(true)
            Text("ЧАСЫ : МИН : СЕК").font(large ? .caption : .caption2).tracking(1.7).opacity(0.76)
        }
        .frame(maxWidth: .infinity)
    }

    private var ring: some View {
        GeometryReader { geometry in
            let d = min(geometry.size.width, geometry.size.height)
            ZStack {
                Circle().stroke(lineWidth: d * 0.022).opacity(0.15)
                Circle().trim(from: 0, to: event.progress(at: now))
                    .stroke(style: StrokeStyle(lineWidth: d * 0.022, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: d * 0.018) {
                    if components.days > 0 {
                        Text("\(components.days)")
                            .font(.system(size: d * 0.24, weight: .light, design: design))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.3)
                        Text("ДНИ").font(.system(size: d * 0.05, weight: .bold)).tracking(1.6)
                    }
                    Text(time)
                        .font(.system(size: d * (components.days > 0 ? 0.135 : 0.18), weight: .medium, design: design))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    Text("ЧАСЫ : МИН : СЕК").font(.system(size: max(8, d * 0.04))).tracking(1).opacity(0.8)
                }
                .frame(width: d * 0.78)
            }
            .frame(width: d, height: d).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(4)
    }
}

private struct FlipTile: View {
    let value: Int
    let design: Font.Design
    let size: CGFloat
    let moving: Bool
    @State private var previous: Int?

    var body: some View {
        ZStack {
            if moving {
                // Capture immutable faces before SwiftUI evaluates frames off
                // the main actor. Never read @State from the animator callback.
                let current = face(value)
                let old = face(previous ?? value)
                let oldTop = old.mask(half(top: true))
                let oldBottom = old.mask(half(top: false))
                let newBottom = current.mask(half(top: false))
                current.keyframeAnimator(initialValue: 1.0, trigger: value) { content, progress in
                    ZStack {
                        content
                        if progress < 1 {
                            oldBottom
                            if progress < 0.5 {
                                oldTop.rotation3DEffect(.degrees(-180 * progress), axis: (x: 1, y: 0, z: 0))
                            } else {
                                newBottom.rotation3DEffect(.degrees(180 * (1 - progress)), axis: (x: 1, y: 0, z: 0))
                            }
                        }
                    }
                } keyframes: { _ in
                    MoveKeyframe(0.0)
                    LinearKeyframe(1.0, duration: 0.42)
                }
                .onChange(of: value) { oldValue, _ in previous = oldValue }
            } else {
                face(value)
            }
            Rectangle().fill(.black.opacity(0.6)).frame(height: max(1, size * 0.02))
        }
        .clipShape(RoundedRectangle(cornerRadius: size * 0.19, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.19).stroke(.white.opacity(0.18)))
    }

    private func half(top: Bool) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(top ? Color.white : .clear)
            Rectangle().fill(top ? Color.clear : .white)
        }
    }

    private func face(_ number: Int) -> some View {
        Text(String(format: "%02d", number))
            .font(.system(size: size, weight: .semibold, design: design))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.24)
            .foregroundStyle(.white).padding(.horizontal, size * 0.08)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                VStack(spacing: 0) {
                    Color(red: 0.16, green: 0.17, blue: 0.21)
                    Color(red: 0.09, green: 0.10, blue: 0.13)
                }
            }
    }
}

struct EventHero: View {
    let event: CountdownEvent
    let now: Date
    private var targetDate: Date { event.nextOccurrence(after: now) }
    private var foreground: Color { event.usesLightText ? .white : Palette.ink }
    private var status: LocalizedStringKey {
        if event.countsUp { return "ПРОШЛО" }
        return targetDate > now ? "В ПРЕДВКУШЕНИИ" : "МОМЕНТ НАСТАЛ"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 21) {
            HStack {
                Image(systemName: event.symbol)
                    .font(.system(size: 24, weight: .medium))
                    .frame(width: 52, height: 52)
                    .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 18))
                Spacer()
                if event.isPrivate { Image(systemName: "lock.fill").font(.caption) }
                HStack(spacing: 6) {
                    Circle().frame(width: 5, height: 5)
                    Text(status).font(.system(size: 9, weight: .bold)).tracking(1)
                }
            }
            if event.appearance.numbersFirst { timer }
            VStack(alignment: .leading, spacing: 6) {
                Text(event.title)
                    .font(.system(size: 29, weight: .semibold, design: event.appearance.typeface.design))
                    .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                Text(targetDate.formatted(.dateTime.day().month(.wide).year().hour().minute().second()))
                    .font(.subheadline).opacity(0.82)
                if let zone = event.eventTimeZone, zone != .current {
                    Text(EventTime.label(for: zone, at: targetDate))
                        .font(.caption).opacity(0.85)
                    Text(targetDate, format: Date.FormatStyle(date: .abbreviated, time: .standard, timeZone: zone))
                        .font(.caption.monospacedDigit())
                }
                if event.repeatsAnnually {
                    Label("Повторяется каждый год", systemImage: "repeat")
                        .font(.system(size: 11, weight: .medium)).opacity(0.85)
                }
            }
            if !event.appearance.numbersFirst { timer }
            if event.appearance.clock != .ring {
                GeometryReader { geometry in
                    Capsule().fill(foreground.opacity(0.16))
                    Capsule().fill(foreground.opacity(0.78))
                        .frame(width: max(0, geometry.size.width * event.progress(at: now)))
                }
                .frame(height: 3).accessibilityHidden(true)
            }
        }
        .padding(24)
        .foregroundStyle(foreground)
        .background { CardBackground(event: event, now: now) }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 30))
    }

    private var timer: some View { CountdownDisplay(event: event, now: now) }
}

extension CountdownEvent {
    var usesLightText: Bool { appearance.scene != .classic || photoData != nil }
}

struct CardBackground: View {
    let event: CountdownEvent
    let now: Date
    var animated = true

    var body: some View {
        if event.appearance.scene != .classic {
            SceneBackdrop(scene: event.appearance.scene, intensity: event.intensity(at: now), animated: animated)
                .overlay(.black.opacity(0.39))
        } else if let data = event.photoData {
            HeroPhoto(data: data, blur: event.appearance.blurRadius).equatable()
        } else {
            LinearGradient(colors: [event.theme.color, event.appearance.endColor?.color ?? event.theme.color.opacity(0.8)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .background(Palette.night)
                .overlay(alignment: .topTrailing) {
                    Circle().stroke(.white.opacity(0.14), lineWidth: 45)
                        .frame(width: 220, height: 220).offset(x: 90, y: -100)
                }
                .clipped()
        }
    }
}

struct HeroPhoto: View, Equatable {
    let data: Data
    let blur: Double

    var body: some View {
        GeometryReader { geometry in
            if let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped().blur(radius: blur, opaque: true)
                    .overlay(.black.opacity(0.56))
            } else {
                Palette.night
            }
        }
    }
}
