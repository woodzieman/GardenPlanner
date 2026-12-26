import Foundation

// MARK: - Seed tray math (pure functions, no SwiftData)

//
// Kept separate from the @Model layer so grid sizing, validation, and
// planning arithmetic can be unit-tested without a container — the same
// split ReminderEngine / FrostDateService use.

enum SeedTrayMath {
    static let minRows = 1
    static let maxRows = 24
    static let minColumns = 1
    static let maxColumns = 24
    static let minDimensionInches = 1.0
    static let maxDimensionInches = 48.0

    /// A tray shape is usable only if its grid and footprint are sane.
    /// A 0-row or 25-column tray would pre-populate nothing or hundreds of
    /// cells, and a 0″ tray has a meaningless cell size.
    static func isValidType(rows: Int, columns: Int, lengthInches: Double, widthInches: Double) -> Bool {
        rows >= minRows && rows <= maxRows
            && columns >= minColumns && columns <= maxColumns
            && lengthInches >= minDimensionInches && lengthInches <= maxDimensionInches
            && widthInches >= minDimensionInches && widthInches <= maxDimensionInches
    }

    static func isValidType(_ type: SeedTrayType) -> Bool {
        isValidType(
            rows: type.rows,
            columns: type.columns,
            lengthInches: type.lengthInches,
            widthInches: type.widthInches
        )
    }

    static func totalCells(rows: Int, columns: Int) -> Int {
        max(0, rows) * max(0, columns)
    }

    /// Rows-major index of a cell in a grid, or nil when out of bounds.
    static func flatIndex(row: Int, column: Int, columns: Int) -> Int? {
        guard row >= 0, column >= 0, columns > 0, column < columns else { return nil }
        return row * columns + column
    }

    /// The (row, column) for a flat, row-major index, or nil when out of bounds.
    static func position(atFlatIndex index: Int, columns: Int) -> (row: Int, column: Int)? {
        guard index >= 0, columns > 0 else { return nil }
        return (index / columns, index % columns)
    }

    /// Whole trays needed for `seedlings` at `cellsPerTray` usable cells
    /// each. Rounds up — half a tray of seedlings still needs a tray.
    static func traysNeeded(seedlings: Int, cellsPerTray: Int) -> Int {
        guard seedlings > 0, cellsPerTray > 0 else { return 0 }
        return (seedlings + cellsPerTray - 1) / cellsPerTray
    }

    /// "2′", "1′ 6″", "6″", "1.3″" — feet when ≥ 12″, one decimal below an
    /// inch, whole inches otherwise. Display only; storage stays in inches.
    static func formatLength(_ inches: Double) -> String {
        let value = max(0, inches)
        if value >= 12 {
            let feet = Int(value / 12)
            let remainder = value - Double(feet) * 12
            if remainder < 0.05 { return "\(feet)′" }
            return "\(feet)′ \(formatInches(remainder))"
        }
        return formatInches(value)
    }

    private static func formatInches(_ inches: Double) -> String {
        if inches < 1 {
            // 1⅓″ → "1.3″" (one decimal, trailing .0 trimmed by the < 1 guard
            // plus the whole-number branch below for values like 2.0).
            let rounded = (inches * 10).rounded() / 10
            if rounded == rounded.rounded() { return "\(Int(rounded))″" }
            return String(format: "%.1f″", rounded)
        }
        if abs(inches - inches.rounded()) < 0.05 { return "\(Int(inches.rounded()))″" }
        return String(format: "%.1f″", inches)
    }
}
