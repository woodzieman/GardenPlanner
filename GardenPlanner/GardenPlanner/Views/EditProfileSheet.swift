import SwiftUI
import SwiftData
import UIKit

// MARK: - Edit Profile Sheet

struct EditProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    @Query(sort: \Garden.name) private var gardens: [Garden]
    
    @State private var location = ""
    @State private var usdaZone = "5"
    @State private var lastFrostDate = "Apr 15"
    @State private var firstFrostDate = "Oct 15"
    @State private var householdSize = 1
    /// Set when the typed zone has no digit in it, so the fallback is explained
    /// instead of applied silently (audit N3).
    @State private var zoneWarning: String?
    /// Set when either frost date is unparseable — the save is blocked and
    /// the field shows the reason (audit 2026-12-18, B3).
    @State private var frostWarning: String?
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    TextField("Location (city or ZIP)", text: $location)
                    TextField("USDA Growing Zone (1-10)", text: $usdaZone)
                        .keyboardType(.numbersAndPunctuation)

                    // Says what the typed value will actually be used as, before
                    // saving — the field used to accept anything and mis-zone
                    // silently.
                    if let parsed = FrostDateService.parseZone(usdaZone) {
                        // Verbatim: the zone values are runtime data, not a
                        // localizable template (avoids the deprecated
                        // LocalizedStringKey interpolation warning).
                        Text(verbatim: parsed == FrostDateService.effectiveZone(usdaZone)
                             ? "Used as zone \(parsed)"
                             : "Zone \(parsed) — outside \(FrostDateService.supportedZoneRange), clamped")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let zoneWarning {
                        // Shown after a save attempt: the value was rejected.
                        Text(zoneWarning)
                            .font(.caption)
                            .foregroundStyle(Color.gardenWarning)
                    }
                    
                    TextField("Last Spring Frost (MM DD)", text: $lastFrostDate)
                    frostCaption(text: lastFrostDate, label: "Last spring frost")

                    TextField("First Fall Frost (MM DD)", text: $firstFrostDate)
                    frostCaption(text: firstFrostDate, label: "First fall frost")

                    if let frostWarning {
                        Text(frostWarning)
                            .font(.caption)
                            .foregroundStyle(Color.gardenWarning)
                    }
                    
                    Stepper("Household Size: \(householdSize)", value: $householdSize, in: 1...20)
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if let garden = gardens.first, let profile = garden.profile {
                    location = profile.location ?? ""
                    usdaZone = profile.usdaZone
                    lastFrostDate = profile.lastFrostDate ?? "Apr 15"
                    firstFrostDate = profile.firstFrostDate ?? "Oct 15"
                    householdSize = profile.householdSize
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveProfile() }
                }
            }
        }
    }
    
    @ViewBuilder
    private func frostCaption(text: String, label: String) -> some View {
        if FrostDateService.parseFrostDate(text, calendar: .current) == nil {
            Text("\(label): \"\(text)\" isn't a date — use e.g. Apr 15")
                .font(.caption)
                .foregroundStyle(Color.gardenWarning)
        }
    }

    private func saveProfile() {
        // B3: reject unparseable frost dates instead of silently storing a
        // string the frost maths can't read.
        if FrostDateService.parseFrostDate(lastFrostDate, calendar: .current) == nil
            || FrostDateService.parseFrostDate(firstFrostDate, calendar: .current) == nil {
            frostWarning = "Fix the frost dates above — both need an e.g. Apr 15 format."
            return
        }
        frostWarning = nil

        guard let garden = gardens.first else { return }
        garden.profile?.location = location
        // Store the *normalised* zone, not whatever was typed. "5b" saves as
        // "5", "99" as "10", and "abc" as the default — so the About screen and
        // the frost maths agree on one value instead of re-interpreting the raw
        // string every time (audit N3).
        if let parsed = FrostDateService.parseZone(usdaZone) {
            garden.profile?.usdaZone = "\(parsed)"
            zoneWarning = nil
        } else if usdaZone.trimmingCharacters(in: .whitespaces).isEmpty {
            garden.profile?.usdaZone = "\(FrostDateService.defaultZone)"
            zoneWarning = nil
        } else {
            // No digit at all: keep what they typed visible but say plainly that
            // it isn't being used, rather than silently zoning them.
            zoneWarning = "\"\(usdaZone)\" isn't a USDA zone. Using zone \(FrostDateService.defaultZone) for frost dates — enter a number from \(FrostDateService.supportedZoneRange.lowerBound) to \(FrostDateService.supportedZoneRange.upperBound) (a half-zone like 5b is fine)."
        }
        garden.profile?.lastFrostDate = lastFrostDate
        garden.profile?.firstFrostDate = firstFrostDate
        garden.profile?.householdSize = householdSize
        dismiss()
    }
}

