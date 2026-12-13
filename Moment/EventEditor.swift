import SwiftUI
import PhotosUI
import UIKit
import ImageIO

struct EventEditor: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let original: CountdownEvent?
    private let source: CountdownEvent?
    private let initialDate: Date
    private let onSaved: () -> Void
    @State private var selectedTemplate: EventTemplate?
    @State private var choosingSeconds = false
    @State private var photoFailed = false
    @State private var showConflict = false
    @State private var title: String
    @State private var date: Date
    @State private var seconds: Int
    @State private var symbol: String
    @State private var theme: EventTheme
    @State private var note: String
    @State private var category: String
    @State private var photoData: Data?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var reminderOffsets: Set<Int>
    @State private var customReminderAmount = 2
    @State private var customReminderUnit: CustomReminderUnit = .days
    @State private var repeatsAnnually: Bool
    @State private var timeZoneID: String
    @State private var saveError: String?
    private enum Field: Hashable { case title, note }
    @FocusState private var focusedField: Field?

    private enum ReminderChoice: Int, CaseIterable, Identifiable {
        case week = 604_800
        case day = 86_400
        case hour = 3_600
        case moment = 0

        var id: Int { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .week: return "За неделю"
            case .day: return "За день"
            case .hour: return "За час"
            case .moment: return "В момент события"
            }
        }
    }

    private enum CustomReminderUnit: String, CaseIterable, Identifiable {
        case minutes, hours, days, weeks

        var id: String { rawValue }
        var seconds: Int {
            switch self {
            case .minutes: return 60
            case .hours: return 3_600
            case .days: return 86_400
            case .weeks: return 604_800
            }
        }
        var title: LocalizedStringKey {
            switch self {
            case .minutes: return "Минуты"
            case .hours: return "Часы"
            case .days: return "Дни"
            case .weeks: return "Недели"
            }
        }
        var shortName: String {
            switch self {
            case .minutes: return String(localized: "м")
            case .hours: return String(localized: "ч")
            case .days: return String(localized: "д")
            case .weeks: return String(localized: "н")
            }
        }
    }

    private let symbols = ["sparkles", "airplane", "gift", "heart", "music.note", "gamecontroller", "graduationcap", "sun.max", "house", "flag.checkered", "party.popper", "moon.stars"]

    init(event: CountdownEvent? = nil, duplicate: Bool = false, onSaved: @escaping () -> Void = {}) {
        self.onSaved = onSaved
        original = duplicate ? nil : event
        let initial = event?.nextOccurrence(after: .now)
            ?? Calendar.current.date(byAdding: .day, value: 1, to: .now)!
        source = event
        initialDate = initial
        _title = State(initialValue: event?.title ?? "")
        _date = State(initialValue: initial)
        _seconds = State(initialValue: event == nil ? 0 : Calendar.current.component(.second, from: initial))
        _symbol = State(initialValue: event?.symbol ?? "sparkles")
        _theme = State(initialValue: event?.theme ?? .aqua)
        _note = State(initialValue: event?.note ?? "")
        _category = State(initialValue: event?.category ?? "personal")
        _photoData = State(initialValue: event?.photoData)
        _reminderOffsets = State(initialValue: Set(event?.reminderOffsets ?? []))
        _repeatsAnnually = State(initialValue: event?.repeatsAnnually ?? false)
        _timeZoneID = State(initialValue: event?.timeZoneID ?? "")
    }

    private var targetDate: Date {
        EventTime.withSeconds(seconds, on: date, calendar: editorCalendar)
    }

    private var editorCalendar: Calendar {
        var calendar = Calendar.current
        if let zone = TimeZone(identifier: timeZoneID) {
            calendar.timeZone = zone
        }
        return calendar
    }

    private var formattedTargetDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .medium
        formatter.timeZone = editorCalendar.timeZone
        return formatter.string(from: targetDate)
    }

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                if source == nil { templates }
                Section {
                    HStack(spacing: 16) {
                        Image(systemName: symbol)
                            .font(.system(size: 28)).foregroundStyle(theme.color)
                            .frame(width: 50, height: 56)
                        TextField("Название события", text: $title)
                            .font(.headline).focused($focusedField, equals: .title)
                            .onChange(of: title) { _, value in title = String(value.prefix(60)) }
                            .accessibilityLabel("Название события")
                            .accessibilityIdentifier("eventTitleField")
                    }
                } header: { Text("Чего ждём?") }
                timing
                Section("Настроение") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(symbols, id: \.self) { item in
                            Button { symbol = item } label: {
                                Image(systemName: item).font(.system(size: 21))
                                    .frame(maxWidth: .infinity).frame(height: 46)
                                    .foregroundStyle(symbol == item ? Palette.ink : .white.opacity(0.7))
                                    .background(symbol == item ? theme.color : Palette.surface,
                                                in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(symbolName(item))
                            .accessibilityAddTraits(symbol == item ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 6)
                    HStack(spacing: 10) {
                        ForEach(EventTheme.allCases) { item in
                            Button { theme = item } label: {
                                Circle().fill(item.color).frame(width: 34, height: 34)
                                    .overlay {
                                        if item == theme {
                                            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                                                .foregroundStyle(Palette.ink)
                                        }
                                    }
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item.name)
                            .accessibilityAddTraits(item == theme ? .isSelected : [])
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                Section("Пара слов для себя") {
                    TextField("Почему этот день особенный?", text: $note, axis: .vertical)
                        .focused($focusedField, equals: .note)
                        .lineLimit(3...5)
                        .onChange(of: note) { _, value in note = String(value.prefix(240)) }
                }
                Section("Категория") {
                    Picker("Категория", selection: $category) {
                        Text("Личное").tag("personal")
                        Text("Игры").tag("games")
                        Text("Путешествия").tag("travel")
                        Text("Праздники").tag("celebration")
                        Text("Другое").tag("other")
                    }
                }
                Section("Фотография") {
                    if let photoData, let image = UIImage(data: photoData) {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(height: 150).clipped().clipShape(RoundedRectangle(cornerRadius: 12))
                        Button("Удалить фото", role: .destructive) { self.photoData = nil; selectedPhoto = nil }
                    }
                    PhotosPicker("Выбрать фото", selection: $selectedPhoto, matching: .images)
                    if selectedPhoto != nil { ProgressView("Загрузка фото…") }
                    if photoFailed { Text("Не удалось открыть фото. Попробуйте другое.").foregroundStyle(.orange) }
                }
                Section("Повторение") {
                    Toggle("Повторять каждый год", isOn: $repeatsAnnually)
                    if repeatsAnnually {
                        Text("Например, для дней рождения. Для 29 февраля в невисокосный год будет использоваться 28 февраля.")
                            .font(.footnote).foregroundStyle(Palette.muted)
                    }
                }
                Section {
                    ForEach(ReminderChoice.allCases) { choice in
                        Toggle(choice.title, isOn: reminderBinding(for: choice.rawValue))
                    }
                    Text("При первом сохранении напоминаний iOS запросит доступ к уведомлениям. Уже прошедшее время напоминания не отправляется.")
                        .font(.footnote).foregroundStyle(Palette.muted)
                } header: { Text("Напоминания") }
                Section {
                    HStack(spacing: 8) {
                        Text("За")
                        Text(String(customReminderAmount)).monospacedDigit()
                        Stepper("Количество", value: $customReminderAmount,
                                in: 1...max(1, 180 * 86_400 / customReminderUnit.seconds))
                            .labelsHidden()
                        Picker("Единица", selection: $customReminderUnit) {
                            ForEach(CustomReminderUnit.allCases) { unit in
                                Text(unit.title).tag(unit)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .onChange(of: customReminderUnit) { _, unit in
                            customReminderAmount = min(customReminderAmount, 180 * 86_400 / unit.seconds)
                        }
                    }
                    Button {
                        reminderOffsets.insert(customReminderAmount * customReminderUnit.seconds)
                    } label: {
                        Label("Добавить своё напоминание", systemImage: "plus.circle")
                    }
                    .disabled(reminderOffsets.contains(customReminderAmount * customReminderUnit.seconds))

                    ForEach(customReminderOffsets, id: \.self) { offset in
                        HStack {
                            Label(customReminderDescription(offset), systemImage: "bell")
                            Spacer()
                            Button(role: .destructive) { reminderOffsets.remove(offset) } label: {
                                Image(systemName: "minus.circle")
                            }
                            .accessibilityLabel("Удалить напоминание")
                        }
                    }
                } header: { Text("Свои напоминания") } footer: {
                    Text("Выберите интервал до 180 дней до события.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .task(id: selectedPhoto) {
                guard let item = selectedPhoto else { return }
                photoFailed = false
                let data = await Self.loadPhoto(item)
                guard !Task.isCancelled, selectedPhoto == item else { return }
                if let data { photoData = data } else { photoFailed = true }
                selectedPhoto = nil
            }
            .alert("Не удалось сохранить", isPresented: Binding(
                get: { saveError != nil }, set: { if !$0 { saveError = nil } }
            )) { Button("Понятно") { saveError = nil } } message: { Text(saveError ?? "") }
            .confirmationDialog("Событие изменилось на другом устройстве", isPresented: $showConflict,
                                titleVisibility: .visible) {
                Button("Сохранить как копию") { save(asCopy: true) }
                Button("Отмена", role: .cancel) {}
            } message: { Text("Сохраните свои правки отдельным событием или закройте редактор.") }
            .navigationTitle(original == nil ? "Новый момент" : "Изменить момент")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { save() }
                        .accessibilityIdentifier("saveEventButton")
                        .fontWeight(.semibold)
                        .disabled(cleanTitle.isEmpty || targetDate <= .now || !store.isLoaded || selectedPhoto != nil)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Готово") { focusedField = nil }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var templates: some View {
        Section {
            let minimum: CGFloat = dynamicTypeSize.isAccessibilitySize ? 260 : 144
            LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 8)], spacing: 8) {
                ForEach(EventTemplate.allCases) { item in
                    let selected = selectedTemplate == item
                    Button {
                        selectedTemplate = item
                        symbol = item.symbol
                        theme = item.theme
                        category = item.category
                        repeatsAnnually = item == .birthday
                        reminderOffsets = item.reminders
                    } label: {
                        Label(item.title, systemImage: item.symbol)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(selected ? Palette.ink : item.theme.color)
                            .lineLimit(dynamicTypeSize > .large ? 2 : 1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(selected ? item.theme.color : Palette.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("template-\(item.rawValue)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } header: { Text("Начать с шаблона") }
    }

    private var zoneBinding: Binding<String> {
        Binding(get: { timeZoneID }, set: { newID in
            let previous = editorCalendar
            timeZoneID = newID
            date = EventTime.keepingWallTime(date, from: previous, to: editorCalendar)
        })
    }

    private var timing: some View {
        Section {
            DatePicker("Дата и время", selection: $date, displayedComponents: [.date, .hourAndMinute])
                .environment(\.calendar, editorCalendar)
                .environment(\.timeZone, editorCalendar.timeZone)
            Button {
                choosingSeconds.toggle()
            } label: {
                HStack {
                    Text("Секунды").foregroundStyle(.primary)
                    Spacer()
                    Text(String(format: "%02d", seconds)).monospacedDigit().foregroundStyle(theme.color)
                    Image(systemName: choosingSeconds ? "chevron.up" : "chevron.down")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Секунды")
            .accessibilityValue(Text(verbatim: String(format: "%02d", seconds)))
            .accessibilityIdentifier("editSeconds")
            if choosingSeconds {
                Picker("Секунды", selection: $seconds) {
                    ForEach(0..<60, id: \.self) { value in
                        Text(String(format: "%02d", value)).tag(value)
                    }
                }
                .labelsHidden().pickerStyle(.wheel).frame(height: 120).clipped()
            }
            NavigationLink {
                TimeZonePicker(selection: zoneBinding, date: date)
            } label: {
                LabeledContent("Часовой пояс", value: timeZoneID.isEmpty
                               ? String(localized: "Местный") : EventTime.label(for: editorCalendar.timeZone, at: date))
            }
            .accessibilityValue(timeZoneID.isEmpty ? String(localized: "Местный") : EventTime.label(for: editorCalendar.timeZone, at: date))
            .accessibilityIdentifier("eventTimeZone")
            Menu {
                Button("Через 5 минут") { setTime(.now.addingTimeInterval(300)) }
                Button("Через час") { setTime(.now.addingTimeInterval(3_600)) }
                Button("Завтра в полночь") {
                    if let midnight = editorCalendar.dateInterval(of: .day, for: .now)?.end { setTime(midnight) }
                }
            } label: {
                Label("Быстрая дата", systemImage: "clock.badge")
            }
        } header: {
            Text("Тот самый момент")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(formattedTargetDate)
                if !timeZoneID.isEmpty {
                    Text("На этом устройстве — \(targetDate.formatted(date: .abbreviated, time: .standard))")
                }
                if targetDate <= .now { Text("Выберите дату и время в будущем.").foregroundStyle(.orange) }
            }
        }
    }

    private func setTime(_ value: Date) {
        date = value
        seconds = editorCalendar.component(.second, from: value)
    }

    private nonisolated static func loadPhoto(_ item: PhotosPickerItem) async -> Data? {
        guard let data = try? await item.loadTransferable(type: Data.self), !Task.isCancelled,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1440
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.8)
    }

    private func save(asCopy: Bool = false) {
        guard !cleanTitle.isEmpty, selectedPhoto == nil else { return }
        guard targetDate > .now else {
            saveError = String(localized: "Выберите дату и время в будущем.")
            return
        }
        if !asCopy, let original, store.events.first(where: { $0.id == original.id }) != original {
            showConflict = true
            return
        }
        let preserveAnnualDate = source?.repeatsAnnually == true && repeatsAnnually
            && editorCalendar.isDate(targetDate, inSameDayAs: initialDate)
            && timeZoneID == (source?.timeZoneID ?? "")
        let startYear = editorCalendar.component(.year, from: targetDate)
        let existing = asCopy ? nil : original
        let event = CountdownEvent(id: existing?.id ?? UUID(), title: cleanTitle, date: targetDate,
                                   createdAt: existing?.createdAt ?? .now, symbol: symbol, theme: theme,
                                   note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                                   reminderOffsets: Array(reminderOffsets).sorted(by: >),
                                   repeatsAnnually: repeatsAnnually,
                                   repeatMonth: preserveAnnualDate ? source?.repeatMonth : nil,
                                   repeatDay: preserveAnnualDate ? source?.repeatDay : nil,
                                   timeZoneID: timeZoneID.isEmpty ? nil : timeZoneID,
                                   repeatStartYear: preserveAnnualDate ? source?.repeatStartYear : startYear,
                                   category: category, photoData: photoData)
        if store.save(event) {
            onSaved()
            dismiss()
        } else {
            saveError = store.errorMessage
            store.errorMessage = nil
        }
    }

    private func reminderBinding(for offset: Int) -> Binding<Bool> {
        Binding(
            get: { reminderOffsets.contains(offset) },
            set: { enabled in
                if enabled { reminderOffsets.insert(offset) }
                else { reminderOffsets.remove(offset) }
            }
        )
    }

    private var customReminderOffsets: [Int] {
        let standard = Set(ReminderChoice.allCases.map(\.rawValue))
        return reminderOffsets.subtracting(standard).sorted(by: >)
    }

    private func customReminderDescription(_ offset: Int) -> String {
        let units = [CustomReminderUnit.weeks, .days, .hours, .minutes]
        if let unit = units.first(where: { offset >= $0.seconds && offset % $0.seconds == 0 }) {
            return "\(String(localized: "За")) \(offset / unit.seconds) \(unit.shortName)"
        }
        return "\(String(localized: "За")) \(offset) \(String(localized: "с"))"
    }

    private func symbolName(_ symbol: String) -> String {
        switch symbol {
        case "sparkles": return String(localized: "Мечта")
        case "airplane": return String(localized: "Путешествие")
        case "gift": return String(localized: "Подарок")
        case "heart": return String(localized: "Любовь")
        case "music.note": return String(localized: "Музыка")
        case "gamecontroller": return String(localized: "Игра")
        case "graduationcap": return String(localized: "Выпускной")
        case "sun.max": return String(localized: "Солнце")
        case "house": return String(localized: "Дом")
        case "flag.checkered": return String(localized: "Цель")
        case "party.popper": return String(localized: "Праздник")
        default: return String(localized: "Ночь")
        }
    }
}
