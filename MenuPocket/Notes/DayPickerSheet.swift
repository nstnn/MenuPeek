import SwiftUI

extension GregorianDay {
    /// Noon on this civil day in `calendar`, so DST changes never shift it.
    func date(in calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    init?(date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day,
              let value = try? GregorianDay(year: year, month: month, day: day) else { return nil }
        self = value
    }
}

/// What a day picker moves: a Today task, a Later task, or a planned task.
struct DayPickerRequest: Identifiable, Equatable {
    enum Source: Equatable { case today, later, planned(GregorianDay) }

    let id = UUID()
    let taskID: UUID
    let taskText: String
    let source: Source

    var title: String { source == .later ? "Schedule task" : "Move task to a day" }
    var actionTitle: String { source == .later ? "Schedule" : "Move" }
}

/// A modal graphical date picker limited to days after today. It never
/// offers today, a past day, or the day the task already belongs to.
struct DayPickerSheet: View {
    let request: DayPickerRequest
    let earliest: GregorianDay
    let onChoose: (GregorianDay) -> Void
    let onCancel: () -> Void
    @State private var selection = Date()

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private var excluded: GregorianDay? {
        if case let .planned(day) = request.source { return day }
        return nil
    }

    private var chosenDay: GregorianDay? { GregorianDay(date: selection, calendar: calendar) }

    private var isValid: Bool {
        guard let chosenDay else { return false }
        return chosenDay >= earliest && chosenDay != excluded
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(request.title)
                .font(.system(size: 17, weight: .medium, design: .monospaced))
                .accessibilityAddTraits(.isHeader)
            Text(request.taskText)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            DatePicker("Day", selection: $selection,
                       in: (earliest.date(in: calendar) ?? Date())...,
                       displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .accessibilityIdentifier("dayPickerCalendar")
            if let chosenDay {
                Text(chosenDay == excluded ? "The task is already on this day." : chosenDay.plannedLabel)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(chosenDay == excluded ? Color.red : Color.secondary)
                    .accessibilityIdentifier("dayPickerChoice")
            }
            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("dayPickerCancel")
                Button(request.actionTitle) {
                    if isValid, let chosenDay { onChoose(chosenDay) }
                }
                .buttonStyle(.daybookProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
                .accessibilityIdentifier("dayPickerConfirm")
            }
        }
        .padding(20)
        .frame(width: 320)
        .fontDesign(.monospaced)
        .onAppear {
            var start = earliest
            if start == excluded, let next = try? start.adding(days: 1) { start = next }
            selection = start.date(in: calendar) ?? Date()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dayPickerSheet")
    }
}
