import SwiftUI

/// One reminder row in the Reminders list: kind icon + label, date label,
/// title/detail, optional weather note, swipe-to-done/snooze and a
/// context menu for Add-to-Tasks / Show again. Extracted from
/// `RemindersView` so the list body stays readable; the parent computes
/// the overdue/day-label strings (they depend on its calendar) and passes
/// the four actions as closures.
struct ReminderRowView: View {
    let reminder: GardenReminder
    let dayLabel: String
    let overdue: Bool
    let onDone: () -> Void
    let onSnooze: () -> Void
    let onAddTask: () -> Void
    let onShowAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: reminder.kind.icon)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(reminder.kind.label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(dayLabel)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(overdue ? Color.gardenError : Color.secondary)
            }

            Text(reminder.title)
                .font(.body.weight(.semibold))

            Text(reminder.detail)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let note = reminder.weatherNote {
                Label(note, systemImage: "thermometer.medium")
                    .font(.caption2)
                    .foregroundStyle(.blue)
            }
        }
        .padding(.vertical, 2)
        .swipeActions(edge: .trailing) {
            Button(action: onDone) {
                Label("Done", systemImage: "checkmark")
            }
            .tint(.green)

            Button(action: onSnooze) {
                Label("Snooze", systemImage: "moon.zzz")
            }
            .tint(.orange)
        }
        .contextMenu {
            Button(action: onAddTask) {
                Label("Add to Tasks", systemImage: "checklist")
            }
            Button(action: onShowAgain) {
                Label("Show again", systemImage: "arrow.uturn.backward")
            }
        }
    }

    private var tint: Color {
        switch reminder.kind {
        case .startSeeds: return .gardenPrimary
        case .directSow: return .brown
        case .hardenOff: return .cyan
        case .transplantOutside: return .green
        case .frostProtection: return .indigo
        }
    }
}
