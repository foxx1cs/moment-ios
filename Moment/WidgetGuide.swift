import SwiftUI
import WidgetKit

struct WidgetGuide: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss

    @State private var style = WidgetAppearance.classic
    @State private var previewDate = Date.now

    private var sample: CountdownEntry {
        let event = CountdownEvent.preview
        return CountdownEntry(date: previewDate, event: event, targetDate: event.date, style: style)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if !store.widgetsAvailable {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Настройте виджет вручную", systemImage: "slider.horizontal.3")
                                .font(.headline)
                            Text("Для выбора события из приложения нужны App Groups в подписи приложения и виджета. Выберите «Вручную», чтобы указать название, дату, время и секунды прямо в настройках виджета.")
                                .font(.subheadline)
                        }
                        .foregroundStyle(Palette.tint)
                        .padding(20)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                    }
                    VStack(spacing: 18) {
                        Image(systemName: "lock.fill").font(.title2).foregroundStyle(Palette.tint)
                        Text("Ближе с каждой\nсекундой.")
                            .font(.system(size: 34, weight: .semibold, design: .rounded))
                            .multilineTextAlignment(.center)
                        Picker("Стиль виджета", selection: $style) {
                            ForEach(WidgetAppearance.allCases, id: \.self) { appearance in
                                Text(appearance.name).tag(appearance)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("widgetStylePreview")
                        CountdownWidgetFace(entry: sample, family: .systemMedium)
                            .padding(16)
                            .frame(maxWidth: 350).frame(height: 164)
                            .background { WidgetBackdrop(entry: sample) }
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .allowsHitTesting(false)
                        Text("ПРИМЕР ВИДЖЕТА").font(.system(size: 9, weight: .semibold)).tracking(2)
                            .foregroundStyle(Palette.muted)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    step(1, "Добавьте Moment", "На главном экране зажмите пустую область → «Изменить» или «+» → «Добавить виджет» → Moment. На экране блокировки добавьте его в область под часами.")
                    step(2, "Откройте настройки виджета", "На главном экране зажмите виджет → «Изменить виджет». На экране блокировки нажмите на него в режиме настройки.")
                    step(3, "Выберите «Вручную»", "Укажите название, дату и время. Поле «Секунды» позволяет задать точный момент. Этот режим не требует доступа к событиям приложения.")
                    if store.widgetsAvailable {
                        step(4, "Или выберите «Из приложения»", "Выберите сохранённое событие. Его изменения будут передаваться виджету автоматически.")
                    }
                    step(store.widgetsAvailable ? 5 : 4, "Выберите стиль виджета", "Для главного экрана доступны «Классика», «Горизонт» и «Орбита». В ручном режиме включите «С момента», чтобы считать время после указанной даты.")
                    Label("Если нижние поля не видны, проведите вверх внутри настроек виджета.",
                          systemImage: "hand.draw")
                        .font(.subheadline)
                    Text("Ручная настройка хранится отдельно для каждого виджета. Изменение события в приложении не меняет ручной отсчёт.")
                        .font(.footnote).foregroundStyle(Palette.muted)
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Как работают секунды", systemImage: "info.circle")
                            .font(.subheadline.weight(.semibold))
                        Text("Системный таймер показывает общее число часов, минуты и секунды. Например, 9 дней — это 216 часов. В приложении дни выделены отдельно.")
                        Text("iOS сама обновляет таймер. В Always-On, энергосбережении и при сниженной частоте обновления секунды могут быть скрыты или обновляться реже. Приложение не может принудительно изменить это поведение.")
                        Text("После окончания отсчёт останавливается на нуле. Обновление подписи и смена события в виджете могут происходить с задержкой iOS.")
                    }
                    .font(.footnote).foregroundStyle(Palette.muted)
                    .padding(20).background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                }
                .padding(24)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .background(Palette.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
        .momentScheme()
    }

    private func step(_ number: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text("\(number)").font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.tint).frame(width: 32, height: 32)
                .background(Palette.tint.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text(LocalizedStringKey(title)).font(.system(size: 16, weight: .semibold))
                Text(LocalizedStringKey(text)).font(.system(size: 14)).foregroundStyle(Palette.muted)
            }
        }
    }
}
