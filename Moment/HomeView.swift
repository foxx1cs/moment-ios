import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject private var store: EventStore
    @EnvironmentObject private var notificationRouter: NotificationRouter
    @Environment(\.scenePhase) private var scenePhase
    private enum Sheet: Hashable, Identifiable {
        case editor, guide, details(UUID), notifications, calendar, imported, sync, catalog, trash, settings
        var id: Self { self }
    }

    @State private var sheet: Sheet?
    @State private var queuedSheet: Sheet?
    @State private var referenceDate = Date.now
    @State private var showSearch = false
    @FocusState private var searchFocused: Bool
    private enum SectionMode { case future, elapsed, past }
    @State private var mode: SectionMode = .future
    @State private var searchQuery = ""
    @State private var selectedCategory = "all"
    @State private var sortByName = false
    @State private var importedCalendarEvent: CountdownEvent?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var backupDocument = EventBackupDocument(archive: EventArchive())
    @State private var showBackupAlert = false
    @State private var backupMessage = ""

    var body: some View {
        let nextChange = store.events.lazy.filter { !$0.countsUp }.map { $0.nextOccurrence(after: referenceDate) }
            .filter { $0 > referenceDate }.min()
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    header
                    if let event = store.visibleArchive.featured(at: referenceDate) {
                        Button { sheet = .details(event.id) } label: {
                            FeaturedCountdown(event: event)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("featuredEvent")
                        .accessibilityLabel(event.title)
                        .accessibilityValue(event.nextOccurrence(after: referenceDate).formatted(date: .long, time: .standard))
                        .accessibilityHint("Открыть событие")
                    } else if store.hasPrivateEvents && !store.hasPrivateAccess && !store.archive.events.isEmpty {
                        VStack(spacing: 12) {
                            PrivateAccessButton()
                            Text("Личные события скрыты").font(.headline)
                            Text("Нажмите на замок, чтобы открыть их.").font(.footnote).foregroundStyle(Palette.muted)
                        }
                        .padding(28).frame(maxWidth: .infinity)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 28))
                    } else {
                        emptyHero
                        catalogBanner
                    }
                    if !store.events.isEmpty { eventsSection(now: referenceDate) }
                    widgetBanner
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                .modifier(HomeCountdownClock(running: nextChange != nil || store.events.contains(where: { $0.countsUp })))
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background)
            .toolbar(.hidden, for: .navigationBar)
            .overlay { CelebrationLayer() }
            .sheet(item: $sheet, onDismiss: presentQueuedSheet, content: sheetContent)
            .task(id: nextChange) {
                // Only timer labels need a one-second cadence. Rebuild the list at a deadline.
                guard let nextChange else { return }
                do {
                    while nextChange > .now {
                        try await Task.sleep(for: .seconds(min(86_400, max(0, nextChange.timeIntervalSinceNow))))
                    }
                    referenceDate = .now
                } catch { return }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                referenceDate = .now
                store.reload(timeChanged: true)
            }
            .fileExporter(isPresented: $showExporter, document: backupDocument,
                          contentType: .json, defaultFilename: "Moment-Events") { result in
                if case .failure(let error) = result {
                    presentBackupMessage("\(String(localized: "Не удалось экспортировать резервную копию.")) \(error.localizedDescription)")
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                importBackup(result)
            }
            .alert(store.isLoaded ? "Не удалось сохранить данные" : "Не удалось открыть данные", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                if !store.isLoaded { Button("Повторить") { store.reload() } }
                Button("Понятно") { store.errorMessage = nil }
            } message: { Text(store.errorMessage ?? "") }
            .onChange(of: showImporter) { _, shown in if !shown { presentQueuedSheet() } }
            .onChange(of: showExporter) { _, shown in if !shown { presentQueuedSheet() } }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    referenceDate = .now
                    store.reload()
                }
            }
            .onChange(of: notificationRouter.pendingEventID, initial: true) { _, id in
                guard let id else { return }
                open(.details(id))
                notificationRouter.pendingEventID = nil
            }
            .onChange(of: notificationRouter.openCatalog, initial: true) { _, requested in
                guard requested else { return }
                open(.catalog)
                notificationRouter.openCatalog = false
            }
            .onOpenURL { url in
                guard url.scheme == "moment" else { return }
                if url.host == "widgets" {
                    open(.guide)
                } else if url.host == "event", let id = UUID(uuidString: url.lastPathComponent) {
                    open(.details(id))
                }
            }
        }
    }

    private func open(_ destination: Sheet) {
        if sheet == nil && !showImporter && !showExporter {
            sheet = destination
        } else if sheet != destination {
            queuedSheet = destination
        }
    }

    private func presentQueuedSheet() {
        referenceDate = .now
        if let next = queuedSheet {
            queuedSheet = nil
            sheet = next
        }
    }

    @ViewBuilder
    private func sheetContent(_ destination: Sheet) -> some View {
        switch destination {
        case .editor:
            EventEditor(onSaved: showNewEvent)
        case .settings:
            PreferencesView()
        case .trash:
            TrashView()
        case .catalog:
            CatalogView(onOpen: { id in
                queuedSheet = .details(id)
                sheet = nil
            }, onAdded: {
                selectedCategory = "all"
                mode = .future
                searchQuery = ""
                showSearch = false
            })
        case .guide:
            WidgetGuide()
        case .details(let id):
            EventDetail(eventID: id)
        case .notifications:
            NotificationStatusView()
        case .calendar:
            CalendarImportView { event in
                importedCalendarEvent = event
                queuedSheet = .imported
                sheet = nil
            }
        case .imported:
            EventEditor(event: importedCalendarEvent, duplicate: true, onSaved: showNewEvent)
        case .sync:
            if let sync = store.folderSync { FolderSyncView(sync: sync) }
        }
    }

    private func showNewEvent(_ event: CountdownEvent) {
        selectedCategory = "all"
        searchQuery = ""
        showSearch = false
        mode = event.countsUp ? .elapsed : .future
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Moment")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
            Spacer(minLength: 6)
            if store.hasPrivateEvents || store.hasPrivateAccess { PrivateAccessButton() }
            Button { sheet = .catalog } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.title3).frame(width: 40, height: 44)
            }
            .accessibilityLabel("Каталог")
            .accessibilityIdentifier("openCatalog")
            .disabled(!store.isLoaded)
            Button { sheet = .editor } label: {
                Image(systemName: "plus")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(Palette.tint)
                    .frame(width: 48, height: 48)
                    .background(Palette.surface, in: Circle())
            }
            .accessibilityLabel("Создать событие")
            .accessibilityIdentifier("addEventButton")
            .disabled(!store.isLoaded)
            Menu {
                Button("Настройки", systemImage: "gearshape") { sheet = .settings }
                    .accessibilityIdentifier("openSettings")
                Button("Корзина", systemImage: "trash") { sheet = .trash }
                    .accessibilityIdentifier("openTrash")
                Divider()
                Button("Импорт из календаря", systemImage: "calendar.badge.plus") { sheet = .calendar }
                Button("Состояние уведомлений", systemImage: "bell.badge") { sheet = .notifications }
                if store.folderSync != nil {
                    Button("Синхронизация", systemImage: "arrow.triangle.2.circlepath.icloud") { sheet = .sync }
                }
                Divider()
                Button("Экспортировать события", systemImage: "square.and.arrow.up") {
                    backupDocument = EventBackupDocument(archive: store.archive)
                    showExporter = true
                }
                Button("Импортировать резервную копию", systemImage: "square.and.arrow.down") {
                    showImporter = true
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 38, height: 48)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Ещё")
            .accessibilityIdentifier("moreButton")
            .disabled(!store.isLoaded)
        }
        .alert("Резервная копия", isPresented: $showBackupAlert) {
            Button("Понятно", role: .cancel) {}
        } message: { Text(backupMessage) }
    }

    private func presentBackupMessage(_ message: String) {
        backupMessage = message
        showBackupAlert = true
    }

    private func importBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let imported = try EventBackupDocument.decode(Data(contentsOf: url))
            guard let count = store.mergeImported(imported) else {
                let message = store.errorMessage ?? String(localized: "Не удалось импортировать резервную копию.")
                store.errorMessage = nil
                presentBackupMessage(message)
                return
            }
            let message = count == 0
                ? String(localized: "Новых событий не найдено. Текущие события сохранены.")
                : "\(String(localized: "Добавлено событий:")) \(count)."
            presentBackupMessage(message)
        } catch {
            presentBackupMessage("\(String(localized: "Не удалось импортировать резервную копию.")) \(error.localizedDescription)")
        }
    }

    private var emptyHero: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Image(systemName: "sparkles").font(.system(size: 32))
                Spacer()
                Text("ВАШ ПЕРВЫЙ МОМЕНТ").font(.system(size: 9, weight: .bold)).tracking(1.5)
            }
            Text("Впереди —\nчто-то хорошее.")
                .font(.system(size: 36, weight: .semibold, design: .rounded))
            Text("Путешествие, встреча или большая мечта.\nНачните отсчёт до важного.")
                .font(.subheadline).opacity(0.7)
            Button { sheet = .editor } label: {
                Label("Создать событие", systemImage: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, 20).padding(.vertical, 15)
                    .foregroundStyle(.white)
                    .background(Palette.ink, in: Capsule())
            }
            .accessibilityIdentifier("createEventButton")
            .disabled(!store.isLoaded)
        }
        .foregroundStyle(Palette.ink)
        .padding(26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.aqua.gradient, in: RoundedRectangle(cornerRadius: 30))
    }

    private var catalogBanner: some View {
        Button { sheet = .catalog } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 9) {
                    Label("Каталог событий", systemImage: "square.grid.2x2")
                        .font(.system(.headline, design: .rounded))
                    Text("Игры, кино и праздники").font(.subheadline)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.body.bold())
                    .frame(width: 38, height: 38).background(.black.opacity(0.35), in: Circle())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22).padding(.vertical, 30)
            .background {
                SceneBackdrop(scene: .sunset, intensity: 0.84)
                    .overlay(LinearGradient(colors: [.black.opacity(0.58), .clear],
                                            startPoint: .leading, endPoint: .trailing))
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("browseCatalog")
        .disabled(!store.isLoaded)
    }

    private func eventsSection(now: Date) -> some View {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let events = store.events.compactMap { event -> (event: CountdownEvent, date: Date)? in
            guard selectedCategory == "all" || event.category == selectedCategory,
                  query.isEmpty || event.title.localizedStandardContains(query)
                    || event.note.localizedStandardContains(query) else { return nil }
            let date = event.nextOccurrence(after: now)
            let section: SectionMode = event.countsUp ? .elapsed : (date > now ? .future : .past)
            guard section == mode else { return nil }
            return (event, date)
        }.sorted {
            if sortByName { return $0.event.title.localizedStandardCompare($1.event.title) == .orderedAscending }
            return mode != .future ? $0.date > $1.date : $0.date < $1.date
        }
        return LazyVStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text("Мои события").font(.headline)
                Text("\(events.count)").font(.subheadline).foregroundStyle(Palette.muted)
                Spacer()
                Button {
                    showSearch.toggle()
                    searchFocused = showSearch
                    if !showSearch { searchQuery = "" }
                } label: {
                    Image(systemName: showSearch ? "xmark" : "magnifyingglass")
                        .frame(width: 40, height: 44)
                }
                .accessibilityLabel(showSearch ? "Очистить поиск" : "Поиск событий и заметок")
                .accessibilityIdentifier("toggleSearch")
                Menu {
                    Picker("Категория", selection: $selectedCategory) {
                        Text("Все категории").tag("all")
                        ForEach(EventGroup.available(in: store.events), id: \.self) { key in
                            Text(EventGroup.name(key)).tag(key)
                        }
                    }
                    Picker("Сортировка", selection: $sortByName) {
                        Text("По дате").tag(false)
                        Text("По названию").tag(true)
                    }
                } label: {
                    Image(systemName: selectedCategory == "all" && !sortByName
                          ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                        .font(.title3).frame(width: 40, height: 44)
                }
                .accessibilityLabel("Фильтры и сортировка")
            }
            groupBar
            if showSearch {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Palette.muted)
                    TextField("Поиск событий и заметок", text: $searchQuery)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("eventSearchField")
                        .focused($searchFocused)
                    if !searchQuery.isEmpty {
                        Button { searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Palette.muted)
                        }
                        .accessibilityLabel("Очистить поиск")
                    }
                }
                .font(.system(size: 14))
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 15))
            }
            Picker("События", selection: $mode) {
                Text("Впереди").tag(SectionMode.future)
                Text("С момента").tag(SectionMode.elapsed)
                Text("Завершённые").tag(SectionMode.past)
            }
            .pickerStyle(.segmented)
            if events.isEmpty {
                Text(!query.isEmpty || selectedCategory != "all"
                     ? "События не найдены. Попробуйте другой запрос."
                     : mode == .past ? "Здесь будут ваши прошедшие моменты."
                     : mode == .elapsed ? "Выберите «С момента» в редакторе, чтобы считать прошедшее время."
                     : "Добавьте то, чего ждёте с нетерпением.")
                    .font(.subheadline).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 20)
            } else {
                ForEach(events, id: \.event.id) { item in
                    let event = item.event
                    let pinned = store.archive.pinnedID == event.id
                    Button { sheet = .details(event.id) } label: {
                        EventRow(event: event, target: item.date, pinned: pinned)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if pinned || event.countsUp || item.date > now {
                            Button(pinned ? "Открепить" : "Сделать главным", systemImage: pinned ? "pin.slash" : "pin") {
                                store.togglePin(event)
                            }
                        }
                        Button("Открыть", systemImage: "arrow.up.right") { sheet = .details(event.id) }
                    }
                }
            }
        }
    }

    @ViewBuilder private var groupBar: some View {
        let categories = Set(store.events.map(\.category))
        if categories.count > 1 || selectedCategory != "all" {
            let keys = EventGroup.available(in: store.events).filter { categories.contains($0) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["all"] + keys, id: \.self) { key in
                        let selected = selectedCategory == key
                        Button { selectedCategory = key } label: {
                            Text(key == "all" ? String(localized: "Все") : EventGroup.name(key))
                                .font(.subheadline.weight(.medium)).lineLimit(1)
                                .foregroundStyle(selected ? Palette.ink : Color.primary)
                                .padding(.horizontal, 15).frame(minHeight: 40)
                                .background(selected ? Palette.aqua : Palette.surface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
    }

    private var widgetBanner: some View {
        Button { sheet = .guide } label: {
            HStack(spacing: 14) {
                Image(systemName: "lock.rectangle.stack")
                    .font(.system(size: 25, weight: .light))
                    .foregroundStyle(Palette.tint)
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.widgetsAvailable ? "Всегда перед глазами" : "Виджет с ручной настройкой")
                        .font(.system(size: 14, weight: .semibold))
                    Text(store.widgetsAvailable ? "Отсчёт на экране блокировки" : "Название и дата задаются в виджете")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
            }
            .padding(20)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.05)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("openWidgetGuide")
    }
}

private extension EnvironmentValues {
    @Entry var homeCountdownDate: Date = .now
}

// Share one instant between the hero and visible rows. Filtering and sorting stay
// outside the timeline, and only countdowns read this environment value.
private struct HomeCountdownClock: ViewModifier {
    let running: Bool

    func body(content: Content) -> some View {
        if running {
            TimelineView(.periodic(from: .distantPast, by: 1)) { context in
                content.environment(\.homeCountdownDate, context.date)
            }
        } else {
            content.environment(\.homeCountdownDate, .now)
        }
    }
}

private struct FeaturedCountdown: View {
    @Environment(\.homeCountdownDate) private var now
    let event: CountdownEvent

    var body: some View { EventHero(event: event, now: now) }
}

private struct EventRow: View {
    @Environment(\.homeCountdownDate) private var now
    let event: CountdownEvent
    let target: Date
    let pinned: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                Image(systemName: event.symbol)
                    .font(.system(size: 21))
                    .foregroundStyle(event.theme.accent)
                    .frame(width: 48, height: 52)
                    .background(event.theme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(event.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
                        if event.isPrivate { Image(systemName: "lock.fill").font(.caption2) }
                        if pinned { Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Palette.tint) }
                    }
                    Text(target.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: 11)).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 4) {
                    let time = event.displayTime(at: now)
                    Text(time.isFinished && !event.countsUp ? "✓" : String(format: "%02d:%02d:%02d", time.hours, time.minutes, time.seconds))
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .monospacedDigit().foregroundStyle(event.theme.accent)
                    Group {
                        if time.isFinished && !event.countsUp {
                            Text("Настал")
                        } else if time.days > 0 {
                            Text(Duration.seconds(time.days * 86_400).formatted(.units(allowed: [.days], width: .wide)))
                        }
                    }
                    .font(.system(size: 10)).foregroundStyle(Palette.muted)
                }
            }
            ProgressView(value: event.progress(at: now))
                .tint(event.theme.accent)
                .padding(.leading, 62)
                .scaleEffect(y: 0.7)
                .accessibilityLabel(event.countsUp ? "Прогресс текущих суток" : "Прогресс до события")
        }
        .padding(15)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22))
    }
}

#Preview {
    HomeView()
        .environmentObject(EventStore())
        .environmentObject(NotificationRouter.shared)
        .environmentObject(LiveActivityManager.shared)
}
