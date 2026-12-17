import SwiftUI
import SwiftData
import UIKit

/// Editor for a single surface zone.
/// Allows adjusting: surface type, name, light level, wetness,
//  soil type, wind exposure, elevation, and notes.

struct SurfaceZoneEditorView: View {
    let garden: Garden
    
    // Direct model reference — not wrapped in @Bindable because SwiftData models don't conform to Observable.
    // Bindings use get/set closures that read/write directly to the model properties.
    var zone: SurfaceZone?
    
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    /// Local state for new-zone creation (snapshot pattern is correct here).
    @State private var name = ""
    @State private var surfaceType: SurfaceZoneType = .gardenBed
    @State private var lightLevel: Double = 50.0
    @State private var wetness: WetnessLevel = .moderate
    @State private var soilType: SoilType = .loam
    @State private var windExposure: WindExposure = .moderate
    @State private var elevation: Float = 0.0
    @State private var notes = ""
    
    init(zone: SurfaceZone? = nil, garden: Garden) {
        self.zone = zone
        self.garden = garden
    }
    
    /// Whether we're editing an existing zone (use model binding) or creating new.
    private var isEditing: Bool { zone != nil }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Zone Details") {
                    if isEditing, let zone = zone {
                        // Edit mode — bind directly to model
                        TextField("Zone name (optional)", text: Binding(
                            get: { zone.name ?? "" },
                            set: { zone.name = $0.isEmpty ? nil : $0 }
                        ))
                        
                        Picker("Surface type", selection: Binding(
                            get: { zone.surfaceType },
                            set: { zone.surfaceType = $0 }
                        )) {
                            ForEach(SurfaceZoneType.allCases, id: \.self) { type in
                                Text(type.rawValue)
                            }
                        }
                    } else {
                        // Create mode — use local state
                        TextField("Zone name (optional)", text: $name)
                        
                        Picker("Surface type", selection: $surfaceType) {
                            ForEach(SurfaceZoneType.allCases, id: \.self) { type in
                                Text(type.rawValue)
                            }
                        }
                    }
                }
                
                Section("Environment") {
                    if isEditing, let zone = zone {
                        // Edit mode — bind directly to model
                        lightSliderBinding(Binding(
                            get: { zone.lightLevel },
                            set: { zone.lightLevel = $0 }
                        ))
                        
                        Picker("Wetness", selection: Binding(
                            get: { zone.wetness },
                            set: { zone.wetness = $0 }
                        )) {
                            ForEach(WetnessLevel.allCases, id: \.self) { level in
                                Text(level.rawValue)
                            }
                        }
                        
                        Picker("Soil type", selection: Binding(
                            get: { zone.soilType },
                            set: { zone.soilType = $0 }
                        )) {
                            ForEach(SoilType.allCases, id: \.self) { type in
                                Text(type.rawValue)
                            }
                        }
                        
                        Picker("Wind exposure", selection: Binding(
                            get: { zone.windExposure },
                            set: { zone.windExposure = $0 }
                        )) {
                            ForEach(WindExposure.allCases, id: \.self) { exp in
                                Text(exp.rawValue.capitalized)
                            }
                        }
                        
                        TextField("Elevation (meters above ground)", value: Binding(
                            get: { zone.elevation },
                            set: { zone.elevation = $0 }
                        ), format: .number)
                            .keyboardType(.decimalPad)
                    } else {
                        // Create mode — use local state
                        lightSliderBinding($lightLevel)
                        
                        Picker("Wetness", selection: $wetness) {
                            ForEach(WetnessLevel.allCases, id: \.self) { level in
                                Text(level.rawValue)
                            }
                        }
                        
                        Picker("Soil type", selection: $soilType) {
                            ForEach(SoilType.allCases, id: \.self) { type in
                                Text(type.rawValue)
                            }
                        }
                        
                        Picker("Wind exposure", selection: $windExposure) {
                            ForEach(WindExposure.allCases, id: \.self) { exp in
                                Text(exp.rawValue.capitalized)
                            }
                        }
                        
                        TextField("Elevation (meters above ground)", value: $elevation, format: .number)
                            .keyboardType(.decimalPad)
                    }
                }
                
                Section("Notes") {
                    if isEditing, let zone = zone {
                        // Edit mode — bind directly to model
                        TextField("Any notes about this zone?", text: Binding(
                            get: { zone.notes },
                            set: { zone.notes = $0 }
                        ))
                    } else {
                        // Create mode — use local state
                        TextField("Any notes about this zone?", text: $notes)
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit Zone" : "New Zone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Save" : "Create") {
                        if isEditing {
                            // Model already updated via bindings
                            // GUI #6: tactile save confirmation.
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            dismiss()
                        } else {
                            // Create new zone from local state
                            let newZone = SurfaceZone(
                                name: name.isEmpty ? nil : name,
                                surfaceType: surfaceType,
                                elevation: elevation,
                                lightLevel: lightLevel,
                                wetness: wetness,
                                soilType: soilType,
                                windExposure: windExposure,
                                notes: notes
                            )
                            garden.surfaceZones = (garden.surfaceZones ?? []) + [newZone]
                            modelContext.insert(newZone)
                            // GUI #6: tactile save confirmation.
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            dismiss()
                        }
                    }
                }
            }
        }
    }
    
    private func lightSliderBinding(_ value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Light: \(String(format: "%.0f", value.wrappedValue))%")
                .font(.caption)
                .accessibilityLabel("Light level: \(Int(value.wrappedValue)) percent")
            
            Slider(value: value, in: 0...100, step: 5) {
                Text("Light")
            } minimumValueLabel: {
                Text("Shade")
            } maximumValueLabel: {
                Text("Full Sun")
            }
            .accessibilityLabel("Light level slider. Adjust from shade to full sun.")
            
            lightDescription(for: value.wrappedValue)
        }
    }
    
    private func lightDescription(for level: Double) -> some View {
        Text(lightLevelDescription(level))
            .font(.caption)
            .foregroundStyle(level < 30 ? .blue :
                             level > 70 ? .orange : .secondary)
    }
    
    private func lightLevelDescription(_ level: Double) -> String {
        switch level {
        case 0...25: return "🌑 Shade"
        case 26...50: return "🌤 Partial Shade"
        case 51...75: return "☀️ Partial Sun"
        case 76...100: return "☀️ Full Sun"
        default: return "—"
        }
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    let container = PreviewData.container()
    let garden = container.flatMap(PreviewData.firstGarden(in:)) ?? Garden(name: "Preview Garden")
    SurfaceZoneEditorView(zone: garden.surfaceZones?.first, garden: garden)
        .previewEnvironment(container)
}
