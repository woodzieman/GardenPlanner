import SwiftUI
import SwiftData
import UserNotifications
import UIKit

/// Reminders — the weather-driven "what to do in the garden today" screen.
///
/// Three question types, all answered from the same daily-polled forecast:
///  1. **Start seeds** — from the seed packets you've scanned, timed off your
///     (ENSO-adjusted) last frost date.
///  2. **Harden off / transplant out** — per plant, gated on the forecast
///     actually being warm and calm enough for *that* plant's frost tolerance.
///  3. **Protect from frost** — cold nights ahead of tender crops.
///
/// The El Niño / La Niña toggle shifts the frost dates every date is built
/// from; the forecast is polled daily and cached, and each reminder becomes a
/// local notification (see `ReminderScheduler`).
struct RemindersView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Garden.name) private var gardens: [Garden]

    @State private var run: ReminderCoordinator.Run?
    @State private var phase: ClimatePhase = ReminderSettings.climatePhase
    @State private var extraShift: Int = ReminderSettings.extraShiftDays
    @State private var notificationsOn: Bool = ReminderSettings.notificationsEnabled
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var isWorking = false
    /// Locally-tracked dismissals so the list updates immediately (UserDefaults
    /// is not observable).
    @State private var hidden: Set<String> = []
    /// The three tuning knobs `ReminderSettings` has always persisted — now
    /// surfaced in the UI instead of being hidden defaults.
    @State private var reminderHour = ReminderSettings.reminderHour
    @State private var leadDays = ReminderSettings.leadDays
    @State private var horizonDays = ReminderSettings.horizonDays
    /// Handles for in-flight work (audit §3.1): every new trigger cancels the
    /// pending task, so rapid toggling or a left-swipe burst can't stack
    /// concurrent coordinator runs, and leaving the screen cancels ours.
    @State private var refreshTask: Task<Void, Never>?
    @State private var resyncTask: Task<Void, Never>?

    private var calendar: Calendar { .current }

    var body: some View {
        NavigationStack {
            List {
                climateSection
                forecastSection
                timingSection
                reminderSections
                notesSection
            }
            .navigationTitle("Reminders")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        scheduleRefresh(force: true)
                    } label: {
                        if isWorking {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .accessibilityLabel("Refresh the forecast")
                        }
                    }
                    .disabled(isWorking)
                }
            }
            .refreshable { await refresh(force: true) }
            .task {
                notificationStatus = await ReminderScheduler.status
                if run == nil { await refresh() }
            }
            .onChange(of: phase) { _, newValue in
                ReminderSettings.climatePhase = newValue
                scheduleRefresh()
            }
            .onChange(of: extraShift) { _, newValue in
                ReminderSettings.extraShiftDays = newValue
                scheduleRefresh()
            }
            .onChange(of: notificationsOn) { _, newValue in
                ReminderSettings.notificationsEnabled = newValue
                scheduleResync()
            }
            .onChange(of: reminderHour) { _, newValue in
                ReminderSettings.reminderHour = newValue
                scheduleResync()
            }
            .onChange(of: leadDays) { _, newValue in
                ReminderSettings.leadDays = newValue
                scheduleRefresh()
            }
            .onChange(of: horizonDays) { _, newValue in
                ReminderSettings.horizonDays = newValue
                scheduleResync()
            }
            .onDisappear {
                refreshTask?.cancel()
                resyncTask?.cancel()
            }
        }
    }

    /// Debounced refresh (audit §3.1): cancels any pending coordinator run
    /// before starting a new one.
    private func scheduleRefresh(force: Bool = false) {
        refreshTask?.cancel()
        refreshTask = Task { await refresh(force: force) }
    }

    /// Same pattern for the cheap notification resync path.
    private func scheduleResync() {
        resyncTask?.cancel()
        resyncTask = Task { await resyncNotifications() }
    }

    // MARK: - Notification timing (exposed knobs)

    private var timingSection: some View {
        Section {
            Stepper(value: $reminderHour, in: 6...21) {
                timingRow("Remind at", value: "\(reminderHour):00")
            }
            Stepper(value: $leadDays, in: 0...14) {
                timingRow("Start reminders", value: leadDays == 0
                    ? "same day"
                    : "\(leadDays) day\(leadDays == 1 ? "" : "s") ahead")
            }
            Stepper(value: $horizonDays, in: 1...16) {
                timingRow("Schedule ahead", value: "\(horizonDays) days")
            }
        } header: {
            Text("Notification timing")
        } footer: {
            Text("“Start reminders” is how many days before each task it becomes actionable; “Schedule ahead” is how far into the future notifications are pre-loaded. Both are recomputed on every daily poll.")
        }
    }

    private func timingRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    // MARK: - Weather year (ENSO)

    private var climateSection: some View {
        Section {
            Picker("Weather year", selection: $phase) {
                ForEach(ClimatePhase.allCases) { option in
                    Label(option.label, systemImage: option.icon).tag(option)
                }
            }
            .pickerStyle(.segmented)

            Text(phase.summary)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let frostCopy {
                Text(frostCopy)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Stepper(value: $extraShift, in: -21...21) {
                HStack {
                    Text("Fine-tune frost dates")
                    Spacer()
                    Text("\(extraShift >= 0 ? "+" : "")\(extraShift) days")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } header: {
            Text("Weather year")
        } footer: {
            Text("El Niño and La Niña move your frost dates by about a week in opposite directions. Set your real frost dates in Settings → Edit Profile — they always win, and the stepper covers local quirks.")
        }
    }

    /// "Last frost Apr 15 → Apr 8 (El Niño, 7 days earlier)."
    private var frostCopy: String? {
        guard let garden = GardenSelection.load(in: gardens), let profile = garden.profile else { return nil }
        let base = FrostDateService.parseFrostDate(profile.lastFrostDate ?? "", calendar: calendar)
            ?? FrostDateService.lastSpringFrostDate(for: profile.usdaZone)
        guard let base else { return nil }

        let firstBase = FrostDateService.parseFrostDate(profile.firstFrostDate ?? "", calendar: calendar)
            ?? FrostDateService.firstFallFrostDate(for: profile.usdaZone)
        let context = ReminderContext(lastFrost: base, firstFrost: firstBase, phase: phase, extraShiftDays: extraShift)
        guard let adjusted = context.adjustedLastFrost else { return nil }

        let baseText = ReminderEngine.shortDate(base, calendar: calendar)
        let adjustedText = ReminderEngine.shortDate(adjusted, calendar: calendar)
        let shift = context.totalShiftDays
        guard shift != 0 else { return "Last frost: \(baseText)." }
        let direction = shift < 0 ? "earlier" : "later"
        return "Last spring frost: \(baseText) → \(adjustedText) (\(abs(shift)) days \(direction), \(phase.label))."
    }

    // MARK: - Forecast status

    private var forecastSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "cloud.sun")  // replaced below if unavailable
                    .foregroundStyle(.blue)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(outlookCopy)
                        .font(.subheadline)
                    if let error = run?.error {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else if let updated = ForecastStore.shared.lastUpdatedCopy {
                        Text("Polled daily · \(updated)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            Toggle("Daily reminder notifications", isOn: $notificationsOn)

            // Denied / not-determined recovery guidance (audit §5.3): once the
            // system prompt is denied it never re-appears, so the only way back
            // is the iOS Settings app — point the user there explicitly.
            if notificationStatus == .denied {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Notifications are off for this app. Reminders can't be delivered until you turn them on in the iOS Settings app.", systemImage: "bell.slash")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Button {
                        ReminderScheduler.openNotificationSettings()
                    } label: {
                        Label("Open Settings", systemImage: "gear")
                    }
                    .buttonStyle(.bordered)
                }
            } else if notificationStatus == .notDetermined && notificationsOn {
                Button {
                    Task {
                        notificationStatus = await ReminderScheduler.status
                        await resyncNotifications()
                    }
                } label: {
                    Label("Allow notifications", systemImage: "bell.badge")
                }
            } else if notificationStatus == .authorized || notificationStatus == .provisional {
                Label("Notifications on — reminders arrive at \(ReminderSettings.reminderHour):00 each morning.", systemImage: "bell.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Forecast")
        }
    }

    private var outlookCopy: String {
        let days = ForecastStore.shared.days.count
        guard days > 0 else { return "No forecast cached yet" }
        return "\(days)-day outlook for \(ForecastStore.shared.cachedLocation ?? "your garden")"
    }

    // MARK: - Reminders

    @ViewBuilder
    private var reminderSections: some View {
        let today = calendar.startOfDay(for: Date())
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: today) ?? today
        let visible = visibleReminders()

        let due = visible.filter { calendar.startOfDay(for: $0.date) <= today }
        let week = visible.filter {
            calendar.startOfDay(for: $0.date) > today && calendar.startOfDay(for: $0.date) <= weekEnd
        }
        let later = visible.filter { calendar.startOfDay(for: $0.date) > weekEnd }

        if !due.isEmpty {
            Section("Do today") {
                ForEach(due) { reminderRow($0) }
            }
        }
        if !week.isEmpty {
            Section("This week") {
                ForEach(week) { reminderRow($0) }
            }
        }
        if !later.isEmpty {
            Section("Later this season") {
                ForEach(later) { reminderRow($0) }
            }
        }
        if visible.isEmpty && (run?.set.notes.isEmpty ?? true) {
            Section {
                ContentUnavailableView(
                    gardens.isEmpty ? "No gardens yet" : "Nothing due yet",
                    systemImage: "bell.badge",
                    description: Text(emptyDescription)
                )
            }
        }
    }

    private var emptyDescription: String {
        if gardens.isEmpty {
            return "Create a garden, then scan seed packets and plant your crops to get sowing, hardening-off, and transplant reminders."
        }
        if run?.error != nil {
            return "Add your city or ZIP in Settings → Edit Profile so the forecast can be polled."
        }
        return "Reminders appear when a sowing window opens, when the forecast turns warm enough to harden seedlings off, or when a cold night is coming. Scan seed packets (Scan tab) and add plants to your beds to populate this list."
    }

    private func visibleReminders() -> [GardenReminder] {
        let stored = run?.set.reminders ?? []
        return stored.filter { !hidden.contains($0.id) && !ReminderSettings.isHidden($0.id) }
    }

    private func reminderRow(_ reminder: GardenReminder) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: reminder.kind.icon)
                    .foregroundStyle(tint(for: reminder.kind))
                    .accessibilityHidden(true)
                Text(reminder.kind.label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(dayLabel(reminder.date))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isOverdue(reminder) ? Color.gardenError : Color.secondary)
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
            Button {
                dismiss(reminder)
            } label: {
                Label("Done", systemImage: "checkmark")
            }
            .tint(.green)

            Button {
                snooze(reminder)
            } label: {
                Label("Snooze", systemImage: "moon.zzz")
            }
            .tint(.orange)
        }
        .contextMenu {
            Button {
                addTask(for: reminder)
            } label: {
                Label("Add to Tasks", systemImage: "checklist")
            }
            Button {
                showAgain(reminder)
            } label: {
                Label("Show again", systemImage: "arrow.uturn.backward")
            }
        }
    }

    private func tint(for kind: ReminderKind) -> Color {
        switch kind {
        case .startSeeds: return .gardenPrimary
        case .directSow: return .brown
        case .hardenOff: return .cyan
        case .transplantOutside: return .green
        case .frostProtection: return .indigo
        }
    }

    private func isOverdue(_ reminder: GardenReminder) -> Bool {
        ReminderEngine.dayGap(from: reminder.date, to: Date()) < 0
    }

    private func dayLabel(_ date: Date) -> String {
        let gap = ReminderEngine.dayGap(from: Date(), to: date)
        if gap < 0 { return "Overdue · \(ReminderEngine.shortDate(date, calendar: calendar))" }
        if gap == 0 { return "Today" }
        if gap == 1 { return "Tomorrow" }
        return ReminderEngine.shortDate(date, calendar: calendar)
    }

    // MARK: - Notes (gaps worth explaining)

    @ViewBuilder
    private var notesSection: some View {
        let notes = run?.set.notes ?? []
        if !notes.isEmpty {
            Section("Worth knowing") {
                ForEach(notes, id: \.self) { note in
                    Label(note, systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Actions

    @MainActor
    private func refresh(force: Bool = false) async {
        isWorking = true
        let result = await ReminderCoordinator.run(modelContext: modelContext, gardens: gardens, force: force)
        run = result
        hidden = []  // a fresh poll re-evaluates every reminder
        notificationStatus = await ReminderScheduler.status
        isWorking = false
    }

    private func resyncNotifications() async {
        await ReminderScheduler.sync(reminders: visibleReminders())
    }

    private func dismiss(_ reminder: GardenReminder) {
        hidden.insert(reminder.id)
        ReminderSettings.dismiss(reminder.id)
        scheduleResync()
    }

    private func snooze(_ reminder: GardenReminder) {
        let until = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        hidden.insert(reminder.id)
        ReminderSettings.snooze(reminder.id, until: until)
        scheduleResync()
    }

    private func showAgain(_ reminder: GardenReminder) {
        hidden.remove(reminder.id)
        ReminderSettings.unhide(reminder.id)
        scheduleResync()
    }

    private func addTask(for reminder: GardenReminder) {
        let task = TaskItem(
            title: reminder.title,
            dueDate: calendar.startOfDay(for: reminder.date)
        )
        modelContext.insert(task)
        try? modelContext.save()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    RemindersView()
        .previewEnvironment()
}
