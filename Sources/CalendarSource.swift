import EventKit

@MainActor
final class CalendarSource: ObservableObject {
    @Published private(set) var calendars: [EKCalendar] = []
    private let store = EKEventStore()
    func connect() async throws {
        guard try await store.requestFullAccessToEvents() else { throw AppIssue("Calendar access was declined. Choose a text file or UtterDraft history.") }
        calendars = store.calendars(for:.event).sorted { $0.title < $1.title }
    }
    func lines(calendarID: String, now: Date = Date()) throws -> [SourceLine] {
        guard EKEventStore.authorizationStatus(for:.event) == .fullAccess,
              !calendarID.isEmpty, let calendar = store.calendar(withIdentifier:calendarID),
              calendars.contains(where: { $0.calendarIdentifier == calendarID }),
              let end = Calendar.current.date(byAdding:.day,value:7,to:now)
        else { throw AppIssue("Choose an authorized calendar.") }
        let predicate = store.predicateForEvents(withStart:now,end:end,calendars:[calendar])
        return store.events(matching:predicate).prefix(500).map {
            SourceLine(reference:calendar.title + " · " + $0.startDate.formatted(),text:$0.title ?? "")
        }
    }
}
