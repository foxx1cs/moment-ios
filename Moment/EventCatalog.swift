import SwiftUI

struct CatalogEntry: Identifiable {
    enum Kind: String, CaseIterable {
        case games, movies, celebration
        var name: String { EventGroup.name(rawValue) }
        var symbol: String {
            switch self {
            case .games: return "gamecontroller.fill"
            case .movies: return "film.fill"
            case .celebration: return "party.popper.fill"
            }
        }
    }

    let id: String
    let title: String
    let kind: Kind
    let date: Date
    let scene: SceneStyle
    let source: URL?

    func event(createdAt now: Date = .now) -> CountdownEvent {
        let color: EventTheme = kind == .games ? .violet : kind == .movies ? .peach : .aqua
        return CountdownEvent(title: title, date: date, createdAt: now, symbol: kind.symbol,
                              theme: color, category: kind.rawValue,
                              appearance: CardAppearance(scene: scene), catalogID: id)
    }

    static func upcoming(at now: Date, zone: TimeZone = .current) -> [CatalogEntry] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var results: [CatalogEntry] = []
        func add(_ id: String, _ title: String, _ kind: Kind, _ month: Int, _ day: Int,
                 _ scene: SceneStyle, _ link: String? = nil) {
            let holiday = kind == .celebration
            let first = holiday ? calendar.component(.year, from: now) : 2027
            for year in first...(first + (holiday ? 1 : 0)) {
                guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
                      date > now else { continue }
                results.append(CatalogEntry(id: holiday ? "\(id)-\(year)" : id, title: title, kind: kind,
                                            date: date, scene: scene, source: link.flatMap(URL.init(string:))))
                break
            }
        }

        // Announced release days. No exact worldwide unlock time is implied.
        add("armatus", "Armatus", .games, 1, 7, .rain,
            "https://www.gematsu.com/2026/08/armatus-launches-january-7-2027")
        add("danganronpa", "Danganronpa 2×2", .games, 1, 14, .neon,
            "https://www.gematsu.com/2026/09/danganronpa-2x2-launches-january-14-2027")
        add("stranger", "Stranger Than Heaven", .games, 1, 15, .sunset,
            "https://www.gematsu.com/2026/06/stranger-than-heaven-launches-january-15-2027")
        add("persona", "Persona 4 Revival", .games, 2, 18, .neon,
            "https://www.gematsu.com/2026/06/persona-4-revival-launches-february-18-2027")
        add("fable", "Fable", .games, 2, 23, .aurora,
            "https://www.gematsu.com/2026/06/fable-launches-february-23-2027")
        add("sonic4", "Sonic the Hedgehog 4", .movies, 3, 19, .neon,
            "https://www.hollywoodreporter.com/movies/movie-news/sonic-the-hedgehog-4-release-1236114155/")
        add("starfighter", "Star Wars: Starfighter", .movies, 5, 28, .stars,
            "https://www.starwars.com/films/star-wars-starfighter")
        add("spiderverse", "Spider-Man: Beyond the Spider-Verse", .movies, 6, 18, .sunset,
            "https://deadline.com/2025/09/spider-man-beyond-the-spider-verse-release-date-1236462687/")
        add("shrek5", "Shrek 5", .movies, 6, 30, .aurora,
            "https://www.universalpictures.com/movies/shrek-5")

        add("new-year", String(localized: "Новый год"), .celebration, 1, 1, .stars)
        add("love", String(localized: "День всех влюблённых"), .celebration, 2, 14, .sunset)
        add("march", String(localized: "Международный женский день"), .celebration, 3, 8, .aurora)
        add("summer", String(localized: "Первый день лета"), .celebration, 6, 1, .sunset)
        add("halloween", String(localized: "Хэллоуин"), .celebration, 10, 31, .neon)
        add("christmas", String(localized: "Рождество • 25 декабря"), .celebration, 12, 25, .stars)
        return results.sorted { $0.date < $1.date }
    }
}

struct CatalogView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now
    @State private var filter = "all"
    @State private var query = ""
    @State private var error: String?
    let onOpen: (UUID) -> Void
    let onAdded: () -> Void

    var body: some View {
        NavigationStack {
            let entries = CatalogEntry.upcoming(at: date).filter {
                (filter == "all" || $0.kind.rawValue == filter) &&
                    (query.isEmpty || $0.title.localizedStandardContains(query))
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Picker("Каталог", selection: $filter) {
                        Text("Все").tag("all")
                        ForEach(CatalogEntry.Kind.allCases, id: \.self) { kind in
                            Text(kind.name).tag(kind.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text("Отсчёт до местной полуночи. Для фильмов указаны даты выхода в США. Расписание может меняться. Время можно уточнить в редакторе.")
                        .font(.footnote).foregroundStyle(Palette.muted)
                    if entries.isEmpty { ContentUnavailableView.search(text: query) }
                    ForEach(entries) { entry in row(entry) }
                }
                .padding().frame(maxWidth: 650)
            }
            .background(Palette.background)
            .navigationTitle("Каталог")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Поиск по каталогу")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() }.accessibilityIdentifier("closeCatalog") } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in date = .now }
            .alert("Не удалось сохранить", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Понятно") {}
            } message: { Text(error ?? "") }
        }
        .momentScheme()
    }

    private func row(_ item: CatalogEntry) -> some View {
        let existing = store.events.first { $0.catalogID == item.id }
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Label(item.kind.name, systemImage: item.kind.symbol).font(.caption.weight(.medium))
                    if let link = item.source {
                        Link(destination: link) {
                            Image(systemName: "arrow.up.right.square").frame(width: 30, height: 28)
                        }
                        .accessibilityLabel("Источник даты")
                    }
                }
                Text(item.title).font(.system(.title3, design: .rounded, weight: .bold))
                Text(item.date.formatted(date: .long, time: .omitted)).font(.subheadline)
            }
            Spacer(minLength: 0)
            Button {
                if let existing { onOpen(existing.id) }
                else if item.date <= .now { date = .now }
                else if store.save(item.event()) { onAdded() }
                else { error = store.errorMessage; store.errorMessage = nil }
            } label: {
                Image(systemName: existing == nil ? "plus" : "checkmark")
                    .font(.headline).frame(width: 46, height: 46)
                    .foregroundStyle(Palette.ink).background(.white, in: Circle())
            }
            .accessibilityLabel(existing == nil ? "Добавить событие" : "Открыть событие")
            .accessibilityValue(item.title)
            .accessibilityIdentifier("catalog-" + item.id)
        }
        .padding(18).foregroundStyle(.white)
        .background {
            SceneBackdrop(scene: item.scene, intensity: 0.6, animated: false)
                .overlay(.black.opacity(0.35))
        }
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
    }
}
