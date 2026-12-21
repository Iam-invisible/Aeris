import BrowserCore
import EventKit
import Foundation

/// Adds caught due dates to Reminders or Calendar with EventKit. The event store is made on first use, and macOS
/// asks for access only then (never at launch).
@MainActor
public final class DueDateAdder {
    public enum Outcome: Equatable, Sendable {
        case added(Int)
        case denied
        case failed
    }

    private var store: EKEventStore?

    public init() {}

    /// Adds `items` and returns how it went. Asks for access the first time.
    public func add(_ items: [DueDateItem], to target: DueDateTarget) async -> Outcome {
        let store = store ?? EKEventStore()
        self.store = store
        let entity: EKEntityType = target == .reminders ? .reminder : .event
        let status = EKEventStore.authorizationStatus(for: entity)
        if status == .denied || status == .restricted { return .denied }
        if status == .notDetermined {
            let granted: Bool
            do {
                granted = target == .reminders ? try await store.requestFullAccessToReminders()
                                               : try await store.requestWriteOnlyAccessToEvents()
            } catch {
                return .denied
            }
            guard granted else { return .denied }
        }
        var added = 0
        for item in items {
            do {
                if target == .reminders {
                    try addReminder(item, in: store)
                } else {
                    try addEvent(item, in: store)
                }
                added += 1
            } catch {
                continue
            }
        }
        do { try store.commit() } catch { return added > 0 ? .added(added) : .failed }
        return added > 0 ? .added(added) : .failed
    }

    private func addReminder(_ item: DueDateItem, in store: EKEventStore) throws {
        guard let calendar = store.defaultCalendarForNewReminders() else { throw CocoaError(.featureUnsupported) }
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = calendar
        reminder.title = item.title
        reminder.url = item.url
        var parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.due)
        if !item.hasTime { parts.hour = nil; parts.minute = nil }
        reminder.dueDateComponents = parts
        // A nudge a day before.
        reminder.addAlarm(EKAlarm(absoluteDate: item.due.addingTimeInterval(-24 * 3600)))
        try store.save(reminder, commit: false)
    }

    private func addEvent(_ item: DueDateItem, in store: EKEventStore) throws {
        let event = EKEvent(eventStore: store)
        event.calendar = store.defaultCalendarForNewEvents
        event.title = "Due: \(item.title)"
        event.url = item.url
        if item.hasTime {
            event.startDate = item.due.addingTimeInterval(-30 * 60)
            event.endDate = item.due
        } else {
            event.isAllDay = true
            event.startDate = Calendar.current.startOfDay(for: item.due)
            event.endDate = event.startDate
        }
        event.addAlarm(EKAlarm(relativeOffset: -24 * 3600))
        try store.save(event, span: .thisEvent, commit: false)
    }
}
