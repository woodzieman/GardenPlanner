import SwiftUI

/// Browse and search the plant database.
/// Filter by category, search by name, view details.

struct PlantListView: View {
    @State private var searchQuery = ""
    @State private var selectedCategory: PlantCategory? = nil
    /// Pollinator & wildlife mode (idea #7): filter the library to plants with
    /// curated pollinator value or a flower/herb category.
    @State private var pollinatorOnly = false
    
    /// Cached varieties loaded asynchronously.
    @State private var allVarieties: [Variety] = []
    @State private var isLoading = true
    
    /// Memoized filtered result — updated only when search/category changes.
    @State private var filteredVarieties: [Variety] = []
    
    private func updateFiltered() {
        let searched = searchQuery.isEmpty ? allVarieties : PlantDatabaseService.shared.search(query: searchQuery)
        let byCategory = selectedCategory == nil ? searched : searched.filter { $0.category == selectedCategory }
        filteredVarieties = pollinatorOnly
            ? byCategory.filter { PollinatorService.isPollinatorFriendly($0) }
            : byCategory
    }
    
    @State private var isShowingScanner = false
    
    var body: some View {
        NavigationStack {
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task {
                        allVarieties = await PlantDatabaseService.shared.loadVarieties()
                        updateFiltered()
                        isLoading = false
                    }
            } else {
                List {
                // Category filter
                Section("Categories") {
                    Picker("Category", selection: $selectedCategory) {
                        Text("All").tag(nil as PlantCategory?)
                        ForEach(PlantCategory.allCases, id: \.self) { cat in
                            let icon = categoryIcon(cat)
                            Text("\(icon) \(cat.rawValue)").tag(cat as PlantCategory?)
                        }
                    }
                    .pickerStyle(.navigationLink)
                    
                    Toggle(isOn: $pollinatorOnly) {
                        Label("Pollinator-friendly only", systemImage: "flower")
                    }
                    .accessibilityLabel("Show only pollinator-friendly plants")
                }
                
                // Results
                ForEach(filteredVarieties) { variety in
                    NavigationLink {
                        PlantDetailView(variety: variety)
                    } label: {
                        varietyRow(variety)
                    }
                }
            }
            .navigationTitle("Plant Library")
            // GUI #19: system search field (cancel button, keyboard dismiss,
            // search-suggestion support) replaces the hand-rolled text field.
            .searchable(text: $searchQuery, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search plants")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        isShowingScanner = true
                    } label: {
                        Label("Scan Seed", systemImage: "barcode.viewfinder")
                    }
                    .accessibilityLabel("Scan a seed packet barcode")
                }
            }
            .sheet(isPresented: $isShowingScanner) {
                SeedScannerView { record in
#if DEBUG
                    print("Seed record saved: \(record.barcode)")
#endif
                }
            }
            .badge(filteredVarieties.count)
        }
        } // else isLoading
        .onChange(of: searchQuery) { _, _ in updateFiltered() }
        .onChange(of: selectedCategory) { _, _ in updateFiltered() }
        .onChange(of: pollinatorOnly) { _, _ in updateFiltered() }
    }
    
    private func varietyRow(_ variety: Variety) -> some View {
        HStack(spacing: 12) {
            Image(systemName: categoryIcon(variety.category))
                .font(.title3)
                .foregroundStyle(Color.gardenPrimary)
                // GUI #12/#13: token color + minWidth so large Dynamic Type
                // icons aren't clipped.
                .frame(minWidth: 32)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(variety.name)
                    .font(.body)
                    .fontWeight(.medium)
                
                HStack(spacing: 6) {
                    Text(variety.family)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    
                    Text("·")
                        .foregroundStyle(.secondary)
                    
                    Text("⏱ \(variety.daysToMature)d")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    
                    Text("·")
                        .foregroundStyle(.secondary)
                    
                    sunIcon(variety.sunReq)
                        .foregroundStyle(.yellow)
                    
                    if let info = PollinatorService.info(for: variety.name) {
                        Text("·")
                            .foregroundStyle(.secondary)
                        
                        Label(
                            PollinatorService.bloomRangeText(info.bloomMonths),
                            systemImage: "flower"
                        )
                        .font(.caption2)
                        .foregroundStyle(.pink)
                        .accessibilityLabel("Pollinator value \(info.value) of 3, blooms \(PollinatorService.bloomRangeText(info.bloomMonths))")
                    }
                }
            }
            
            Spacer()
        }
        .padding(.vertical, 4)
    }
    
    private func categoryIcon(_ category: PlantCategory) -> String {
        switch category {
        case .vegetable: return "🥬"
        case .herb: return "🌿"
        case .flower: return "🌸"
        case .fruit: return "🍎"
        case .root: return "🥕"
        case .legume: return "🫘"
        case .gourd: return "🎃"
        case .allium: return "🧅"
        case .brassica: return "🥦"
        case .nightshade: return "🍅"
        case .cucurbit: return "🥒"
        case .leafyGreen: return "🥗"
        case .other: return "🌱"
        }
    }
    
    private func sunIcon(_ sunReq: SunRequirement) -> Image {
        switch sunReq {
        case .fullSun: return Image(systemName: "sun.max.fill")
        case .partialSun: return Image(systemName: "sun.haze.fill")
        case .partialShade: return Image(systemName: "cloud.sun.fill")
        case .fullShade: return Image(systemName: "cloud.fill")
        }
    }
}
