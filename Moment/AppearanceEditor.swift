import SwiftUI

enum EventGroup {
    static let builtIn = ["personal", "games", "travel", "work", "movies", "celebration", "other"]
    static func name(_ category: String) -> String {
        switch category {
        case "personal": return String(localized: "Личное")
        case "games": return String(localized: "Игры")
        case "travel": return String(localized: "Путешествия")
        case "work": return String(localized: "Работа")
        case "movies": return String(localized: "Кино")
        case "celebration": return String(localized: "Праздники")
        case "other": return String(localized: "Другое")
        default: return category.hasPrefix("custom:") ? String(category.dropFirst(7)) : category
        }
    }

    static func resolve(_ input: String, among groups: [String]) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = String(trimmed.prefix(28)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else { return nil }
        return groups.first { name($0).localizedCaseInsensitiveCompare(candidate) == .orderedSame }
            ?? "custom:" + candidate
    }

    static func available(in events: [CountdownEvent]) -> [String] {
        let known = Set(events.map(\.category))
        return builtIn + known.subtracting(builtIn).sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
    }
}

extension ClockStyle {
    var name: String {
        switch self {
        case .digital: return String(localized: "Цифры")
        case .flip: return String(localized: "Перекидные")
        case .minimal: return String(localized: "Минимализм")
        case .ring: return String(localized: "Кольцо")
        }
    }
}

extension CardFont {
    var name: String {
        switch self {
        case .rounded: return String(localized: "Округлый")
        case .serif: return String(localized: "С засечками")
        case .mono: return String(localized: "Моноширинный")
        case .standard: return String(localized: "Системный")
        }
    }
    var design: Font.Design {
        switch self {
        case .rounded: return .rounded
        case .serif: return .serif
        case .mono: return .monospaced
        case .standard: return .default
        }
    }
}

extension SceneStyle {
    var name: String {
        switch self {
        case .classic: return String(localized: "Классика")
        case .stars: return String(localized: "Звёзды")
        case .aurora: return String(localized: "Сияние")
        case .rain: return String(localized: "Дождь")
        case .neon: return String(localized: "Неон")
        case .sunset: return String(localized: "Кинозакат")
        }
    }
}

struct AppearanceEditor: View {
    @Binding var style: CardAppearance
    @Binding var theme: EventTheme
    let preview: CountdownEvent

    private var sample: CountdownEvent {
        var event = preview
        event.appearance = style
        event.theme = theme
        return event
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                TimelineView(.periodic(from: .distantPast, by: 1)) { context in
                    EventHero(event: sample, now: context.date)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Стиль счётчика").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135))], spacing: 8) {
                        ForEach(ClockStyle.allCases, id: \.self) { clock in
                            Button { style.clock = clock } label: {
                                Text(clock.name).font(.subheadline.weight(.medium))
                                    .frame(maxWidth: .infinity, minHeight: 46)
                                    .foregroundStyle(clock == style.clock ? Palette.ink : Color.primary)
                                    .background(clock == style.clock ? theme.color : Palette.surface,
                                                in: RoundedRectangle(cornerRadius: 15))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("clock-" + clock.rawValue)
                            .accessibilityAddTraits(style.clock == clock ? .isSelected : [])
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Фон").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96))], spacing: 12) {
                        ForEach(SceneStyle.allCases, id: \.self) { scene in
                            Button { style.scene = scene } label: {
                                sceneTile(scene)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("scene-" + scene.rawValue)
                            .accessibilityAddTraits(scene == style.scene ? .isSelected : [])
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Шрифт").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 125))], spacing: 8) {
                        ForEach(CardFont.allCases, id: \.self) { font in
                            let selected = style.typeface == font
                            Button { style.typeface = font } label: {
                                Text(font.name)
                                    .font(.system(.subheadline, design: font.design, weight: .medium))
                                    .minimumScaleFactor(0.75).lineLimit(1)
                                    .padding(.horizontal, 4)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .foregroundStyle(selected ? Palette.ink : Color.primary)
                                    .background(selected ? theme.color : Palette.background,
                                                in: RoundedRectangle(cornerRadius: 13))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("font-" + font.rawValue)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    Toggle("Цифры над названием", isOn: $style.numbersFirst)
                        .accessibilityIdentifier("numbersFirst")
                    if style.scene == .classic {
                        if preview.photoData == nil {
                            Divider()
                            HStack {
                                Text("Цвет")
                                Spacer()
                                Picker("Цвет", selection: $theme) {
                                    ForEach(EventTheme.allCases) { color in Text(color.name).tag(color) }
                                }.labelsHidden()
                            }
                            HStack {
                                Text("Конец градиента")
                                Spacer()
                                Picker("Конец градиента", selection: $style.endColor) {
                                    Text("Авто").tag(Optional<EventTheme>.none)
                                    ForEach(EventTheme.allCases) { color in Text(color.name).tag(Optional(color)) }
                                }.labelsHidden().accessibilityIdentifier("gradientEnd")
                            }
                        } else {
                            Label("Размытие фотографии", systemImage: "drop.halffull")
                            Slider(value: $style.blur, in: 0...24, step: 1)
                                .accessibilityLabel("Размытие фотографии")
                        }
                    }
                }
                .padding().background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                if style.scene != .classic {
                    Text("Фотография и градиент доступны на фоне «Классика».")
                        .font(.footnote).foregroundStyle(Palette.muted)
                }
                Button("Сбросить оформление") { style = CardAppearance() }
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(18).frame(maxWidth: 620)
        }
        .background(Palette.background)
        .navigationTitle("Оформление")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sceneTile(_ scene: SceneStyle) -> some View {
        VStack(spacing: 7) {
            ZStack(alignment: .topTrailing) {
                if scene == .classic {
                    LinearGradient(colors: [theme.color, style.endColor?.color ?? theme.color.opacity(0.7)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                } else {
                    SceneBackdrop(scene: scene, intensity: 0.62, animated: false)
                }
                if scene == style.scene {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette).foregroundStyle(Palette.ink, .white).padding(7)
                }
            }
            .frame(height: 74).clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(scene == style.scene ? Palette.tint : .clear, lineWidth: 2))
            Text(scene.name).font(.caption.weight(.medium))
        }
    }
}
