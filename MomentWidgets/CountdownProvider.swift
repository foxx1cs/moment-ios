import WidgetKit
import Foundation

struct CountdownEntry: TimelineEntry {
    let date: Date
    let event: CountdownEvent?
    var targetDate: Date? = nil
    var unavailable = false
    var deleted = false
    var manual = false
    var style: WidgetAppearance = .classic

    func styled(_ appearance: WidgetAppearance) -> Self {
        var entry = self
        entry.style = appearance
        return entry
    }
}

struct CountdownProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CountdownEntry {
        let preview = CountdownEvent.preview
        return CountdownEntry(date: .now, event: preview, targetDate: preview.date)
    }

    func snapshot(for configuration: CountdownConfiguration, in context: Context) async -> CountdownEntry {
        let entry = context.isPreview ? placeholder(in: context) : load(configuration, at: .now)
        return entry.styled(configuration.style)
    }

    func timeline(for configuration: CountdownConfiguration, in context: Context) async -> Timeline<CountdownEntry> {
        let now = Date.now
        let automatic = configuration.mode == .fromApp && configuration.event == nil
        let archive = automatic ? try? SharedStore.live().read().publicArchive : nil
        let current = load(configuration, at: now, archive: archive)
        var entries = [current]
        // System timer text draws seconds. Only actual event transitions need entries.
        while let last = entries.last, let target = last.targetDate, target > last.date,
              let event = last.event, entries.count < 16 {
            if let archive {
                let next = archive.featured(at: target)
                entries.append(CountdownEntry(date: target, event: next,
                                              targetDate: next?.nextOccurrence(after: target)))
            } else {
                entries.append(CountdownEntry(date: target, event: event,
                                              targetDate: event.nextOccurrence(after: target),
                                              manual: last.manual))
            }
            if target.timeIntervalSince(now) > 86_400 { break }
        }
        return Timeline(entries: entries.map { $0.styled(configuration.style) }, policy: .after(now.addingTimeInterval(3600)))
    }

    private func load(_ configuration: CountdownConfiguration, at now: Date, archive cached: EventArchive? = nil) -> CountdownEntry {
        if configuration.mode == .manual {
            let event = ManualWidgetEvent.make(title: configuration.manualTitle,
                                               date: configuration.targetDate,
                                               seconds: configuration.seconds, countsUp: configuration.countsUp, now: now)
            return CountdownEntry(date: now, event: event, targetDate: event?.date, manual: true)
        }
        do {
            let archive = try cached ?? SharedStore.live().read().publicArchive
            if let selected = configuration.event {
                let event = archive.events.first { $0.id.uuidString == selected.id }
                return CountdownEntry(date: now, event: event,
                                      targetDate: event?.nextOccurrence(after: now), deleted: event == nil)
            }
            let event = archive.featured(at: now)
            return CountdownEntry(date: now, event: event,
                                  targetDate: event?.nextOccurrence(after: now))
        } catch {
            return CountdownEntry(date: now, event: nil, unavailable: true)
        }
    }
}
