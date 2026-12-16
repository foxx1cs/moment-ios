import SwiftUI
import UIKit

@MainActor
final class CelebrationCenter: ObservableObject {
    static let shared = CelebrationCenter()

    struct Finish: Identifiable {
        let id = UUID()
        let eventID: UUID
        let title: String
        let began: Date
    }

    @Published private(set) var finish: Finish?
    private var timer: Task<Void, Never>?
    private var removal: Task<Void, Never>?

    func follow(_ events: [CountdownEvent]) {
        timer?.cancel()
        if let finish, !events.contains(where: { $0.id == finish.eventID && $0.reminderTitle == finish.title }) {
            self.finish = nil
        }
        let ticking = events.filter { !$0.countsUp }
        let start = Date.now
        timer = Task {
            var now = start
            while !Task.isCancelled {
                let targets = ticking.map { (event: $0, date: $0.nextOccurrence(after: now)) }
                guard let next = targets.filter({ $0.date > now }).min(by: { $0.date < $1.date }) else { return }
                do {
                    while next.date > .now {
                        try await Task.sleep(for: .seconds(max(0, min(86_400, next.date.timeIntervalSinceNow))))
                    }
                } catch { return }
                guard !Task.isCancelled else { return }
                now = .now
                if UIApplication.shared.applicationState == .active, now.timeIntervalSince(next.date) < 2 {
                    show(next.event, at: now)
                }
            }
        }
    }

    private func show(_ event: CountdownEvent, at now: Date) {
        removal?.cancel()
        finish = Finish(eventID: event.id, title: event.reminderTitle, began: now)
        if UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        removal = Task {
            do { try await Task.sleep(for: .seconds(3.6)) } catch { return }
            finish = nil
        }
    }
}

struct CelebrationLayer: View {
    @ObservedObject private var center = CelebrationCenter.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("celebrate") private var confetti = true
    var eventID: UUID?

    var body: some View {
        if let finish = center.finish, eventID == nil || finish.eventID == eventID {
            ZStack(alignment: .top) {
                if !reduceMotion && confetti {
                    TimelineView(.animation(minimumInterval: 1 / 30.0)) { frame in
                        let time = max(0, frame.date.timeIntervalSince(finish.began))
                        Canvas { context, size in
                            let colors: [Color] = [.mint, .yellow, .pink, .cyan, .orange, .purple]
                            for i in 0..<90 {
                                let f = Double(i)
                                let t = time - Double(i % 12) * 0.045
                                guard t > 0 else { continue }
                                let x = size.width * (0.5 + 0.45 * sin(f * 124.3)) + 25 * sin(t * 3 + f)
                                let y = size.height * (-0.08 + t * (0.18 + 0.1 * cos(f)) + 0.12 * t * t)
                                if y > size.height + 16 { continue }
                                var piece = context
                                piece.translateBy(x: x, y: y)
                                piece.rotate(by: .radians(f + t * (3 + sin(f) * 2)))
                                let rect = CGRect(x: -3, y: -5, width: 3 + abs(sin(f + t * 7)) * 4, height: 11)
                                piece.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(colors[i % colors.count]))
                            }
                        }
                    }
                    .ignoresSafeArea()
                }
                VStack(spacing: 4) {
                    Label("Момент настал", systemImage: "party.popper.fill").font(.headline)
                    Text(finish.title).font(.subheadline).lineLimit(2)
                }
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 24).padding(.vertical, 16)
                .background(Palette.aqua, in: RoundedRectangle(cornerRadius: 24))
                .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
                .padding(.top, 68).padding(.horizontal)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("celebrationBanner")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
        }
    }
}
