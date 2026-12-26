import SwiftUI

// MARK: - Preservation method list

//
// The sheet behind Plant → Preserving. It renders whatever
// `PreservationLibrary.suggestion(for:category:)` resolved: this crop's own
// methods when it has them, otherwise a category stand-in — labelled as such,
// because guidance written for broccoli should not quietly pass itself off as
// advice for kohlrabi.

struct PreservationMethodListView: View {
    let suggestion: PreservationLibrary.PreservationSuggestion
    /// The plant the user actually asked about — shown in the fallback banner.
    let queriedPlant: String

    @Environment(\.dismiss) private var dismiss
    @State private var expandedID: String?

    var body: some View {
        NavigationStack {
            List {
                if !suggestion.isExact {
                    Section {
                        Label {
                            Text(
                                "No \(queriedPlant)-specific entry yet. These are the \(suggestion.writtenFor) methods — the technique, temperatures, and safety rules carry over; check the prep steps against your crop."
                            )
                            .font(Font.gardenCaption)
                        } icon: {
                            Image(systemName: "info.circle")
                        }
                    }
                }

                Section("\(suggestion.methods.count) \(suggestion.methods.count == 1 ? "method" : "methods")") {
                    ForEach(suggestion.methods) { method in
                        methodRow(method)
                    }
                }

                Section {
                    DisclosureGroup("Where these numbers come from") {
                        ForEach(PreservationLibrary.sources, id: \.self) { source in
                            Text(source)
                                .font(Font.gardenCaption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 2)
                        }
                    }
                    .font(Font.gardenBody)
                }
            }
            .navigationTitle(suggestion.isExact ? "Preserving \(queriedPlant)" : "Preserving")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        // G-9: seeded preview — see PreviewData in DesignSystem.swift.
    }

    /// One method as a collapsible row: the summary and shelf life stay
    /// visible, the step-by-step opens on tap. Expanding one collapses the
    /// others, so a long list never becomes an unreadable wall of numbered
    /// instructions.
    @ViewBuilder
    private func methodRow(_ method: PreservationMethod) -> some View {
        let isExpanded = expandedID == method.id

        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.default) {
                    expandedID = isExpanded ? nil : method.id
                }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: method.technique.systemImage)
                        .foregroundStyle(Color.gardenPrimary)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(method.technique.label)
                            .font(Font.gardenBody)
                            .fontWeight(.medium)
                        Text(method.title)
                            .font(Font.gardenCaption)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            EffortBadge(effort: method.effort)
                            if method.technique.isCanning {
                                CanningBadge()
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .combine)

            if isExpanded {
                methodDetail(method)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func methodDetail(_ method: PreservationMethod) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(method.summary)
                .font(Font.gardenCaption)

            if !method.safety.isEmpty {
                // Safety first in the expanded body: a canning warning that
                // sits below twelve prep steps is a warning nobody reads.
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(method.safety, id: \.self) { note in
                        Label(note, systemImage: "exclamationmark.triangle.fill")
                            .font(Font.gardenCaption)
                            .foregroundStyle(Color.gardenWarning)
                            .labelStyle(.titleAndIcon)
                    }
                }
            }

            if !method.steps.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(method.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(index + 1).")
                                .font(Font.gardenCaption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(step)
                                .font(Font.gardenCaption)
                        }
                    }
                }
            }

            if !method.equipment.isEmpty {
                LabeledContent("Equipment") {
                    Text(method.equipment.joined(separator: ", "))
                        .font(Font.gardenCaption)
                        .foregroundStyle(.secondary)
                }
            }

            LabeledContent("Keeps") {
                Text(method.shelfLife)
                    .font(Font.gardenCaption)
                    .foregroundStyle(.secondary)
            }

            LabeledContent("Storage") {
                Text(method.storage)
                    .font(Font.gardenCaption)
                    .foregroundStyle(.secondary)
            }

            if let yieldNote = method.yieldNote {
                LabeledContent("Yield") {
                    Text(yieldNote)
                        .font(Font.gardenCaption)
                        .foregroundStyle(.secondary)
                }
            }

            if let season = method.season {
                LabeledContent("Best in") {
                    Text(season)
                        .font(Font.gardenCaption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.leading, 32)
    }
}

/// Effort pill — "Easy" vs "Half a day" vs "Project", so a Saturday of canning
/// isn't mistaken for throwing something in the freezer.
private struct EffortBadge: View {
    let effort: PreservationEffort

    var body: some View {
        Text(effort.label)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(effort.rank == 0 ? Color.gardenPrimary.opacity(0.15)
                : Color.gardenWarning.opacity(0.18),
                in: Capsule())
            .foregroundStyle(effort.rank == 0 ? Color.gardenPrimary : Color.gardenWarning)
            .accessibilityLabel("Effort: \(effort.label)")
    }
}

/// Marks the two techniques where a wrong number is a safety failure rather
/// than a quality complaint.
private struct CanningBadge: View {
    var body: some View {
        Label("Canner required", systemImage: "flame.fill")
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.gardenWarning.opacity(0.18), in: Capsule())
            .foregroundStyle(Color.gardenWarning)
            .accessibilityLabel("Requires a canner — follow tested times and pressures")
    }
}

#Preview {
    NavigationStack {
        PreservationMethodListView(
            suggestion: PreservationLibrary.PreservationSuggestion(
                methods: PreservationLibrary.methods(for: "Tomatoes") ?? [],
                writtenFor: "Tomatoes",
                isExact: true
            ),
            queriedPlant: "Tomatoes"
        )
    }
}
