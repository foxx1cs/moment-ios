import XCTest
@testable import Moment

final class CountdownTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testDecomposesDaysHoursMinutesSeconds() {
        let delta: TimeInterval = 804_728
        let result = CountdownComponents(deadline: now.addingTimeInterval(delta), now: now)
        XCTAssertEqual(result.days, 9)
        XCTAssertEqual(result.hours, 7)
        XCTAssertEqual(result.minutes, 32)
        XCTAssertEqual(result.seconds, 8)
    }

    func testFractionalSecondDoesNotFinishEarly() {
        let result = CountdownComponents(deadline: now.addingTimeInterval(0.1), now: now)
        XCTAssertEqual(result.totalSeconds, 1)
        XCTAssertFalse(result.isFinished)
    }

    func testStopsAtZero() {
        XCTAssertEqual(CountdownComponents(deadline: now, now: now).totalSeconds, 0)
        XCTAssertEqual(CountdownComponents(deadline: now.addingTimeInterval(-12), now: now).totalSeconds, 0)
    }

    func testHourAndDayBoundaries() {
        let day = CountdownComponents(deadline: now.addingTimeInterval(86400), now: now)
        XCTAssertEqual(day.days, 1)
        XCTAssertEqual(day.hours, 0)
        let prior = CountdownComponents(deadline: now.addingTimeInterval(86399), now: now)
        XCTAssertEqual(prior.days, 0)
        XCTAssertEqual(prior.hours, 23)
        XCTAssertEqual(prior.minutes, 59)
        XCTAssertEqual(prior.seconds, 59)
    }

    func testResumingRecomputesFromDeadline() {
        let event = CountdownEvent(title: "Поездка", date: now.addingTimeInterval(3600))
        XCTAssertEqual(event.remaining(at: now.addingTimeInterval(1801)).totalSeconds, 1799)
        XCTAssertEqual(event.remaining(at: now.addingTimeInterval(-10)).totalSeconds, 3610)
    }

    func testProgressIsClamped() {
        let event = CountdownEvent(title: "Тест", date: now.addingTimeInterval(100), createdAt: now)
        XCTAssertEqual(event.progress(at: now.addingTimeInterval(-10)), 0)
        XCTAssertEqual(event.progress(at: now.addingTimeInterval(50)), 0.5)
        XCTAssertEqual(event.progress(at: now.addingTimeInterval(200)), 1)
    }

    func testArchiveRoundTripKeepsPinAndDate() throws {
        let event = CountdownEvent(title: "День рождения 🎂", date: now, symbol: "gift", theme: .rose, note: "Торт!")
        let archive = EventArchive(events: [event], pinnedID: event.id)
        let data = try JSONEncoder().encode(archive)
        XCTAssertEqual(try JSONDecoder().decode(EventArchive.self, from: data), archive)
    }

    func testArchiveKeepsCategoryAndPhoto() throws {
        let event = CountdownEvent(title: "Trip", date: now, category: "travel", photoData: Data([1, 2, 3]))
        let archive = EventArchive(events: [event], pinnedID: event.id)
        XCTAssertEqual(try JSONDecoder().decode(EventArchive.self, from: JSONEncoder().encode(archive)), archive)
    }

    func testAnnualEventUsesSelectedTimeZoneAcrossDaylightSaving() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = try XCTUnwrap(utc.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 17)))
        let event = CountdownEvent(title: "New York", date: date, repeatsAnnually: true,
                                   repeatMonth: 7, repeatDay: 1,
                                   timeZoneID: "America/New_York")
        let after = try XCTUnwrap(utc.date(from: DateComponents(year: 2027, month: 1, day: 1)))
        let expected = try XCTUnwrap(utc.date(from: DateComponents(year: 2027, month: 7, day: 1, hour: 16)))
        XCTAssertEqual(event.nextOccurrence(after: after, calendar: utc), expected)
        let restored = try JSONDecoder().decode(CountdownEvent.self, from: JSONEncoder().encode(event))
        XCTAssertEqual(restored.timeZoneID, "America/New_York")
        XCTAssertEqual(restored.nextOccurrence(after: after, calendar: utc), expected)
    }

    func testAnnualEventWithoutTimeZoneUsesSuppliedCalendar() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
        let event = CountdownEvent(title: "Birthday", date: now, repeatsAnnually: true,
                                   repeatMonth: 4, repeatDay: 3, repeatSecondsOfDay: 12 * 3600)
        let after = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1)))
        let expected = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 4, day: 3, hour: 12)))
        XCTAssertEqual(event.nextOccurrence(after: after, calendar: calendar), expected)
    }

    func testSharedStoreAtomicReplacementAndCorruption() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("events.json")
        let store = SharedStore(fileURL: file)
        XCTAssertEqual(try store.read(), EventArchive())
        let event = CountdownEvent(title: "Тест", date: now)
        let archive = EventArchive(events: [event], pinnedID: event.id)
        try store.write(archive)
        XCTAssertEqual(try store.read(), archive)
        try store.write(EventArchive())
        XCTAssertTrue(try store.read().events.isEmpty)
        try Data("broken".utf8).write(to: file)
        XCTAssertThrowsError(try store.read())
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "broken")
    }

    func testExplicitPinWinsAndDeletedPinFallsBack() {
        let early = CountdownEvent(title: "Раньше", date: .now.addingTimeInterval(3600))
        let late = CountdownEvent(title: "Позже", date: .now.addingTimeInterval(7200))
        XCTAssertEqual(EventArchive(events: [late, early], pinnedID: late.id).pinnedEvent, late)
        XCTAssertEqual(EventArchive(events: [late, early], pinnedID: UUID()).pinnedEvent, early)
    }

    func testAutomaticFeatureMovesOnAtTheExactDeadline() {
        let first = CountdownEvent(title: "First", date: now)
        let second = CountdownEvent(title: "Second", date: now.addingTimeInterval(5))
        let last = CountdownEvent(title: "Last", date: now.addingTimeInterval(30))
        let archive = EventArchive(events: [last, first, second], pinnedID: first.id)
        XCTAssertEqual(archive.featured(at: now.addingTimeInterval(-1)), first)
        XCTAssertEqual(archive.featured(at: now), second)
        XCTAssertEqual(archive.featured(at: now.addingTimeInterval(5)), last)
        XCTAssertEqual(archive.featured(at: now.addingTimeInterval(60)), last)
    }

    func testFutureAnnualEventStartsInChosenYear() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let first = try XCTUnwrap(utc.date(from: DateComponents(year: 2032, month: 2, day: 29, hour: 9)))
        let event = CountdownEvent(title: "Launch", date: first, repeatsAnnually: true,
                                   timeZoneID: "UTC", repeatStartYear: 2032)
        XCTAssertEqual(event.nextOccurrence(after: now, calendar: utc), first)
        let next = try XCTUnwrap(utc.date(from: DateComponents(year: 2033, month: 2, day: 28, hour: 9)))
        XCTAssertEqual(event.nextOccurrence(after: first, calendar: utc), next)
        XCTAssertEqual(event.progress(at: first), 0, accuracy: 0.0001)
    }

    func testChangingZoneKeepsWallTimeAndPreservesRepeatedMinute() throws {
        var london = Calendar(identifier: .gregorian)
        london.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))
        var newYork = london
        newYork.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let date = try XCTUnwrap(london.date(from: DateComponents(year: 2028, month: 7, day: 5, hour: 19, minute: 7)))
        let moved = EventTime.keepingWallTime(date, from: london, to: newYork)
        XCTAssertEqual(moved.timeIntervalSince(date), 5 * 3600)
        let secondMinute = try XCTUnwrap(ISO8601DateFormatter().date(from: "2025-11-02T06:30:00Z"))
        XCTAssertEqual(EventTime.withSeconds(59, on: secondMinute, calendar: newYork),
                       secondMinute.addingTimeInterval(59))
    }

    func testAnnualEventUsesSecondOccurrenceOfRepeatedMinuteWhenChosen() throws {
        let second = try XCTUnwrap(ISO8601DateFormatter().date(from: "2025-11-02T06:30:42Z"))
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let event = CountdownEvent(title: "Late train", date: second, reminderOffsets: [0],
                                   repeatsAnnually: true, timeZoneID: newYork.timeZone.identifier,
                                   repeatStartYear: 2025)
        let justBefore = second.addingTimeInterval(-1)
        XCTAssertEqual(EventTime.keepingWallTime(second, from: newYork, to: newYork), second)
        XCTAssertEqual(event.nextOccurrence(after: justBefore), second)
        XCTAssertEqual(event.remaining(at: justBefore).totalSeconds, 1)
        XCTAssertEqual(ReminderPlan.make(events: [event], now: justBefore).first?.fireDate, second)
        XCTAssertEqual(newYork.component(.year, from: event.nextOccurrence(after: second)), 2026)
    }

    func testActivityNeverCreatesAReversedTimerInterval() {
        var state = CountdownActivityAttributes.ContentState(title: "Trip", symbol: "airplane", theme: "aqua",
                                                             startedAt: now, targetDate: now.addingTimeInterval(1))
        XCTAssertEqual(state.timerInterval, now...now.addingTimeInterval(1))
        state.startedAt = now.addingTimeInterval(2)
        XCTAssertEqual(state.timerInterval, state.targetDate...state.targetDate)
    }

    func testShareTextTracksTimeUntilTheShareRequest() {
        let event = CountdownEvent(title: "Trip", date: now.addingTimeInterval(32))
        let share = EventTextShare(event: event)
        XCTAssertTrue(share.message(at: now).contains("32\(String(localized: "с"))"))
        XCTAssertTrue(share.message(at: now.addingTimeInterval(25)).contains("7\(String(localized: "с"))"))
        XCTAssertTrue(share.message(at: event.date).contains(String(localized: "Момент уже наступил:")))
    }
}
