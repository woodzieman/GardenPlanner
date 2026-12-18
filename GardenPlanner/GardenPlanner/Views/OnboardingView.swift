import SwiftUI
import SwiftData
import ARKit
import UIKit

/// Multi-step onboarding flow: location → USDA zone → frost dates → units → LiDAR check.
/// This is the first thing users see. It configures the Profile and Garden defaults.

struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    
    @State private var step = 0
    @State private var location = ""
    @State private var zipCode = ""
    @State private var usdaZone = "5"
    @State private var lastFrostDate = "Apr 15"
    @State private var firstFrostDate = "Oct 15"
    @State private var units: UnitSystem = .metric
    @State private var gardenName = ""
    /// TestFlight report 2026-12-17: "Get Started" used to mark onboarding
    /// complete even when the garden/profile save silently failed (`try?`),
    /// leaving the user in an app with no garden — and no way to scan.
    /// Surface the failure instead of advancing.
    @State private var showOnboardingError = false
    @State private var onboardingErrorMessage = ""
    
    private let steps = ["Location", "Frost Dates", "Preferences", "Garden"]

    // B2: validated the same way the save path parses them — if the zone is
    // unparsable, Next stays disabled and the caption says why.
    private var zoneIsValid: Bool {
        FrostDateService.parseZone(usdaZone) != nil
    }

    // B3: both frost dates must parse (month + day, e.g. "Apr 15") before the
    // flow can complete.
    private var frostDatesAreValid: Bool {
        FrostDateService.parseFrostDate(lastFrostDate, calendar: .current) != nil
            && FrostDateService.parseFrostDate(firstFrostDate, calendar: .current) != nil
    }
    
    var body: some View {
        NavigationStack {
            Form {
                // Progress
                Section {
                    ProgressView(value: Double(step), total: Double(steps.count))
                        .accessibilityLabel("Onboarding progress: Step \(step + 1) of \(steps.count)")
                        .padding(.vertical)
                }
                
                switch step {
                case 0: locationStep
                case 1: frostDateStep
                case 2: preferencesStep
                case 3: gardenStep
                default: locationStep
                }
            }
            .navigationTitle("Welcome")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Couldn't finish setup", isPresented: $showOnboardingError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(onboardingErrorMessage)
            }
            .toolbar {
                // B1: a back affordance — the flow cannot be walked back to a
                // step you already completed.
                ToolbarItem(placement: .navigation) {
                    if step > 0 {
                        Button("Back") { step -= 1 }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if step < steps.count - 1 {
                        Button("Next") { step += 1 }
                            .disabled(step == 0 && !zoneIsValid)
                    } else {
                        Button("Get Started") {
                            do {
                                try completeOnboarding()
                                hasCompletedOnboarding = true
                            } catch {
                                onboardingErrorMessage = error.localizedDescription
                                showOnboardingError = true
                            }
                        }
                        .disabled(!frostDatesAreValid)
                        .bold()
                    }
                }
            }
        }
    }
    
    // MARK: - Steps
    
    // B2: the zone input is validated by the same parser that saves it —
    // the caption tells the user exactly what value will be used.
    private var locationStep: some View {
        Section("Zone") {
            // B9: no ZIP/address lookup exists — the copy says so and the zone
            // field is the explicit source of truth (the old copy promised a
            // lookup that was never implemented).
            TextField("USDA zone (e.g. 5 or 5b)", text: $usdaZone)
                .keyboardType(.numbersAndPunctuation)

            TextField("City or ZIP (optional)", text: $zipCode)

            zoneValidationCaption

            Text("Your USDA zone determines planting dates for all your crops. Enter it yourself — we don't auto-look up your zone from a city or ZIP.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // Live preview of the parsed zone; an unparsable value is called out so
    // the user can fix it before finishing setup.
    @ViewBuilder
    private var zoneValidationCaption: some View {
        let trimmed = usdaZone.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            Text("Required — enter a USDA zone from \(FrostDateService.supportedZoneRange.lowerBound) to \(FrostDateService.supportedZoneRange.upperBound) (a half-zone like 5b is fine).")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if let parsed = FrostDateService.parseZone(trimmed) {
            Text("Zone \(parsed) — used for all planting dates")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text("Enter a USDA zone from \(FrostDateService.supportedZoneRange.lowerBound) to \(FrostDateService.supportedZoneRange.upperBound) — the zone determines planting dates.")
                .font(.caption)
                .foregroundStyle(.red)
        }
    }
    
    private var frostDateStep: some View {
        Section("Frost Dates") {
            TextField("Last spring frost (e.g. Apr 15)", text: $lastFrostDate)
            frostValidationCaption(for: lastFrostDate, label: "Last spring frost")

            TextField("First fall frost (e.g. Oct 15)", text: $firstFrostDate)
            frostValidationCaption(for: firstFrostDate, label: "First fall frost")

            Text("Frost dates are used to calculate when to sow, transplant, and harvest. You can always change them later.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.bottom, 8)
            
            Text("LiDAR Capability Check:")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            Text(checkLiDARStatus())
                .font(.caption)
                .foregroundStyle(.blue)
        }
    }
    
    // B3: a caption that shows what the date will actually be used as — or
    // that the field is unparseable — so a bad date cannot silently zoned the
    // user's whole season. The whole flow is blocked at "Get Started".
    @ViewBuilder
    private func frostValidationCaption(for value: String, label: String) -> some View {
        if FrostDateService.parseFrostDate(value, calendar: .current) != nil {
            Text("\(label): \(value) — will be used")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text("\(label): \"\(value)\" isn't a date. Use e.g. Apr 15 or Oct 15.")
                .font(.caption)
                .foregroundStyle(.red)
        }
    }

    private var preferencesStep: some View {
        Section("Preferences") {
            Picker("Units", selection: $units) {
                Text("Metric (meters, centimeters)").tag(UnitSystem.metric)
                Text("Imperial (feet, inches)").tag(UnitSystem.imperial)
            }
            
            Text("This affects all measurements throughout the app.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
    
    private var gardenStep: some View {
        Section("Your First Garden") {
            TextField("Garden name", text: $gardenName)
                .textCase(.none)
                .textInputAutocapitalization(.words)
            
            Text("This garden will be your default. You can create additional gardens later.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
    
    /// Configures the profile + first garden and persists them. Throws if the
    /// store rejects the save — the caller must not mark onboarding complete on
    /// a garden that never reached disk (TestFlight report 2026-12-17).
    private func completeOnboarding() throws {
        // B2/B3: never persist an invalid zone or frost date — the button is
        // disabled for this too, but the throw is the defence-in-depth path
        // for tests and future entry points.
        guard zoneIsValid else { throw OnboardingError.invalidZone }
        guard frostDatesAreValid else { throw OnboardingError.invalidFrostDates }

        // Reuse an existing garden if there is one (e.g. onboarding re-run after
        // a data reset edge case); otherwise create the default garden.
        let garden: Garden
        let createdNew: Bool
        if let existing = try? modelContext.fetch(FetchDescriptor<Garden>(
            sortBy: [SortDescriptor(\Garden.createdDate)]
        )).first {
            garden = existing
            createdNew = false
        } else {
            garden = Garden(name: gardenName.isEmpty ? "My Garden" : gardenName)
            modelContext.insert(garden)
            createdNew = true
        }
        
        // A garden written by an older build can have a nil profile; attach one
        // so the onboarding answers are stored and an early return can never
        // leave the garden inserted-but-unsaved.
        let profile = garden.profile ?? Profile()
        garden.profile = profile
        profile.location = zipCode.isEmpty ? "Auto" : zipCode
        // B2: store the normalised zone ("5b" → "5"), not the raw string —
        // the About screen and the frost maths agree on one value.
        profile.usdaZone = "\(FrostDateService.effectiveZone(usdaZone))"
        profile.lastFrostDate = lastFrostDate
        profile.firstFrostDate = firstFrostDate
        profile.units = units
        #if os(iOS)
        profile.hasLiDAR = ARWorldTrackingConfiguration.isSupported
            && ARWorldTrackingConfiguration.supportsFrameSemantics([.sceneDepth])
        #endif
        
        do {
            try modelContext.save()
        } catch {
            // Never leave a half-created garden behind in the context.
            if createdNew { modelContext.delete(garden) }
            throw error
        }
        // GUI #1/#20: the onboarding garden becomes the shared selection, so
        // every tab opens on it, and a success haptic marks the handoff.
        GardenSelection.save(garden)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    
    private func checkLiDARStatus() -> String {
        #if os(iOS)
        if ARWorldTrackingConfiguration.isSupported
            && ARWorldTrackingConfiguration.supportsFrameSemantics([.sceneDepth]) {
            return "✅ Depth scanning available — LiDAR scan unlocked (LiDAR on Pro models, stereo elsewhere)"
        } else if ARWorldTrackingConfiguration.isSupported {
            return "⚠ AR tracking available, but no scene depth — limited scan"
        } else {
            return "❌ No AR support on this device — manual map editor is the core path"
        }
        #else
        return "ℹ️ Running on simulator — no device check available"
        #endif
    }
}

/// Errors the onboarding flow throws — localized so the alert shows the user
/// what to fix rather than a raw Swift error.
enum OnboardingError: LocalizedError {
    case invalidZone
    case invalidFrostDates

    var errorDescription: String? {
        switch self {
        case .invalidZone:
            return "Enter a USDA zone between 3 and 10 before starting."
        case .invalidFrostDates:
            return "Enter both frost dates as e.g. Apr 15 before starting."
        }
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    OnboardingView()
        .previewEnvironment()
}
