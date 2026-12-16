import SwiftUI
import AppIntents

enum MomentScheme: String, CaseIterable {
    case system, light, dark
    var value: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

private struct SchemePreference: ViewModifier {
    @AppStorage("appearance") private var theme = MomentScheme.system
    func body(content: Content) -> some View {
        content.preferredColorScheme(theme.value).tint(Palette.tint)
    }
}

extension View {
    func momentScheme() -> some View { modifier(SchemePreference()) }
}

enum MomentIcon: String, CaseIterable {
    case original = "AppIcon", midnight = "Midnight", dusk = "Dusk", aurora = "Aurora"
    var identifier: String? { self == .original ? nil : rawValue }
    var name: String {
        switch self {
        case .original: return String(localized: "Мята")
        case .midnight: return String(localized: "Полночь")
        case .dusk: return String(localized: "Закат")
        case .aurora: return String(localized: "Сияние")
        }
    }
    var color: Color {
        switch self {
        case .original: return .teal
        case .midnight: return Palette.night
        case .dusk: return .pink
        case .aurora: return .indigo
        }
    }
}

struct PreferencesView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var theme = MomentScheme.system
    @AppStorage("celebrate") private var celebrate = true
    @AppStorage("haptics") private var haptics = true
    @State private var selected = UIApplication.shared.alternateIconName
    @State private var iconError: String?
    @State private var changing = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Тема") {
                    Picker("Тема", selection: $theme) {
                        Text("Системная").tag(MomentScheme.system)
                        Text("Светлая").tag(MomentScheme.light)
                        Text("Тёмная").tag(MomentScheme.dark)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("appearancePicker")
                }
                Section("Значок приложения") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 68))], spacing: 16) {
                        ForEach(MomentIcon.allCases, id: \.self) { icon in
                            Button { change(to: icon) } label: {
                                VStack(spacing: 8) {
                                    Group {
                                        if let image = UIImage(named: icon.rawValue + "60x60") {
                                            Image(uiImage: image).resizable()
                                        } else {
                                            Text("M").font(.largeTitle.bold()).foregroundStyle(.white)
                                                .frame(maxWidth: .infinity, maxHeight: .infinity).background(icon.color)
                                        }
                                    }
                                    .frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                    .overlay(alignment: .bottomTrailing) {
                                        if icon.identifier == selected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .symbolRenderingMode(.palette).foregroundStyle(Palette.ink, Palette.aqua)
                                                .background(.white, in: Circle()).offset(x: 4, y: 4)
                                        }
                                    }
                                    Text(icon.name).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(changing || !UIApplication.shared.supportsAlternateIcons)
                            .accessibilityIdentifier("icon-" + icon.rawValue)
                            .accessibilityAddTraits(icon.identifier == selected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 8)
                    if !UIApplication.shared.supportsAlternateIcons {
                        Text("Смена значка недоступна на этом устройстве.").font(.footnote)
                    }
                    if let iconError { Text(iconError).font(.footnote).foregroundStyle(.orange) }
                }
                Section {
                    Toggle("Конфетти", isOn: $celebrate)
                    Toggle("Тактильный отклик", isOn: $haptics)
                } header: {
                    Text("В момент события")
                } footer: {
                    Text("Эффекты работают в открытом приложении. Настройки движения и вибрации iOS имеют приоритет.")
                }
                Section("Siri и «Команды»") {
                    Text("Попросите Siri назвать ближайшее событие или создать отсчёт в Moment. В «Командах» также можно открыть каталог.")
                    ShortcutsLink()
                        .frame(maxWidth: .infinity)
                }
                Section("Конфиденциальность") {
                    Text("Пометьте событие как личное в редакторе. Для просмотра потребуется Face ID, Touch ID или код устройства. Личные события остаются на устройстве.")
                    Text("При сворачивании приложения доступ блокируется. Чтобы заблокировать его сразу, нажмите на замок на главном экране.")
                }
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() }.accessibilityIdentifier("closePreferences") } }
        }
        .momentScheme()
    }

    private func change(to icon: MomentIcon) {
        guard !changing, selected != icon.identifier else { return }
        changing = true
        iconError = nil
        Task { @MainActor in
            defer { changing = false }
            do {
                try await UIApplication.shared.setAlternateIconName(icon.identifier)
                selected = UIApplication.shared.alternateIconName
            } catch {
                iconError = error.localizedDescription
            }
        }
    }
}

struct PrivateAccessButton: View {
    @EnvironmentObject private var store: EventStore
    @State private var working = false
    @State private var failure: String?
    var body: some View {
        Button {
            if store.hasPrivateAccess { store.lock(); return }
            working = true
            Task {
                defer { working = false }
                do { try await store.unlock() }
                catch { failure = error.localizedDescription }
            }
        } label: {
            Image(systemName: store.hasPrivateAccess ? "lock.open.fill" : "lock.fill")
                .frame(width: 40, height: 44).foregroundStyle(Palette.tint)
        }
        .disabled(working)
        .accessibilityLabel(store.hasPrivateAccess ? "Скрыть личные события" : "Открыть личные события")
        .accessibilityIdentifier("privacyLock")
        .alert("Не удалось открыть личные события", isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) {
            Button("Понятно") {}
        } message: { Text(failure ?? "") }
    }
}

struct TrashView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: EventStore
    @State private var confirm: DeletedEvent?
    @State private var error: String?
    var body: some View {
        NavigationStack {
            List {
                Section {
                    if store.deletedEvents.isEmpty {
                        ContentUnavailableView("Корзина пуста", systemImage: "trash")
                    }
                    ForEach(store.deletedEvents) { entry in
                        VStack(alignment: .leading, spacing: 12) {
                            Label(entry.event.title, systemImage: entry.event.isPrivate ? "lock.fill" : entry.event.symbol)
                                .font(.headline)
                            Text("Удаление \(entry.expiresAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.footnote).foregroundStyle(.secondary)
                            HStack {
                                Button("Восстановить") {
                                    if !store.restore(entry.id) { reportFailure() }
                                }
                                .accessibilityIdentifier("restoreEvent")
                                Spacer()
                                Button("Удалить навсегда", role: .destructive) { confirm = entry }
                            }
                            .buttonStyle(.borderless)
                            .font(.subheadline)
                        }
                        .padding(.vertical, 6)
                    }
                } footer: {
                    Text("События можно восстановить на этом устройстве в течение 30 дней. Корзина не входит в экспорт и синхронизацию.")
                }
            }
            .navigationTitle("Корзина")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if store.hasPrivateEvents { PrivateAccessButton() }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() }.accessibilityIdentifier("closeTrash") }
            }
            .confirmationDialog("Удалить навсегда?", isPresented: Binding(
                get: { confirm != nil }, set: { if !$0 { confirm = nil } }
            ), titleVisibility: .visible, presenting: confirm) { entry in
                Button("Удалить навсегда", role: .destructive) {
                    if !store.erase(entry.id) { reportFailure() }
                }
                Button("Отмена", role: .cancel) {}
            }
            .alert("Не удалось сохранить", isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } }
            )) {
                Button("Понятно") {}
            } message: { Text(error ?? "") }
        }
        .momentScheme()
    }

    private func reportFailure() {
        error = store.errorMessage ?? String(localized: "Событие больше недоступно.")
        store.errorMessage = nil
    }
}
