import SwiftUI

struct CountdownFocus: View {
    let eventID: UUID
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var keepAwake = false
    @State private var savedIdleSetting: Bool?
    @State private var cinema: Bool?
    @State private var clock: ClockStyle?
    @State private var controls = true

    private var event: CountdownEvent? { store.events.first { $0.id == eventID } }

    var body: some View {
        ZStack {
            if let event {
                TimelineView(.periodic(from: .distantPast, by: 1)) { context in
                    let now = context.date
                    GeometryReader { geo in
                        layout(event, at: now, size: geo.size)
                    }
                    .background { backdrop(event, now: now).ignoresSafeArea() }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { controls.toggle() }
                }
                .accessibilityAction(named: Text("Показать или скрыть кнопки")) { controls.toggle() }
                .accessibilityIdentifier("focusCountdown")
            } else {
                ContentUnavailableView("Событие удалено", systemImage: "calendar.badge.minus")
            }
        }
        .safeAreaInset(edge: .top) {
            if controls || event == nil { toolbar }
        }
        .foregroundStyle(.white)
        .background(Palette.night.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .tint(.white)
        .statusBarHidden(!controls)
        .persistentSystemOverlays(controls ? .automatic : .hidden)
        .overlay { CelebrationLayer(eventID: eventID) }
        .onChange(of: scenePhase) { _, _ in updateIdleTimer() }
        .onChange(of: event?.id) { _, id in if id == nil { restoreIdleTimer() } }
        .onDisappear { restoreIdleTimer() }
    }

    private func isCinema(_ event: CountdownEvent) -> Bool {
        cinema ?? (event.appearance.scene == .sunset)
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            if let event {
                Button {
                    keepAwake.toggle()
                    updateIdleTimer()
                } label: {
                    ViewThatFits(in: .horizontal) {
                        Label("Не гасить экран", systemImage: keepAwake ? "sun.max.fill" : "sun.max")
                            .font(.subheadline.weight(.medium)).fixedSize()
                        Image(systemName: keepAwake ? "sun.max.fill" : "sun.max")
                    }
                    .foregroundStyle(keepAwake ? Palette.ink : .white)
                    .padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44)
                    .background(keepAwake ? Palette.aqua : .white.opacity(0.14), in: Capsule())
                }
                .accessibilityLabel("Не гасить экран")
                .accessibilityIdentifier("keepAwake")
                .accessibilityAddTraits(keepAwake ? .isSelected : [])
                Spacer(minLength: 0)
                Button { cinema = !isCinema(event) } label: {
                    Image(systemName: "film")
                        .foregroundStyle(isCinema(event) ? Palette.ink : .white)
                        .frame(width: 44, height: 44)
                        .background(isCinema(event) ? Palette.aqua : .white.opacity(0.14), in: Circle())
                }
                .accessibilityLabel("Кинематографический режим")
                .accessibilityIdentifier("cinematicMode")
                .accessibilityAddTraits(isCinema(event) ? .isSelected : [])
                Menu {
                    Picker("Стиль счётчика", selection: Binding(
                        get: { clock ?? event.appearance.clock }, set: { clock = $0 }
                    )) {
                        ForEach(ClockStyle.allCases, id: \.self) { style in
                            Text(style.name).tag(style)
                        }
                    }
                } label: {
                    Image(systemName: "clock").frame(width: 44, height: 44)
                        .background(.white.opacity(0.14), in: Circle())
                }
                .accessibilityLabel("Стиль счётчика")
            } else {
                Spacer()
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.14), in: Circle())
            }
            .accessibilityLabel("Закрыть")
            .accessibilityIdentifier("closeFocus")
        }
        .padding(.horizontal, 16).padding(.top, 6)
    }

    private func layout(_ event: CountdownEvent, at now: Date, size: CGSize) -> some View {
        let wide = size.width > size.height
        let current = clock ?? event.appearance.clock
        let finished = !event.countsUp && event.nextOccurrence(after: now) <= now
        let h = size.height
        let w = size.width
        let diameter = max(80, min(w * 0.83, h * (wide ? 0.86 : 0.52), 450))
        let maxWidth = max(80, min(w * 0.91, h * (wide ? 2.0 : 1.4), 840))
        let title = Text(event.title)
            .font(.system(size: min(w * 0.091, h * 0.104, 49), weight: .semibold,
                          design: event.appearance.typeface.design))
            .lineLimit(wide && current != .ring ? 1 : 3).minimumScaleFactor(0.5)
            .multilineTextAlignment(.center).padding(.horizontal, 12)
        let date = Text(event.nextOccurrence(after: now).formatted(date: .long, time: .standard))
            .font(.system(size: min(18, max(12, h * 0.053)), design: .rounded))
            .monospacedDigit().foregroundStyle(.white.opacity(0.88))
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            .padding(.horizontal, 14)
        let status = Label(event.countsUp ? "ПРОШЛО" : "В ПРЕДВКУШЕНИИ", systemImage: event.symbol)
            .font(.caption.weight(.bold)).tracking(1.7)
        let timer = CountdownDisplay(event: event, now: now, style: current, large: true)
            .frame(width: current == .ring ? diameter : maxWidth,
                   height: current == .ring ? diameter : min(h * 0.63, maxWidth * 0.38))
        return Group {
            if finished {
                VStack(spacing: 15) {
                    Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(event.theme.color)
                    Text("Момент настал").font(.title2.bold())
                    title
                    date
                }
            } else if wide && current == .ring {
                HStack(spacing: 8) {
                    VStack(spacing: 14) { status; title; date }.frame(maxWidth: .infinity)
                    timer
                }
                .padding(.horizontal, 16)
            } else {
                VStack(spacing: wide ? 5 : 14) {
                    Spacer(minLength: 0)
                    if !wide { status }
                    title
                    if !wide { Spacer(minLength: 0) }
                    timer
                    if !wide { Spacer(minLength: 0) }
                    date
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(width: w, height: h)
        .shadow(color: .black.opacity(0.24), radius: 5, y: 1)
    }

    @ViewBuilder private func backdrop(_ event: CountdownEvent, now: Date) -> some View {
        let chosen = isCinema(event) ? SceneStyle.sunset : event.appearance.scene == .sunset ? .classic : event.appearance.scene
        if chosen != .classic {
            SceneBackdrop(scene: chosen, intensity: event.intensity(at: now))
                .overlay(.black.opacity(0.25))
        } else if let data = event.photoData {
            HeroPhoto(data: data, blur: event.appearance.blurRadius).equatable()
        } else {
            RadialGradient(colors: [event.theme.color.opacity(0.24), Palette.night],
                           center: .center, startRadius: 0, endRadius: 500)
        }
    }

    private func updateIdleTimer() {
        if keepAwake && scenePhase == .active && event != nil {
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
