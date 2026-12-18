import SwiftUI

/// Detailed view for a single plant variety.
/// Shows all metadata: spacing, depth, sun, moisture, frost tolerance,
//  water needs, planting dates, companions, antagonists, SFG.

struct PlantDetailView: View {
    let variety: Variety
    @State private var showCompanions = false
    @State private var showAntagonists = false
    @State private var showPreservation = false
    
    /// Memoized counts — computed once at init to avoid per-body re-filtering.
    @State private var companionCount: Int
    @State private var antagonistCount: Int
    
    init(variety: Variety) {
        self.variety = variety
        let allVarieties = PlantDatabaseService.shared.loadVarietiesSync()
        self._companionCount = State(initialValue: Set(allVarieties.filter { variety.companions.contains($0.name) }).count)
        self._antagonistCount = State(initialValue: Set(allVarieties.filter { variety.antagonists.contains($0.name) }).count)
    }
    
    var body: some View {
        List {
            // Header info
            Section("Details") {
                detailRow("Family", variety.family)
                detailRow("Category", variety.category.rawValue)
                detailRow("Days to Mature", "\(variety.daysToMature) days")
                detailRow("Spacing", spacingString)
                detailRow("Planting Depth", "\(variety.depth) cm")
                detailRow("Mature Height", heightString)
                detailRow("Mature Width", widthString)
                detailRow("SFG per Square", "\(variety.sfgPerSquare)")
                
                if let barcode = variety.barcode {
                    HStack {
                        Text("Barcode")
                        Spacer()
                        Text(barcode)
                            .font(.caption)
                            .monospaced()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            
            // Environment
            Section("Environment") {
                HStack {
                    Text("Sun Requirement")
                    Spacer()
                    sunRequirementBadge
                }
                
                // G-4: semantic tokens instead of raw .blue/.orange — the audit
                // flagged this status display as palette drift.
                HStack {
                    Text("Moisture")
                    Spacer()
                    Text(variety.moistureReq.rawValue)
                        .foregroundStyle(Color.gardenInfo)
                }
                
                HStack {
                    Text("Frost Tolerance")
                    Spacer()
                    Text(variety.frostTolerance.rawValue.capitalized)
                        .foregroundStyle(Color.gardenWarning)
                }
                
                HStack {
                    Text("Water Needs")
                    Spacer()
                    Text(variety.waterNeed.displayValue)
                        .foregroundStyle(Color.gardenInfo)
                }

                // Only the non-default seasons get a row — spring is implied.
                if variety.plantingSeason != .spring {
                    HStack {
                        Text("Planting Season")
                        Spacer()
                        Text(variety.plantingSeason.label)
                            .foregroundStyle(variety.plantingSeason == .fall ? Color.gardenWarning : Color.gardenInfo)
                    }
                }
            }
            
            // Companion planting
            Section("Companion Planting") {
                Button {
                    showCompanions = true
                } label: {
                    Text("Good Neighbors (\(companionCount))")
                        .foregroundStyle(Color.gardenSuccess)
                }
                
                Button {
                    showAntagonists = true
                } label: {
                    Text("Bad Neighbors (\(antagonistCount))")
                        .foregroundStyle(Color.gardenError)
                }
            }
            
            // Planting guidance
            Section("Planting Guide") {
                // Guidance follows the variety's actual sow method (audit §4.6)
                // and its planting season (v2.2.0): signed days relative to the
                // anchor frost — last spring frost, or first fall frost for fall
                // plantings like garlic and the spring bulbs.
                Text(plantingPhrase(for: variety))
                    .font(.caption)

                if variety.sowMethod == .indoorStart {
                    Text("Set out \(frostPhrase(variety.transplantOffset, frost: variety.plantingSeason.frostName))")
                        .font(.caption)
                }
                
                if let harvestText = variety.harvestWindowText {
                    Text("Harvest window: \(harvestText)")
                        .font(.caption)
                } else {
                    Text("Harvest window: \(variety.harvestWindow) days")
                        .font(.caption)
                }
            }

            // Preservation — "eat it or preserve it", one tap from the plant.
            // Resolved through `PreservationLibrary`, which falls back to a
            // representative plant from the same category and says so.
            if let suggestion = PreservationLibrary.suggestion(for: variety.name,
                                                                category: variety.category) {
                Section("Preserving") {
                    Button {
                        showPreservation = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "archivebox")
                                .foregroundStyle(Color.gardenPrimary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.techniqueSummary)
                                    .font(Font.gardenBody)
                                    .foregroundStyle(.primary)
                                Text(subtitle(for: suggestion))
                                    .font(Font.gardenCaption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    // The SCN-free list is plain rows, but the button collapses
                    // into one VoiceOver element so it reads as a single action.
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .navigationTitle(variety.name)
        .sheet(isPresented: $showCompanions) {
            CompanionListSheet(
                title: "Good Neighbors",
                plants: PlantDatabaseService.shared.loadVarietiesSync().filter { variety.companions.contains($0.name) }
            )
        }
        .sheet(isPresented: $showAntagonists) {
            CompanionListSheet(
                title: "Bad Neighbors",
                plants: PlantDatabaseService.shared.loadVarietiesSync().filter { variety.antagonists.contains($0.name) }
            )
        }
        .sheet(isPresented: $showPreservation) {
            if let suggestion = PreservationLibrary.suggestion(for: variety.name,
                                                                category: variety.category) {
                PreservationMethodListView(suggestion: suggestion,
                                           queriedPlant: variety.name)
            }
        }
    }

    /// Says whether these are this crop's own methods or a category stand-in —
    /// a fallback that doesn't admit it is advice for the wrong plant.
    private func subtitle(for suggestion: PreservationLibrary.PreservationSuggestion) -> String {
        let count = suggestion.methods.count
        let methods = count == 1 ? "method" : "methods"
        if suggestion.isExact {
            return "\(count) curated \(methods) for \(variety.name)"
        }
        return "General guide for \(suggestion.writtenFor) — no \(variety.name)-specific entry yet"
    }
    

    
    /// Signed days relative to the anchor frost, phrased for a human.
    private func frostPhrase(_ days: Int, frost: String = "last frost") -> String {
        switch days {
        case ..<0: return "\(abs(days)) days before \(frost)"
        case 0:    return "at \(frost)"
        default:   return "\(days) days after \(frost)"
        }
    }

    /// Sets, crowns, slips, divisions and bare-root stock are planted, not sown.
    private func isVegetative(_ v: Variety) -> Bool {
        let t = (v.plantingType ?? "").lowercased()
        return ["set", "crown", "division", "slip", "tuber", "cutting", "bare-root", "bare root", "pip", "offset", "corm"]
            .contains { t.contains($0) }
    }

    private func plantingPhrase(for v: Variety) -> String {
        let frost = v.plantingSeason.frostName
        if v.sowMethod == .indoorStart {
            return "Start indoors \(v.sowOffset) days before \(frost)"
        }
        let verb = v.sowMethod == .plantMaterial || isVegetative(v) ? "Plant" : "Direct sow"
        return "\(verb) \(frostPhrase(v.directSowBuffer, frost: frost))"
    }

    private var spacingString: String {
        if variety.spacing < 15 {
            return "\(variety.spacing) cm"
        } else {
            return "\(String(format: "%.0f", variety.spacing / 2.54)) in"
        }
    }
    
    private var heightString: String {
        guard variety.matureHeight > 0 else { return "—" }
        if variety.matureHeight < 30 {
            return "\(variety.matureHeight) cm"
        } else {
            return "\(String(format: "%.1f", variety.matureHeight / 30.48)) ft"
        }
    }
    
    private var widthString: String {
        guard variety.matureWidth > 0 else { return "—" }
        if variety.matureWidth < 15 {
            return "\(variety.matureWidth) cm"
        } else {
            return "\(String(format: "%.1f", variety.matureWidth / 2.54)) in"
        }
    }
    
    // MARK: - Views
    
    private var sunRequirementBadge: some View {
        Text(variety.sunReq.rawValue)
            .accessibilityLabel("Sun requirement: \(variety.sunReq.rawValue)")
            .font(.caption)
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(
                        // G-4: tokens; the sun-requirement scale keeps its
                        // yellow→orange→gray semantics via the semantic pair.
                        variety.sunReq == .fullSun ? Color.gardenCaution.opacity(0.2) :
                        variety.sunReq == .partialSun ? Color.gardenWarning.opacity(0.2) :
                        Color.gray.opacity(0.2)
                    )
            )
            .foregroundStyle(variety.sunReq == .fullSun ? Color.gardenCaution :
                              variety.sunReq == .partialSun ? Color.gardenWarning : Color.secondary)
    }
    
    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Companion List Sheet

struct CompanionListSheet: View {
    let title: String
    let plants: [Variety]
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            List(plants) { plant in
                Text(plant.name)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityLabel("Close companion list")
                }
            }
        }
    }
}

// G-9 (GUI audit 2026-12-17): the demo-variety fallback in
// PlantDatabaseService guarantees a non-empty list even without bundled JSON.
#Preview {
    if let variety = PlantDatabaseService.shared.loadVarietiesSync().first {
        PlantDetailView(variety: variety)
            .previewEnvironment()
    } else {
        Text("No varieties available")
    }
}
