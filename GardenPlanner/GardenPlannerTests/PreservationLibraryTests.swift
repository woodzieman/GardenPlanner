import XCTest
@testable import GardenPlanner

/// Coverage for `PreservationLibrary` — the merge of the two curated tables,
/// the category fallback, and the honesty rules around it.
///
/// The merge is the part worth guarding: Kale, Collards, and Mustard Greens are
/// keyed in *both* shipped tables, so a naive dictionary merge would silently
/// drop one table's entries and nobody would notice until a crop lost its
/// cold-storage method.
final class PreservationLibraryTests: XCTestCase {

    // MARK: Catalog integrity

    func testCatalogIsNotEmpty() {
        XCTAssertGreaterThan(PreservationLibrary.plantCount, 50,
                             "the curated catalog should cover most of the database")
    }

    @MainActor
    func testEveryCatalogKeyIsARealVarietyName() {
        // A key that matches nothing in plants.json is unreachable — the user
        // can never get to it from a plant screen.
        let names = Set(PlantDatabaseService.shared.loadVarietiesSync().map(\.name))
        let orphans = PreservationLibrary.plantNames.filter { !names.contains($0) }
        XCTAssertTrue(orphans.isEmpty, "catalog keys with no matching variety: \(orphans)")
    }

    func testEveryMethodIdIsUnique() {
        var seen = Set<String>()
        var duplicates: [String] = []
        for methods in PreservationLibrary.catalog.values {
            for method in methods where !seen.insert(method.id).inserted {
                duplicates.append(method.id)
            }
        }
        XCTAssertTrue(duplicates.isEmpty, "duplicate method ids: \(duplicates)")
    }

    func testNoPlantCarriesTheSameTechniqueTwice() {
        // The merge unions by technique; a repeat means the union broke.
        for (plant, methods) in PreservationLibrary.catalog {
            let techniques = methods.map(\.technique)
            XCTAssertEqual(Set(techniques).count, techniques.count,
                           "\(plant) has duplicate techniques: \(techniques)")
        }
    }

    // MARK: The merge actually merged

    func testCropsPresentInBothTablesKeepEveryDistinctMethod() {
        // Kale is in both tables; GardenData adds cold storage that
        // LibraryData does not have. If the merge dropped one side, this fails.
        let kale = try! XCTUnwrap(PreservationLibrary.methods(for: "Kale"))
        let techniques = Set(kale.map(\.technique))
        XCTAssertTrue(techniques.contains(.freezing), "Kale lost freezing")
        XCTAssertTrue(techniques.contains(.dehydrating), "Kale lost dehydrating")
        XCTAssertTrue(techniques.contains(.coldStorage),
                      "Kale lost the cold-storage method that only one table had")
    }

    func testMethodCountExceedsEitherSingleTable() {
        let merged = PreservationLibrary.methodCount
        XCTAssertGreaterThan(merged, PreservationLibraryData.nightshades.values.reduce(0) { $0 + $1.count })
        XCTAssertGreaterThan(merged, PreservationGardenData.curated.count)
    }

    // MARK: Lookup

    func testExactLookupAndCaseInsensitiveFallback() {
        XCTAssertNotNil(PreservationLibrary.methods(for: "Tomatoes"))
        XCTAssertNotNil(PreservationLibrary.methods(for: "tomatoes"),
                        "a hand-typed name should still resolve")
        XCTAssertNotNil(PreservationLibrary.methods(for: "  TOMATOES  "))
        XCTAssertNil(PreservationLibrary.methods(for: ""))
        XCTAssertNil(PreservationLibrary.methods(for: "Unicorn Kale"))
    }

    func testHasCuratedMethodsDistinguishesExactFromFallback() {
        XCTAssertTrue(PreservationLibrary.hasCuratedMethods(for: "Tomatoes"))
        XCTAssertFalse(PreservationLibrary.hasCuratedMethods(for: "Unicorn Kale"))
    }

    // MARK: Category fallback

    func testEveryRepresentativePlantExistsInTheCatalog() {
        // A representative that isn't in the catalog would make the fallback
        // silently return nil and look like "no methods" in the UI.
        for category in PlantCategory.allCases {
            guard let representative = PreservationLibrary.representativePlant(for: category) else {
                continue
            }
            XCTAssertNotNil(PreservationLibrary.catalog[representative],
                            "\(category) points at \(representative), which isn't curated")
        }
    }

    func testFallbackIsLabelledAsFallback() {
        // `.vegetable`/`.other`/`.flower` deliberately have no representative:
        // guessing would show advice for the wrong plant.
        XCTAssertNil(PreservationLibrary.representativePlant(for: .flower))
        XCTAssertNil(PreservationLibrary.representativePlant(for: .other))
        XCTAssertNil(PreservationLibrary.suggestion(for: "Unicorn Kale", category: .flower))

        let fallback = try! XCTUnwrap(
            PreservationLibrary.suggestion(for: "Unicorn Kale", category: .nightshade))
        XCTAssertFalse(fallback.isExact)
        XCTAssertEqual(fallback.writtenFor, "Tomatoes")
        XCTAssertFalse(fallback.techniqueSummary.isEmpty)
    }

    func testExactSuggestionIsMarkedExact() {
        let suggestion = try! XCTUnwrap(
            PreservationLibrary.suggestion(for: "Broccoli", category: .brassica))
        XCTAssertTrue(suggestion.isExact)
        XCTAssertEqual(suggestion.writtenFor, "Broccoli")
    }

    // MARK: Techniques

    func testTechniquesUsedOnlyContainsTechniquesThatAppear() {
        let used = PreservationLibrary.techniquesUsed
        XCTAssertFalse(used.isEmpty)
        for technique in used {
            XCTAssertFalse(PreservationLibrary.methods(using: technique).isEmpty,
                           "\(technique) reported as used but has no methods")
        }
    }

    func testCanningTechniquesAreFlaggedForSafety() {
        let canning = PreservationLibrary.canningTechniques
        XCTAssertEqual(canning, [.pressureCanning, .waterBathCanning])
        // Any method using a canning technique must carry safety notes — that
        // is the whole point of the badge.
        for technique in canning {
            for method in PreservationLibrary.methods(using: technique) {
                XCTAssertFalse(method.safety.isEmpty,
                               "\(method.id) uses \(technique) but has no safety notes")
            }
        }
    }

    func testSourcesAreDocumented() {
        XCTAssertGreaterThanOrEqual(PreservationLibrary.sources.count, 3,
                                    "process times need a traceable source")
    }
}
