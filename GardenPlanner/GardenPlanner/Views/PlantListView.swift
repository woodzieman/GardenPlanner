import SwiftData
import SwiftUI

/// Browse and search the plant database.
/// Filter by category, search by name, view details.

struct PlantListView: View {
    @State private var searchQuery = ""
    @State private var selectedCategory: PlantCategory? = nil
    /// Pollinator & wildlife mode (idea #7): filter the library to plants with
    /// curated pollinator value or a flower/herb category.
    @State private var pollinatorOnly = false

    // G-8 (GUI audit 2026-12-17): the library had no sort control and no way
    // to see the plants you've actually placed. Two new dimensions:
    //   scope — Library (curated database) vs My Plants (your instances)
    //   sort  — name / days-to-maturity / category
    @State private var scope: PlantScope = .library
    @State private var sortOrder: PlantSort = .name

    @Query(sort: \PlantInstance.varietyName) private var instances: [PlantInstance]

    enum PlantScope: String, CaseIterable, Identifiable {
        case library = "Library"
        case mine = "My Plants"
        var id: String { rawValue }

        /// Display label as a localization key — `rawValue` is a stable id,
        /// not display text, so the segmented control must not render it.
        var label: LocalizedStringKey {
            switch self {
            case .library: "Library"
            case .mine: "My Plants"
            }
        }
    }

    enum PlantSort: String, CaseIterable, Identifiable {
        case name = "Name"
        case maturity = "Days to maturity"
        case category = "Category"
        var id: String { rawValue }

        /// Display label as a localization key (see `PlantScope.label`).
        var label: LocalizedStringKey {
            switch self {
            case .name: "Name"
            case .maturity: "Days to maturity"
            case .category: "Category"
            }
        }
    }

    /// Cached varieties loaded asynchronously.
    @State private var allVarieties: [Variety] = []
    @State private var isLoading = true

    /// Memoized filtered result — updated only when search/category/sort changes.
    @State private var filteredVarieties: [Variety] = []

    private func updateFiltered() {
        let searched = searchQuery.isEmpty ? allVarieties : PlantDatabaseService.shared.search(query: searchQuery)
        let byCategory = selectedCategory == nil ? searched : searched.filter { $0.category == selectedCategory }
        var result = pollinatorOnly
            ? byCategory.filter { PollinatorService.isPollinatorFriendly($0) }
            : byCategory
        // G-8: sort control (library scope).
        switch sortOrder {
        case .name: result.sort { $0.name < $1.name }
        case .maturity: result.sort { $0.daysToMature < $1.daysToMature }
        case .category: result.sort { ($0.category.rawValue, $0.name) < ($1.category.rawValue, $1.name) }
        }
        filteredVarieties = result
    }

    /// G-8: "My Plants" scope — the user's placed instances, filtered by the
    /// same search/category/pollinator controls wherever a variety resolves.
    private var myPlantRows: [PlantInstance] {
        let query = searchQuery.trimmingCharacters(in: .whitespaces)
        return instances.filter { instance in
            let variety = resolvedVariety(for: instance)
            if !query.isEmpty {
                let name = variety?.name ?? instance.varietyName
                guard name.localizedCaseInsensitiveContains(query) else { return false }
            }
            if let category = selectedCategory, variety?.category != category { return false }
            if pollinatorOnly, let variety, !PollinatorService.isPollinatorFriendly(variety) { return false }
            return true
        }
    }

    private func resolvedVariety(for instance: PlantInstance) -> Variety? {
        if let variety = instance.variety { return variety }
        return PlantDatabaseService.shared.search(query: instance.varietyName).first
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
                plantLibraryList
            }
        }
        // Audit §A2/§A5: cap content width on iPad / landscape.
        .maxContentWidth()
        .onChange(of: searchQuery) { _, _ in updateFiltered() }
        .onChange(of: selectedCategory) { _, _ in updateFiltered() }
        .onChange(of: pollinatorOnly) { _, _ in updateFiltered() }
        .onChange(of: sortOrder) { _, _ in updateFiltered() }
    }

    // Extracted so the tab-root .maxContentWidth() wrapper doesn't
    // force the compiler to type-check the whole library list in one shot.
    private var plantLibraryList: some View {
        List {
            filterSection
            if scope == .library {
                libraryResults
            } else {
                myPlantResults
            }
        }
        .navigationTitle("Plant Library")
        // GUI #19: system search field (cancel button, keyboard dismiss,
        // search-suggestion support) replaces the hand-rolled text field.
        .searchable(
            text: $searchQuery,
            placement: .navigationBarDrawer(displayMode: .automatic),
            prompt: "Search plants"
        )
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
        .badge(scope == .library ? filteredVarieties.count : myPlantRows.count)
    }

    // Filter controls, split out so the List body type-checks quickly.
    private var filterSection: some View {
        Section("Filters") {
            // G-8: scope toggle — curated library vs your placed plants.
            Picker("Scope", selection: $scope) {
                ForEach(PlantScope.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Show library varieties or my placed plants")

            Picker("Category", selection: $selectedCategory) {
                Text("All").tag(nil as PlantCategory?)
                ForEach(PlantCategory.allCases, id: \.self) { cat in
                    let icon = categoryIcon(cat)
                    Text("\(icon) \(cat.rawValue)").tag(cat as PlantCategory?)
                }
            }
            .pickerStyle(.navigationLink)

            // G-8: sort control.
            Picker("Sort by", selection: $sortOrder) {
                ForEach(PlantSort.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .accessibilityLabel("Sort results")

            Toggle(isOn: $pollinatorOnly) {
                Label("Pollinator-friendly only", systemImage: "flower")
            }
            .accessibilityLabel("Show only pollinator-friendly plants")
        }
    }

    private var libraryResults: some View {
        ForEach(filteredVarieties) { variety in
            NavigationLink {
                PlantDetailView(variety: variety)
            } label: {
                varietyRow(variety)
            }
        }
    }

    @ViewBuilder
    private var myPlantResults: some View {
        if myPlantRows.isEmpty {
            Text("Nothing placed yet — add plants in the Layout editor, or relax the filters.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        ForEach(myPlantRows) { instance in
            if let variety = resolvedVariety(for: instance) {
                NavigationLink {
                    PlantDetailView(variety: variety)
                } label: {
                    myPlantRow(instance)
                }
            } else {
                myPlantRow(instance)
            }
        }
    }

    /// G-8: row for a placed plant — name, quantity, zone, status.
    private func myPlantRow(_ instance: PlantInstance) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "leaf.fill")
                .font(.title3)
                .foregroundStyle(Color.gardenPrimary)
                .frame(minWidth: 32)

            VStack(alignment: .leading, spacing: 4) {
                Text(instance.variety?.name ?? instance.varietyName)
                    .font(.body)
                    .fontWeight(.medium)

                HStack(spacing: 6) {
                    Text("×\(instance.quantity)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    if let zone = instance.zone?.name {
                        Text("·").foregroundStyle(.secondary)
                        Text(zone)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Text("·").foregroundStyle(.secondary)

                    Text(instance.status.rawValue)
                        .font(.caption2)
                        // G-4: warning state pairs the token color with the
                        // status word itself — not color alone.
                        .foregroundStyle(instance.isWarning ? Color.gardenWarning : Color.secondary)
                }
            }

            Spacer()
        }
        .padding(.vertical, 4)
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
                        .accessibilityLabel(
                            "Pollinator value \(info.value) of 3, blooms \(PollinatorService.bloomRangeText(info.bloomMonths))"
                        )
                    }
                }
            }

            Spacer()
        }
        .padding(.vertical, 4)
    }

    private func categoryIcon(_ category: PlantCategory) -> String {
        switch category {
        case .vegetable: "🥬"
        case .herb: "🌿"
        case .flower: "🌸"
        case .fruit: "🍎"
        case .root: "🥕"
        case .legume: "🫘"
        case .gourd: "🎃"
        case .allium: "🧅"
        case .brassica: "🥦"
        case .nightshade: "🍅"
        case .cucurbit: "🥒"
        case .leafyGreen: "🥗"
        case .other: "🌱"
        }
    }

    private func sunIcon(_ sunReq: SunRequirement) -> Image {
        switch sunReq {
        case .fullSun: Image(systemName: "sun.max.fill")
        case .partialSun: Image(systemName: "sun.haze.fill")
        case .partialShade: Image(systemName: "cloud.sun.fill")
        case .fullShade: Image(systemName: "cloud.fill")
        }
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    PlantListView()
        .previewEnvironment()
}
