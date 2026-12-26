import Foundation
import Observation

// MARK: - Deep links (Siri intents + Spotlight)

//
// App Intents that want to *show* something (open a tray, open a garden)
// run with `openAppWhenRun = true`. They park the destination here; the
// tab bar and the list views consume it when they appear or come forward,
// so the link works whether the app was cold-launched by Siri or was
// already in the foreground.

/// Where a deep link wants to take the app.
enum DeepLinkTarget: Equatable {
    case seedTray(UUID)
    case garden(UUID)

    /// Parse a Spotlight `uniqueIdentifier` (see `SpotlightIndexer`) back
    /// into a target. Returns nil for anything this app didn't index.
    static func parse(_ identifier: String) -> DeepLinkTarget? {
        if identifier.hasPrefix("seedtray-"),
           let id = UUID(uuidString: String(identifier.dropFirst("seedtray-".count)))
        {
            return .seedTray(id)
        }
        if identifier.hasPrefix("garden-"),
           let id = UUID(uuidString: String(identifier.dropFirst("garden-".count)))
        {
            return .garden(id)
        }
        return nil
    }
}

/// Tiny observable router shared between intents (writers) and views
/// (readers). `@MainActor` because everything that touches it is UI-side;
/// intent `perform()` methods are async, so they can simply `await` it.
@MainActor
@Observable
final class DeepLinkRouter {
    static let shared = DeepLinkRouter()

    /// Tab to switch to ("seeds" / "garden"), consumed by MainTabView.
    private(set) var pendingTab: String?
    private(set) var pendingTrayID: UUID?
    private(set) var pendingGardenID: UUID?

    private init() {}

    func route(_ target: DeepLinkTarget) {
        switch target {
        case let .seedTray(id):
            pendingTab = "seeds"
            pendingTrayID = id
            pendingGardenID = nil
        case let .garden(id):
            pendingTab = "garden"
            pendingGardenID = id
            pendingTrayID = nil
        }
    }

    func openSeedTray(_ id: UUID) { route(.seedTray(id)) }
    func openGarden(_ id: UUID) { route(.garden(id)) }

    // Each view consumes exactly its own key, so a tray link and a garden
    // link can never steal each other's destination.

    func consumeTab() -> String? {
        let tab = pendingTab
        pendingTab = nil
        return tab
    }

    func consumeTray() -> UUID? {
        let id = pendingTrayID
        pendingTrayID = nil
        return id
    }

    func consumeGarden() -> UUID? {
        let id = pendingGardenID
        pendingGardenID = nil
        return id
    }
}
