import SwiftUI

enum EventTime {
    static func withSeconds(_ seconds: Int, on date: Date, calendar: Calendar) -> Date {
        // Preserve the chosen occurrence of a repeated minute at the DST transition.
        guard let start = calendar.dateInterval(of: .minute, for: date)?.start else { return date }
        return start.addingTimeInterval(TimeInterval(seconds))
    }

    static func keepingWallTime(_ date: Date, from old: Calendar, to new: Calendar) -> Date {
        guard old.timeZone != new.timeZone else { return date }
        let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        return new.date(from: old.dateComponents(fields, from: date)) ?? date
    }

    static func label(for zone: TimeZone, at date: Date) -> String {
        let seconds = zone.secondsFromGMT(for: date)
        let offset = String(format: "UTC%@%02d:%02d", seconds < 0 ? "−" : "+",
                            abs(seconds) / 3600, abs(seconds) / 60 % 60)
        let city = zone.identifier.split(separator: "/").last.map(String.init) ?? zone.identifier
        return "\(city.replacingOccurrences(of: "_", with: " ")) · \(offset)"
    }
}

struct TimeZonePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: String
    let date: Date
    @State private var query = ""
    @State private var cities: [City] = []

    private struct City: Identifiable {
        let id: String
        let name: String
        let label: String

        static func all(at date: Date) async -> [City] {
            let formatter = DateFormatter()
            formatter.dateFormat = "VVV"
            return TimeZone.knownTimeZoneIdentifiers.compactMap { id -> City? in
                guard let zone = TimeZone(identifier: id) else { return nil }
                formatter.timeZone = zone
                return City(id: id, name: formatter.string(from: date), label: EventTime.label(for: zone, at: date))
            }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    var body: some View {
        List {
            if query.isEmpty {
                row(id: "", name: String(localized: "Текущий часовой пояс"),
                    label: EventTime.label(for: .current, at: date))
            }
            if cities.isEmpty {
                ProgressView()
            } else {
                let matches = cities.filter {
                    query.isEmpty || $0.name.localizedStandardContains(query)
                        || $0.id.localizedStandardContains(query) || $0.label.localizedStandardContains(query)
                }
                if matches.isEmpty { ContentUnavailableView.search(text: query) }
                ForEach(matches) { city in
                    row(id: city.id, name: city.name, label: city.label)
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Город или часовой пояс")
        .navigationTitle("Часовой пояс")
        .navigationBarTitleDisplayMode(.inline)
        .task { cities = await City.all(at: date) }
    }

    private func row(id: String, name: String, label: String) -> some View {
        Button {
            selection = id
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).foregroundStyle(.primary)
                    Text(label).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if selection == id { Image(systemName: "checkmark").foregroundStyle(Palette.aqua) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id.isEmpty ? "localZone" : id)
        .accessibilityAddTraits(selection == id ? .isSelected : [])
    }
}
