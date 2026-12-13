import ActivityKit
import Foundation

struct CountdownActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var symbol: String
        var theme: String
        var startedAt: Date
        var targetDate: Date

        // Also handle a stale activity produced by an earlier app version.
        var timerInterval: ClosedRange<Date> {
            min(startedAt, targetDate)...targetDate
        }
    }

    var eventID: UUID
}
