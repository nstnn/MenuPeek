import Foundation
import Observation

extension GregorianDay {
    /// "Saturday, December 5", in English whatever the system locale.
    var plannedLabel: String {
        "\(ScheduleCalendar.weekdayNames[weekday - 1]), \(ScheduleCalendar.monthNames[month - 1]) \(day)"
    }
}

enum PlannedDayIssue: Equatable {
    case load
    case add
    case edit
    case delete
    case move
    case moveToDay
    case moveToToday
    case moveToLater
    /// The planned day is no longer in the future; Today owns its tasks now.
    case dayPassed

    var message: String {
        switch self {
        case .load: "Could not load this day. Try again."
        case .add: "Could not save task. Try again."
        case .edit: "Could not save edit. Try again."
        case .delete: "Could not delete task. Try again."
        case .move: "Could not move task. Try again."
        case .moveToDay: "Could not move task to that day. Try again."
        case .moveToToday: "Could not move task to Today. Try again."
        case .moveToLater: "Could not move task to Later. Try again."
        case .dayPassed: "This day is now Today. Open Today to edit it."
        }
    }
}

/// Reads and edits one future day's planned tasks in Days. Every write goes
/// through the shared `DailyNotesState` connection, publishes only after it
/// is saved, and is refused once the day is no longer after action-time Today.
@MainActor
@Observable
final class PlannedDayState {
    let day: GregorianDay
    private(set) var notes: [Note] = []
    private(set) var categories: [TaskCategory] = []
    private(set) var hasLoaded = false
    private(set) var readIssue: PlannedDayIssue?
    private(set) var taskIssue: PlannedDayIssue?
    /// A short confirmation after a successful move out of this day.
    private(set) var notice: String?

    var draft = ""
    /// nil is General.
    var draftCategoryID: UUID?
    private(set) var editingNoteID: UUID?
    var editDraft = ""
    var editCategoryID: UUID?
    private(set) var deletionTargetID: UUID?

    var issue: PlannedDayIssue? { readIssue ?? taskIssue }
    var groups: [TaskGroup] { TaskGroup.groups(categories: categories, notes: notes) }
    /// An open edit or deletion confirmation blocks navigation, like Today's.
    var isBusy: Bool { editingNoteID != nil || deletionTargetID != nil }

    @ObservationIgnored private let readDay: (String) throws -> HistoryDaySnapshot
    @ObservationIgnored private let write: (_ body: (any NoteRepository) throws -> Void) throws -> Void
    @ObservationIgnored private let noteDay: NoteDay

    init(day: GregorianDay, noteDay: NoteDay,
         readDay: @escaping (String) throws -> HistoryDaySnapshot,
         write: @escaping (_ body: (any NoteRepository) throws -> Void) throws -> Void) {
        self.day = day
        self.noteDay = noteDay
        self.readDay = readDay
        self.write = write
    }

    convenience init(day: GregorianDay, dailyState: DailyNotesState, noteDay: NoteDay) {
        self.init(day: day, noteDay: noteDay,
                  readDay: { try dailyState.historyDaySnapshot(for: $0) },
                  write: { body in try dailyState.performPlannedWrite(body) })
    }

    /// True while the day is still after the action-time Today.
    var isStillFuture: Bool { noteDay.keys().today < day.key }

    /// The first day a task may be moved to: tomorrow.
    var earliestMoveDay: GregorianDay? {
        (try? GregorianDay(key: noteDay.keys().today)).flatMap { try? $0.adding(days: 1) }
    }

    func load() {
        do {
            let snapshot = try readDay(day.key)
            guard snapshot.summary.day == day else { throw TaskHistoryDomainError.mismatchedDay }
            let ids = Set(snapshot.notes.map(\.id))
            if let editingNoteID, !ids.contains(editingNoteID) { cancelEditing() }
            if let deletionTargetID, !ids.contains(deletionTargetID) { self.deletionTargetID = nil }
            notes = snapshot.notes
            categories = snapshot.categories
            if let draftCategoryID, !categories.contains(where: { $0.id == draftCategoryID }) {
                self.draftCategoryID = nil
            }
            hasLoaded = true
            readIssue = nil
        } catch {
            hasLoaded = false
            readIssue = .load
        }
    }

    func clearNotice() { notice = nil }

    // MARK: Add

    @discardableResult
    func addDraft() -> Bool {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, hasLoaded, readyForWrite() else { return false }
        let categoryID = isAvailable(draftCategoryID) ? draftCategoryID : nil
        let note = Note(id: UUID(), text: text, dayKey: day.key, createdAt: noteDay.now(),
                        completedAt: nil, categoryID: categoryID)
        do {
            try write { try $0.add(note) }
            notes.append(note)
            draft = ""
            taskIssue = nil
            notice = nil
            return true
        } catch {
            taskIssue = .add
            return false
        }
    }

    // MARK: Edit

    func beginEditing(id: UUID) {
        guard !isBusy, let note = notes.first(where: { $0.id == id }) else { return }
        editingNoteID = id
        editDraft = note.text
        editCategoryID = note.categoryID
    }

    func cancelEditing() {
        editingNoteID = nil
        editDraft = ""
        editCategoryID = nil
        if taskIssue == .edit { taskIssue = nil }
    }

    @discardableResult
    func saveEdit() -> Bool {
        let text = editDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let id = editingNoteID, readyForWrite(),
              let index = notes.firstIndex(where: { $0.id == id }) else { return false }
        let categoryID = editCategoryID
        guard isAvailable(categoryID) else { return false }
        let saved = notes[index]
        do {
            try write { try $0.update(id: id, text: text, categoryID: categoryID) }
            notes[index] = Note(id: saved.id, text: text, dayKey: saved.dayKey, createdAt: saved.createdAt,
                                completedAt: saved.completedAt, categoryID: categoryID)
            cancelEditing()
            taskIssue = nil
            return true
        } catch {
            taskIssue = .edit
            return false
        }
    }

    // MARK: Delete

    func requestDeletion(id: UUID) {
        guard !isBusy, notes.contains(where: { $0.id == id }) else { return }
        deletionTargetID = id
    }

    func cancelDeletion() { deletionTargetID = nil }

    @discardableResult
    func confirmDeletion() -> Bool {
        guard let id = deletionTargetID, readyForWrite() else { return false }
        do {
            try write { try $0.delete(id: id) }
            notes.removeAll { $0.id == id }
            deletionTargetID = nil
            taskIssue = nil
            return true
        } catch {
            taskIssue = .delete
            return false
        }
    }

    // MARK: Reorder

    func menuMoves(for id: UUID) -> TaskWindowPresentation.MenuMoves? {
        guard let note = notes.first(where: { $0.id == id }) else { return nil }
        let source = TaskGroupID(categoryID: note.categoryID)
        let enabled = !isBusy
        func request(_ group: TaskGroupID, _ placement: TaskMovePlacement) -> TaskMoveRequest? {
            guard enabled else { return nil }
            return TaskMoveRequest(taskID: id, expectedDayKey: day.key, expectedSourceGroup: source,
                                   destinationGroup: group, placement: placement)
        }
        let siblings = notes.filter { TaskGroupID(categoryID: $0.categoryID) == source }
        guard let index = siblings.firstIndex(where: { $0.id == id }) else { return nil }
        return .init(
            destinations: TaskCategoryOption.ordered(categories: categories).map { group in
                let isCurrent = group.id == source
                return .init(title: group.name, group: group.id, isCurrent: isCurrent,
                             request: isCurrent ? nil : request(group.id, .endOfGroup))
            },
            moveUp: index > 0 ? request(source, .before(siblings[index - 1].id)) : nil,
            moveDown: index + 1 < siblings.count ? request(source, .after(siblings[index + 1].id)) : nil)
    }

    @discardableResult
    func move(_ request: TaskMoveRequest) -> Bool {
        guard request.expectedDayKey == day.key, !isBusy, readyForWrite() else { return false }
        if case .rejected = TaskMovePlanner.plan(request, dayKey: day.key, notes: notes, categories: categories) {
            taskIssue = .move
            return false
        }
        var outcome: TaskMoveOutcome = .unchanged
        do {
            try write { outcome = try $0.moveTask(request) }
        } catch {
            taskIssue = .move
            return false
        }
        switch outcome {
        case let .changed(saved):
            notes = saved
            taskIssue = nil
            return true
        case .unchanged:
            return true
        case .rejected:
            taskIssue = .move
            load()
            return false
        }
    }

    // MARK: Moving out of this day

    /// Moves an unfinished planned task to another day after today.
    @discardableResult
    func moveToDay(id: UUID, destination: GregorianDay) -> Bool {
        guard destination != day, let earliest = earliestMoveDay, destination >= earliest else {
            taskIssue = .moveToDay
            return false
        }
        return transfer(id: id, issue: .moveToDay, notice: "Moved task to \(destination.plannedLabel).") {
            _ = try $0.moveTaskToDay(id: id, from: self.day.key, to: destination.key)
        }
    }

    @discardableResult
    func moveToToday(id: UUID) -> Bool {
        let today = noteDay.keys().today
        return transfer(id: id, issue: .moveToToday, notice: "Moved task to Today.") {
            _ = try $0.moveTaskToDay(id: id, from: self.day.key, to: today)
        }
    }

    @discardableResult
    func moveToLater(id: UUID) -> Bool {
        transfer(id: id, issue: .moveToLater, notice: "Moved task to Later.") {
            _ = try $0.moveTodayToLater(id: id, dayKey: self.day.key)
        }
    }

    private func transfer(id: UUID, issue: PlannedDayIssue, notice text: String,
                          _ body: @escaping (any NoteRepository) throws -> Void) -> Bool {
        guard !isBusy, readyForWrite(),
              notes.contains(where: { $0.id == id && $0.isUnfinished }) else { return false }
        do {
            try write(body)
            notes.removeAll { $0.id == id }
            taskIssue = nil
            notice = text
            return true
        } catch {
            taskIssue = issue
            load()
            return false
        }
    }

    // MARK: Helpers

    private func readyForWrite() -> Bool {
        guard isStillFuture else {
            taskIssue = .dayPassed
            return false
        }
        return true
    }

    private func isAvailable(_ categoryID: UUID?) -> Bool {
        categoryID.map { id in categories.contains { $0.id == id } } ?? true
    }
}
