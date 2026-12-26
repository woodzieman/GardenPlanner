import Foundation
import simd

// MARK: - Ground orientation

/// Orientation of scanned ground in ARKit world coordinates.
///
/// Coordinate convention: when the AR session runs `.gravityAndHeading`
/// alignment (the LiDAR path in `LiDARScanner`), world axes map to real
/// directions — +X east, +Y up (against gravity), −Z true north, +Z south
/// (Apple, `ARWorldAlignment.gravityAndHeading`). With `.gravity`-only
/// alignment (non-LiDAR fallback) Y is still up but compass directions are
/// unknown: `aspectDegrees` is nil and `hasNorthReference` is false.
struct GroundOrientation: Codable, Equatable, Sendable {
    /// Angle between the ground-plane normal and vertical, in degrees (0 = flat).
    var tiltDegrees: Double
    /// Compass bearing (0..<360, true north = 0) of the steepest downhill
    /// direction — the way the slope faces. nil when flat or when the scan
    /// had no north reference.
    var aspectDegrees: Double?
    /// Whether the capturing session was north-aligned (`.gravityAndHeading`
    /// with Location Services available).
    var hasNorthReference: Bool
    /// Unit plane normal in world coordinates [x, y, z]; y ≥ 0 (up-facing).
    var normal: [Double]

    /// Tilt below this is treated as flat (no meaningful aspect).
    static let flatThresholdDegrees = 0.5

    var isFlat: Bool { tiltDegrees < Self.flatThresholdDegrees }

    /// 16-point compass name for `aspectDegrees` (e.g. "SSE"), or nil.
    var aspectCardinal: String? {
        aspectDegrees.map { CardinalCompass.name(forDegrees: $0) }
    }
}

// MARK: - Cardinal compass

/// 16-point compass naming for bearings in degrees (0 = north, 90 = east).
enum CardinalCompass {
    private static let points = [
        "N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
        "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW",
    ]

    static func name(forDegrees degrees: Double) -> String {
        let normalized = (degrees.truncatingRemainder(dividingBy: 360) + 360)
            .truncatingRemainder(dividingBy: 360)
        let index = Int((normalized + 11.25) / 22.5) % 16
        return points[index]
    }
}

// MARK: - Sun geometry

/// Solar position and surface sun-exposure estimates for a ground plane.
///
/// Uses the standard declination/hour-angle approximation (accurate to a few
/// tenths of a degree — plenty for gardening). Hours are LOCAL SOLAR time
/// (12 = solar noon). The daily index is normalized against flat, unobstructed
/// ground on the same day, so 100 = open full sun — the same semantic as
/// `SurfaceZone.lightLevel`. Terrain shadows from trees/buildings are NOT
/// modeled; only slope and aspect affect the estimate.
enum SunGeometry {
    /// Fallback latitude when the profile location can't be resolved
    /// (the app's home turf: Kansas, USDA zone 5).
    static let defaultLatitude = 39.0

    /// Day-of-year constants for the solstices (good to ~1 day).
    static let summerSolsticeDay = 172 // Jun 21
    static let winterSolsticeDay = 355 // Dec 21

    /// Solar declination for a day of year (1...366), in degrees.
    static func declination(dayOfYear: Int) -> Double {
        23.44 * sin(2 * .pi * Double(284 + dayOfYear) / 365.0)
    }

    /// Sun altitude & azimuth (degrees; azimuth 0 = north, 90 = east,
    /// 180 = south) at a latitude, day of year, and local solar hour (0...24).
    static func altitudeAzimuth(latitude: Double, dayOfYear: Int,
                                solarHour: Double) -> (altitude: Double, azimuth: Double)
    {
        let phi = latitude * .pi / 180
        let delta = declination(dayOfYear: dayOfYear) * .pi / 180
        let hourAngle = (solarHour - 12) * 15 * .pi / 180

        let sinAlt = sin(phi) * sin(delta) + cos(phi) * cos(delta) * cos(hourAngle)
        let altitude = asin(max(-1, min(1, sinAlt)))

        var azimuth: Double
        let cosAlt = cos(altitude)
        if cosAlt < 1e-9 {
            azimuth = 180 // sun at the zenith — azimuth undefined; south is a fine proxy
        } else {
            var cosA = (sin(delta) - sinAlt * sin(phi)) / (cosAlt * cos(phi))
            cosA = max(-1, min(1, cosA))
            azimuth = acos(cosA) * 180 / .pi // 0...180 — morning side is east
            if solarHour > 12 {
                azimuth = 360 - azimuth // afternoon mirrors to the west
            }
        }
        return (altitude * 180 / .pi, azimuth)
    }

    /// Unit vector pointing TOWARD the sun, in world coordinates
    /// (+X east, +Y up, −Z north / +Z south — the `.gravityAndHeading` frame).
    static func sunVector(latitude: Double, dayOfYear: Int, solarHour: Double) -> SIMD3<Double> {
        let (altDeg, azDeg) = altitudeAzimuth(latitude: latitude, dayOfYear: dayOfYear, solarHour: solarHour)
        let alt = altDeg * .pi / 180
        let az = azDeg * .pi / 180
        return SIMD3<Double>(cos(alt) * sin(az), sin(alt), -cos(alt) * cos(az))
    }

    /// Normalized sun index (0...100) for a surface with `normal` between
    /// solar hours `from` and `to`: direct-sun accumulation vs. flat open
    /// ground over the same window. 100 = same exposure as flat ground.
    static func exposure(latitude: Double, dayOfYear: Int, from: Double, to: Double, normal: SIMD3<Double>) -> Double {
        let n = simd_length(normal) > 1e-9 ? simd_normalize(normal) : SIMD3<Double>(0, 1, 0)
        let up = SIMD3<Double>(0, 1, 0)
        var surface = 0.0
        var reference = 0.0
        var hour = from
        while hour <= to {
            let (alt, _) = altitudeAzimuth(latitude: latitude, dayOfYear: dayOfYear, solarHour: hour)
            if alt > 0 {
                let s = sunVector(latitude: latitude, dayOfYear: dayOfYear, solarHour: hour)
                surface += max(0, simd_dot(s, n))
                reference += max(0, simd_dot(s, up))
            }
            hour += 0.25
        }
        guard reference > 1e-9 else { return 0 }
        return min(100, 100 * surface / reference)
    }

    /// Convenience: full-day (0...24 solar hours) exposure index.
    static func sunIndex(latitude: Double, dayOfYear: Int, normal: SIMD3<Double>) -> Double {
        exposure(latitude: latitude, dayOfYear: dayOfYear, from: 0, to: 24, normal: normal)
    }
}

// MARK: - Shade profile

/// Shade characteristics of a scanned ground area — the numbers a gardener
/// needs to match the area against variety `SunRequirement`s.
struct ShadeProfile: Codable, Equatable {
    /// Estimated daily sun index today (0...100, 100 = open full sun).
    var sunIndex: Double
    var morningIndex: Double // 05...11 solar hours
    var middayIndex: Double // 11...15
    var afternoonIndex: Double // 15...20
    var winterSunIndex: Double // December solstice
    var summerSunIndex: Double // June solstice
    var latitude: Double
    var dayOfYear: Int

    /// Band label — same thresholds as `SurfaceZone.lightDescription`.
    var label: String { SurfaceZone.lightLabel(for: sunIndex) }

    /// One-line plain-English summary for UI.
    var summary: String {
        "≈\(Int(sunIndex.rounded()))/100 today · winter \(Int(winterSunIndex.rounded())) · summer \(Int(summerSunIndex.rounded()))"
    }

    /// Compute the profile for a north-referenced orientation.
    /// - Parameters:
    ///   - orientation: ground orientation from the scan (expects `hasNorthReference`).
    ///   - latitude: garden latitude (defaults to Kansas; refine via geocoding).
    ///   - date: day the profile is computed for (defaults to now).
    static func profile(
        orientation: GroundOrientation,
        latitude: Double = SunGeometry.defaultLatitude,
        date: Date = Date()
    ) -> ShadeProfile {
        // ordinality(of: .day, in: .year:) — `Calendar.Component.dayOfYear`
        // itself is iOS 18+, and the deployment target is lower.
        let day = Calendar.current.ordinality(of: .day, in: .year, for: date) ?? 1
        // A bad latitude (non-finite, or outside ±90°) would poison every
        // trig term downstream — fall back to the Kansas default / clamp.
        let latitude = latitude.isFinite ? min(max(latitude, -90), 90) : SunGeometry.defaultLatitude
        // Flat ground (or a missing/non-finite normal) → horizontal surface.
        let n = (orientation.isFlat || orientation.normal.count != 3
            || orientation.normal.contains(where: { !$0.isFinite }))
            ? SIMD3<Double>(0, 1, 0)
            : simd_normalize(SIMD3<Double>(orientation.normal[0], orientation.normal[1], orientation.normal[2]))
        return ShadeProfile(
            sunIndex: SunGeometry.sunIndex(latitude: latitude, dayOfYear: day, normal: n),
            morningIndex: SunGeometry.exposure(latitude: latitude, dayOfYear: day, from: 5, to: 11, normal: n),
            middayIndex: SunGeometry.exposure(latitude: latitude, dayOfYear: day, from: 11, to: 15, normal: n),
            afternoonIndex: SunGeometry.exposure(latitude: latitude, dayOfYear: day, from: 15, to: 20, normal: n),
            winterSunIndex: SunGeometry.sunIndex(
                latitude: latitude,
                dayOfYear: SunGeometry.winterSolsticeDay,
                normal: n
            ),
            summerSunIndex: SunGeometry.sunIndex(
                latitude: latitude,
                dayOfYear: SunGeometry.summerSolsticeDay,
                normal: n
            ),
            latitude: latitude,
            dayOfYear: day
        )
    }
}

// MARK: - Orientation service

/// Plane fitting + orientation derivation for scanned point clouds.
enum GroundOrientationService {
    /// Least-squares (PCA) plane fit through world-space points: the normal is
    /// the covariance's smallest-eigenvalue eigenvector, flipped to point up.
    /// Falls back to a horizontal plane through the centroid for degenerate
    /// clouds (< 3 points, collinear, or isotropic).
    static func fitPlane(points: [SIMD3<Float>]) -> Plane {
        // Drop non-finite samples: one NaN in the centroid poisons every
        // covariance entry and the fit silently degrades to garbage.
        let points = points.filter { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }
        // Fewer than 3 points can't define a plane — fall back to a
        // horizontal plane *through the centroid*, not through the origin
        // (the old `distance: 0` put the plane 5 m away from a single
        // point at y = 5, so every height read came out wrong).
        let centroid = points.isEmpty ? SIMD3<Float>(repeating: 0)
            : points.reduce(SIMD3<Float>(repeating: 0)) { $0 + $1 } / Float(points.count)
        guard points.count >= 3 else {
            return Plane(normal: simd_float3(0, 1, 0), distance: -centroid.y)
        }

        var cov = matrix_identity_float3x3 * 0
        for p in points {
            let d = p - centroid
            let (x, y, z) = (d.x, d.y, d.z)
            cov[0][0] += x * x; cov[0][1] += x * y; cov[0][2] += x * z
            cov[1][1] += y * y; cov[1][2] += y * z
            cov[2][2] += z * z
        }
        cov[1][0] = cov[0][1]
        cov[2][0] = cov[0][2]
        cov[2][1] = cov[1][2]

        guard let axis = smallestEigenvector(of: cov) else {
            return Plane(normal: simd_float3(0, 1, 0), distance: -centroid.y)
        }
        let upFacing = axis.y < 0 ? -axis : axis
        let normal = simd_normalize(upFacing)
        return Plane(normal: normal, distance: -simd_dot(normal, centroid))
    }

    /// Derive tilt + compass aspect from a fitted plane.
    /// - Parameter hasNorthReference: true when the session ran
    ///   `.gravityAndHeading` with Location Services available — then world
    ///   −Z is true north and +X is east, so the downhill direction maps to a
    ///   compass bearing. Otherwise only tilt is reported.
    static func orientation(plane: Plane, hasNorthReference: Bool) -> GroundOrientation {
        let raw = SIMD3<Double>(Double(plane.normal.x), Double(plane.normal.y), Double(plane.normal.z))
        let n = simd_length(raw) > 1e-6 ? simd_normalize(raw) : SIMD3<Double>(0, 1, 0)
        let tilt = acos(max(-1, min(1, abs(n.y)))) * 180 / .pi

        var aspect: Double?
        if tilt >= GroundOrientation.flatThresholdDegrees, hasNorthReference {
            let gravity = SIMD3<Double>(0, -1, 0)
            let downhill = gravity - simd_dot(gravity, n) * n
            if simd_length(downhill) > 1e-6 {
                let d = simd_normalize(downhill)
                // Bearing from north: east = +X, north = −Z.
                let bearing = atan2(d.x, -d.z) * 180 / .pi
                aspect = (bearing + 360).truncatingRemainder(dividingBy: 360)
            }
        }
        return GroundOrientation(
            tiltDegrees: tilt,
            aspectDegrees: aspect,
            hasNorthReference: hasNorthReference,
            normal: [n.x, n.y, n.z]
        )
    }

    // MARK: - 3×3 symmetric eigensolver

    /// Eigenvector of the symmetric `matrix` belonging to its SMALLEST
    /// eigenvalue — the ground-plane normal for a PCA fit. Closed-form
    /// trigonometric cubic (no dependencies); nil for isotropic matrices
    /// (every direction equivalent) or numerically degenerate cases.
    static func smallestEigenvector(of matrix: simd_float3x3) -> SIMD3<Float>? {
        let m00 = matrix[0][0], m11 = matrix[1][1], m22 = matrix[2][2]
        let m01 = matrix[0][1], m02 = matrix[0][2], m12 = matrix[1][2]

        // Shift to zero-trace: B = M − (tr/3)·I (same eigenvectors).
        let shift = (m00 + m11 + m22) / 3
        let b00 = m00 - shift, b11 = m11 - shift, b22 = m22 - shift

        // p = ||B||²_F / 2 (off-diagonals counted twice, then halved).
        let p = (b00 * b00 + b11 * b11 + b22 * b22
            + 2 * (m01 * m01 + m02 * m02 + m12 * m12)) / 2
        guard p > 1e-12 else { return nil } // isotropic — no preferred direction

        // det(B), then det(B₂) where B₂ = B/√p (det scales by p^(−3/2)).
        let detB = b00 * (b11 * b22 - m12 * m12)
            - m01 * (m01 * b22 - m12 * m02)
            + m02 * (m01 * m12 - b11 * m02)
        let sqrtP = sqrt(p)
        let threeRootThreeOver2: Float = 2.59807621135 // 3√3/2
        var r = threeRootThreeOver2 * detB / (sqrtP * sqrtP * sqrtP)
        r = max(-1, min(1, r))

        // Eigenvalues of B₂: λₖ = (2/√3)·cos(a + 2πk/3), a = acos(r)/3.
        let a = acos(r) / 3
        let c: Float = 1.15470053838 // 2/√3
        let l0 = c * cos(a)
        let l1 = c * cos(a + 2 * Float.pi / 3)
        let l2 = c * cos(a + 4 * Float.pi / 3)
        let lambdaB2 = min(l0, min(l1, l2))
        let lambda = shift + sqrtP * lambdaB2 // smallest eigenvalue of M

        // Eigenvector: cross products of (M − λI)'s row pairs; the pair with
        // the longest cross product is the most reliable direction.
        let r0 = SIMD3<Float>(m00 - lambda, m01, m02)
        let r1 = SIMD3<Float>(m01, m11 - lambda, m12)
        let r2 = SIMD3<Float>(m02, m12, m22 - lambda)
        let c0 = simd_cross(r0, r1), c1 = simd_cross(r1, r2), c2 = simd_cross(r2, r0)
        let n0 = simd_length(c0), n1 = simd_length(c1), n2 = simd_length(c2)
        var best = c0, bestLen = n0
        if n1 > bestLen { best = c1; bestLen = n1 }
        if n2 > bestLen { best = c2; bestLen = n2 }
        // Scale-relative degeneracy gate: for collinear/isotropic clouds the
        // cross products are pure float noise — reject anything below 1e-6 of
        // the matrix scale² so fitPlane falls back to a horizontal plane.
        let scale = max(max(abs(r0.x), abs(r0.y), abs(r0.z)),
                        max(max(abs(r1.x), abs(r1.y), abs(r1.z)),
                            max(abs(r2.x), abs(r2.y), abs(r2.z))))
        guard bestLen > 1e-6 * scale * scale else { return nil }
        return simd_normalize(best)
    }
}
