import SwiftUI
import UIKit

struct EventImageShareSheet: View {
    let event: CountdownEvent

    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var renderFailed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
                        .padding(.horizontal, 22)

                    ShareLink(item: Image(uiImage: image),
                              preview: SharePreview(event.title, image: Image(uiImage: image))) {
                        Label("Поделиться карточкой", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(16)
                            .background(Palette.aqua, in: Capsule())
                            .foregroundStyle(Palette.background)
                    }
                    .padding(.horizontal, 22)
                    .accessibilityIdentifier("shareRenderedImage")
                } else if renderFailed {
                    ContentUnavailableView("Не удалось создать карточку", systemImage: "photo.badge.exclamationmark")
                } else {
                    ProgressView("Подготовка карточки…")
                        .tint(Palette.aqua)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.background)
            .navigationTitle("Карточка события")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { renderCard() }
    }

    @MainActor
    private func renderCard() {
        guard image == nil else { return }
        image = Self.render(event, at: .now)
        renderFailed = image == nil
    }

    @MainActor
    static func render(_ event: CountdownEvent, at now: Date) -> UIImage? {
        guard !event.isPrivate else { return nil }
        let renderer = ImageRenderer(
            content: EventShareCard(event: event, now: now)
                .environment(\.colorScheme, .dark)
                .frame(width: 360, height: 640)
        )
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

private struct EventShareCard: View {
    let event: CountdownEvent
    let now: Date
    private var target: Date { event.nextOccurrence(after: now) }
    private var label: LocalizedStringKey {
        if event.countsUp { return "ПРОШЛО" }
        return event.repeatsAnnually ? "СЛЕДУЮЩАЯ ДАТА" : "ДО ВАШЕГО СОБЫТИЯ"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("MOMENT").font(.system(size: 13, weight: .bold)).tracking(5)
                Spacer()
                Image(systemName: event.symbol)
                    .font(.system(size: 22, weight: .medium))
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.20), in: RoundedRectangle(cornerRadius: 16))
            }
            Spacer(minLength: 0)
            if event.appearance.numbersFirst { timer }
            VStack(alignment: .leading, spacing: 12) {
                Text(label)
                    .font(.system(size: 11, weight: .bold)).tracking(2.4).opacity(0.8)
                Text(event.title)
                    .font(.system(size: 36, weight: .semibold, design: event.appearance.typeface.design))
                    .lineLimit(3).minimumScaleFactor(0.58)
            }
            if !event.appearance.numbersFirst { timer }
            Spacer(minLength: 0)
            Rectangle().frame(height: 1).opacity(0.25)
            Text(target.formatted(.dateTime.day().month(.wide).year().hour().minute().second().timeZone()))
                .font(.system(size: 15, weight: .medium)).opacity(0.88)
            if event.repeatsAnnually {
                Text("ПОВТОРЯЕТСЯ КАЖДЫЙ ГОД").font(.system(size: 10, weight: .bold)).tracking(1.7)
            }
        }
        .padding(30)
        .frame(width: 360, height: 640)
        .foregroundStyle(event.usesLightText ? .white : Palette.ink)
        .background { CardBackground(event: event, now: now, animated: false) }
    }

    @ViewBuilder private var timer: some View {
        if !event.countsUp && target <= now {
            Text("МОМЕНТ НАСТАЛ").font(.system(size: 25, weight: .semibold, design: .rounded))
        } else {
            CountdownDisplay(event: event, now: now, animated: false)
                .frame(maxHeight: event.appearance.clock == .ring ? 210 : 120)
        }
    }
}
