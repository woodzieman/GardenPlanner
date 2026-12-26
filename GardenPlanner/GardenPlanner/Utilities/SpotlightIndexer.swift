import CoreSpotlight
import Foundation
import SwiftData

// MARK: - Core Spotlight (Siri Suggestions + Spotlight search)

//
// Indexing trays and gardens means "Siri, open my Bench 1 tray" and
// Spotlight search find them, and tapping a result launches the app with
// an `NSUserActivity` the scene routes through `DeepLinkRouter`.
//
// The store is small (dozens of rows at most), so a full refresh on launch
// and on every foreground is simpler and more robust than tracking every
// mutation site — stale items are deleted by diffing against the set of
// identifiers indexed last time.

enum SpotlightIndexer {
    static let trayPrefix = "seedtray-"
    static let gardenPrefix = "garden-"

    private static let trayDomain = "gardenplanner.seedtray"
    private static let gardenDomain = "gardenplanner.garden"
    private static let indexedIdentifiersKey = "SpotlightIndexer.indexedIdentifiers"

    /// Re-index every tray and garden. Safe to call repeatedly.
    static func reindex(context: ModelContext) {
        var items: [CSSearchableItem] = []

        for tray in (try? context.fetch(FetchDescriptor<SeedTray>())) ?? [] {
            let name = tray.name.isEmpty ? (tray.type?.name ?? "Seed Tray") : tray.name
            let attributes = CSSearchableItemAttributeSet(itemContentType: "public.item")
            attributes.title = name
            attributes.contentDescription = "Seed tray — \(tray.sownCount) of \(tray.totalCells) cells sown, \(tray.readyCount) ready to transplant."
            var keywords = ["seed tray", "seeds", "germination", "starting seeds"]
            if !tray.location.isEmpty { keywords.append(tray.location) }
            if let typeName = tray.type?.name { keywords.append(typeName) }
            attributes.keywords = keywords
            items.append(CSSearchableItem(
                uniqueIdentifier: "\(trayPrefix)\(tray.id.uuidString)",
                domainIdentifier: trayDomain,
                attributeSet: attributes
            ))
        }

        for garden in (try? context.fetch(FetchDescriptor<Garden>())) ?? [] {
            let attributes = CSSearchableItemAttributeSet(itemContentType: "public.item")
            attributes.title = garden.name
            attributes.contentDescription = "Garden — \(garden.plantCount) plant\(garden.plantCount == 1 ? "" : "s"), \(garden.plantableZoneCount) plantable zone\(garden.plantableZoneCount == 1 ? "" : "s")."
            var keywords = ["garden", "gardening", "plants", "beds"]
            if let zone = garden.profile?.usdaZone { keywords.append(zone) }
            attributes.keywords = keywords
            items.append(CSSearchableItem(
                uniqueIdentifier: "\(gardenPrefix)\(garden.id.uuidString)",
                domainIdentifier: gardenDomain,
                attributeSet: attributes
            ))
        }

        // Delete anything indexed previously that no longer exists.
        let previouslyIndexed = Set(UserDefaults.standard.stringArray(forKey: indexedIdentifiersKey) ?? [])
        let current = Set(items.map(\.uniqueIdentifier))
        let stale = previouslyIndexed.subtracting(current)
        if !stale.isEmpty {
            CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: Array(stale))
        }

        CSSearchableIndex.default().indexSearchableItems(items)
        UserDefaults.standard.set(Array(current), forKey: indexedIdentifiersKey)
    }
}
