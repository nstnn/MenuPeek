import SwiftUI

/// The selected future day in Days: its planned tasks, grouped like Today, with
/// Add task, inline edit, confirmed deletion, reordering and moves. Rows have
/// no completion control; a task is finished in Today on its day.
struct PlannedDayView: View {
    let planned: PlannedDayState
    let onOpenToday: () -> Void
    var composerRequest: UUID? = nil
    @State private var pickerRequest: DayPickerRequest?
    @FocusState private var focus: Focus?
    @Environment(\.colorScheme) private var colorScheme

    private enum Focus: Hashable { case draft, edit }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading
            if !planned.isStillFuture { dayPassedBanner }
            if let notice = planned.notice {
                Text(notice)
                    .font(.callout.monospaced())
                    .accessibilityIdentifier("plannedDayNotice")
            }
            if let issue = planned.issue, issue != .dayPassed || planned.isStillFuture {
                HStack(spacing: 12) {
                    Text(issue.message)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("plannedDayError")
                    if issue == .load {
                        Button("Retry") { planned.load() }
                            .historyKeyAction { planned.load() }
                            .accessibilityIdentifier("retryPlannedDay")
                    }
                }
            }
            if planned.hasLoaded {
                composer
                if planned.notes.isEmpty {
                    Text("No tasks planned")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("plannedDayEmpty")
                } else {
                    ForEach(planned.groups) { group in
                        groupSection(group)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plannedDayDetail")
        .onChange(of: composerRequest) { _, request in
            if request != nil { focus = .draft }
        }
        .sheet(item: $pickerRequest) { request in
            DayPickerSheet(request: request, earliest: planned.earliestMoveDay ?? planned.day,
                           onChoose: { day in
                               pickerRequest = nil
                               planned.moveToDay(id: request.taskID, destination: day)
                           },
                           onCancel: { pickerRequest = nil })
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(planned.day.label("EEEE, MMM d"))
                    .font(.title3.weight(.medium).monospaced())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityLabel(planned.day.label("EEEE, MMMM d, yyyy"))
                    .accessibilityIdentifier("historyDayTitle")
                Text("Planned")
                    .font(.system(size: 11, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .foregroundStyle(DaybookPalette.accent(colorScheme))
                    .background(DaybookPalette.accent(colorScheme).opacity(0.14), in: Capsule())
                    .accessibilityIdentifier("plannedDayTag")
            }
            Text(summaryText)
                .font(.system(size: 12, design: .monospaced).monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("plannedDaySummary")
        }
    }

    private var summaryText: String {
        let count = planned.notes.count
        let tasks = count == 1 ? "1 task" : "\(count) tasks"
        return "\(planned.day.label("yyyy")) · \(tasks) · shows up in Today on \(planned.day.label("MMM d"))"
    }

    private var dayPassedBanner: some View {
        HStack(spacing: 12) {
            Text(PlannedDayIssue.dayPassed.message)
                .foregroundStyle(.secondary)
            Button("Open Today", action: onOpenToday)
                .historyKeyAction(onOpenToday)
                .accessibilityIdentifier("openTodayFromPlannedDay")
        }
        .accessibilityIdentifier("plannedDayPassed")
    }

    // MARK: Composer

    private var composer: some View {
        @Bindable var planned = planned
        return VStack(alignment: .leading, spacing: 8) {
            TextField("Add a task for \(planned.day.label("MMM d"))", text: $planned.draft)
                .textFieldStyle(.roundedBorder)
                .focused($focus, equals: .draft)
                .onSubmit { _ = planned.addDraft() }
                .disabled(planned.isBusy || !planned.isStillFuture)
                .accessibilityLabel("New task for \(planned.day.label("EEEE, MMMM d"))")
                .accessibilityIdentifier("plannedNewTaskDraft")
            HStack(spacing: 12) {
                categoryMenu(selection: $planned.draftCategoryID, identifier: "plannedNewTaskCategory")
                Spacer(minLength: 0)
                Button("Add task") { _ = planned.addDraft() }
                    .buttonStyle(.daybookProminent)
                    .disabled(planned.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || planned.isBusy || !planned.isStillFuture)
                    .accessibilityIdentifier("plannedAddTask")
            }
        }
    }

    private func categoryMenu(selection: Binding<UUID?>, identifier: String) -> some View {
        Picker("Category", selection: selection) {
            ForEach(TaskCategoryOption.ordered(categories: planned.categories), id: \.categoryID) { option in
                Text(option.name).tag(option.categoryID)
            }
        }
        .pickerStyle(.menu)
        .fixedSize()
        .accessibilityIdentifier(identifier)
    }

    // MARK: Groups and rows

    private func groupSection(_ group: TaskGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(group.name)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(group.notes.count)")
                    .font(.system(size: 12, design: .monospaced).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(group.name), \(group.notes.count) planned")
            .accessibilityIdentifier("plannedGroup-\(group.id.storageKey)")
            ForEach(group.notes) { note in
                Divider().accessibilityHidden(true)
                row(note)
                if planned.deletionTargetID == note.id { deletionConfirmation(note) }
            }
        }
    }

    @ViewBuilder
    private func row(_ note: Note) -> some View {
        if planned.editingNoteID == note.id {
            editRow(note)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle().strokeBorder(Color.secondary, lineWidth: 1)
                    .frame(width: 9, height: 9)
                    .accessibilityHidden(true)
                Text(note.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                actionsMenu(note)
            }
            .font(.system(size: 14, design: .monospaced))
            .padding(.vertical, 10)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Planned: \(note.text)")
            .accessibilityIdentifier("plannedTaskRow-\(note.id)")
        }
    }

    private func editRow(_ note: Note) -> some View {
        @Bindable var planned = planned
        return VStack(alignment: .leading, spacing: 8) {
            TextField("Edit task", text: $planned.editDraft)
                .textFieldStyle(.roundedBorder)
                .focused($focus, equals: .edit)
                .onSubmit { _ = planned.saveEdit() }
                .onExitCommand { planned.cancelEditing() }
                .accessibilityIdentifier("plannedEditTaskDraft")
            HStack(spacing: 12) {
                categoryMenu(selection: $planned.editCategoryID, identifier: "plannedEditTaskCategory")
                Spacer(minLength: 0)
                Button("Save") { _ = planned.saveEdit() }
                    .buttonStyle(.daybookProminent)
                    .disabled(planned.editDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("plannedSaveEdit")
                Button("Cancel") { planned.cancelEditing() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("plannedCancelEdit")
            }
        }
        .padding(.vertical, 10)
        .task { focus = .edit }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plannedTaskRow-\(note.id)")
    }

    private func deletionConfirmation(_ note: Note) -> some View {
        HStack(spacing: 12) {
            Text("Delete this planned task?")
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Cancel") { planned.cancelDeletion() }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("plannedCancelDeletion")
            Button("Delete", role: .destructive) { _ = planned.confirmDeletion() }
                .accessibilityIdentifier("plannedConfirmDeletion")
        }
        .font(.system(size: 13, design: .monospaced))
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plannedDeletionConfirmation")
    }

    private func actionsMenu(_ note: Note) -> some View {
        let moves = planned.menuMoves(for: note.id)
        let tomorrow = planned.earliestMoveDay
        return Menu {
            Button("Move to Today") { planned.moveToToday(id: note.id) }
            if let tomorrow, tomorrow != planned.day {
                Button("Move to Tomorrow") { planned.moveToDay(id: note.id, destination: tomorrow) }
            }
            Button("Move to Date…") {
                pickerRequest = DayPickerRequest(taskID: note.id, taskText: note.text, source: .planned(planned.day))
            }
            Button("Move to Later") { planned.moveToLater(id: note.id) }
            Divider()
            Button("Edit") { planned.beginEditing(id: note.id) }
            if let moves {
                Button("Move Up") { if let request = moves.moveUp { planned.move(request) } }
                    .disabled(moves.moveUp == nil)
                Button("Move Down") { if let request = moves.moveDown { planned.move(request) } }
                    .disabled(moves.moveDown == nil)
                Menu("Move To") {
                    ForEach(moves.destinations, id: \.group) { destination in
                        Button(destination.isCurrent ? "\(destination.title) ✓" : destination.title) {
                            if let request = destination.request { planned.move(request) }
                        }
                        .disabled(destination.request == nil)
                    }
                }
            }
            Divider()
            Button("Delete…", role: .destructive) { planned.requestDeletion(id: note.id) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(planned.isBusy || !planned.isStillFuture)
        .help("Task actions")
        .accessibilityLabel("Actions for planned task: \(note.text)")
        .accessibilityIdentifier("plannedTaskActions-\(note.id)")
    }
}

/// Today selected in Days: its date and progress, with a way to Today, where
/// its tasks are edited.
struct DaysTodaySummaryView: View {
    let history: TaskHistoryState
    let onOpenToday: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(history.today.label("EEEE, MMM d"))
                .font(.title3.weight(.medium).monospaced())
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel("Today, \(history.today.label("EEEE, MMMM d, yyyy"))")
                .accessibilityIdentifier("historyDayTitle")
            if let progress = history.progress {
                Text("Today · \(progress.completed) of \(progress.total) completed")
                    .font(.system(size: 12, design: .monospaced).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("historyDayProgress")
            }
            Text("Today's tasks are edited in Today.")
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(.secondary)
            Button {
                onOpenToday()
            } label: {
                Label("Open Today", systemImage: "arrow.right")
            }
            .buttonStyle(.daybook)
            .historyKeyAction(onOpenToday)
            .accessibilityIdentifier("openTodayFromDays")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("daysTodaySummary")
    }
}
