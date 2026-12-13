import SwiftUI

struct CountdownFocus: View {
    let eventID: UUID
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var keepAwake = false
    @State private var savedIdleSetting: Bool?

    var body: some View {
        ZStack {
            if let event = store.events.first(where: { $0.id == eventID }) {
                background(for: event)
                GeometryReader { geometry in
                    TimelineView(.periodic(from: .distantPast, by: 1)) { context in
                        let now = context.date
                        let time = event.remaining(at: now)
                        let diameter = min(geometry.size.width * 0.81, geometry.size.height * 0.43, 470)
                        VStack(spacing: 14) {
                            Spacer(minLength: 0)
                            Image(systemName: event.symbol)
                                .font(.title.weight(.semibold))
                                .foregroundStyle(event.theme.color)
                                .accessibilityHidden(true)
                            Text(event.title)
                                .font(.system(size: min(geometry.size.width * 0.09, 46),
                                              weight: .semibold, design: .rounded))
                                .lineLimit(3).minimumScaleFactor(0.56)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 22)
                            Spacer(minLength: 0)
                            ring(time: time, diameter: diameter, progress: event.progress(at: now),
                                 color: event.theme.color)
                            if time.days > 0 { clock(time, width: diameter) }
                            Spacer(minLength: 0)
                            Text(event.nextOccurrence(after: now).formatted(date: .long, time: .standard))
                                .font(.body.monospacedDigit()).foregroundStyle(.white.opacity(0.84))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 18)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .accessibilityIdentifier("focusCountdown")
            } else {
                ContentUnavailableView("Событие удалено", systemImage: "calendar.badge.minus")
            }
        }
        .safeAreaInset(edge: .top) {
            HStack {
                Button {
                    keepAwake.toggle()
                    updateIdleTimer()
                } label: {
                    Label("Не гасить экран", systemImage: keepAwake ? "sun.max.fill" : "sun.max")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(keepAwake ? Palette.ink : .white)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(keepAwake ? Palette.aqua : .white.opacity(0.12), in: Capsule())
                }
                .accessibilityAddTraits(keepAwake ? .isSelected : [])
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.12), in: Circle())
                }
                .accessibilityLabel("Закрыть")
                .accessibilityIdentifier("closeFocus")
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
        }
        .foregroundStyle(.white)
        .background(Palette.background)
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, _ in updateIdleTimer() }
        .onDisappear { restoreIdleTimer() }
    }

    private func background(for event: CountdownEvent) -> some View {
        ZStack {
            RadialGradient(colors: [event.theme.color.opacity(0.22), Palette.background],
                           center: .center, startRadius: 0, endRadius: 460)
            if let data = event.photoData, let image = UIImage(data: data) {
                GeometryReader { geometry in
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                        .overlay(.black.opacity(0.62))
                }
            }
        }
        .ignoresSafeArea()
    }

    private func ring(time: CountdownComponents, diameter: CGFloat, progress: Double, color: Color) -> some View {
        ZStack {
            Circle().stroke(.white.opacity(0.12), lineWidth: 5)
            Circle().trim(from: 0, to: progress)
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if time.isFinished {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark").font(.largeTitle).foregroundStyle(color)
                    Text("Момент настал").font(.title2.bold()).multilineTextAlignment(.center)
                }
                .frame(width: diameter * 0.72)
            } else if time.days > 0 {
                VStack(spacing: 2) {
                    Text(String(time.days))
                        .font(.system(size: diameter * 0.36, weight: .light, design: .rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.3)
                    Text("ДНИ").tracking(3).font(.caption.bold()).foregroundStyle(color)
                }
                .frame(width: diameter * 0.8)
            } else {
                clock(time, width: diameter * 0.86)
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .combine)
    }

    private func clock(_ time: CountdownComponents, width: CGFloat) -> some View {
        VStack(spacing: 6) {
            Text(String(format: "%02d:%02d:%02d", time.hours, time.minutes, time.seconds))
                .font(.system(size: width * 0.21, weight: .light, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
            Text("ЧАСЫ : МИН : СЕК").font(.caption2.weight(.semibold)).tracking(1.6)
                .foregroundStyle(.white.opacity(0.75))
        }
        .frame(width: width)
    }

    private func updateIdleTimer() {
        if keepAwake && scenePhase == .active {
            if savedIdleSetting == nil { savedIdleSetting = UIApplication.shared.isIdleTimerDisabled }
            UIApplication.shared.isIdleTimerDisabled = true
        } else {
            restoreIdleTimer()
        }
    }

    private func restoreIdleTimer() {
        if let savedIdleSetting {
            UIApplication.shared.isIdleTimerDisabled = savedIdleSetting
            self.savedIdleSetting = nil
        }
    }
}
