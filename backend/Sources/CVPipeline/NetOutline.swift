import CoreVideo
import Foundation
import simd

/*
This class's only job is: the net's outline and 3 × 3 grid as drawn on screen, hugging rounded top corners.

The 4 corners stay the speed math's anchors: at the top, where the straight post and crossbar edges would meet. Each top
corner's curve is measured once, in inches, so it can be redrawn through wherever tracking moves the corners.
*/
public struct NetOutline: Equatable, Sendable {
    static let width = 72.0, height = 48.0
    private static let zone = 0.12 * width  // how far from a corner a curve is looked for: the snap's skipped stretch of crossbar
    private static let inset = 0.0075 * height  // half the thinnest believable frame, so a scan starts inside it
    private static let curveSteps = 16, colorChange = 25.0

    public let corners: [Vec2]  // top-left, top-right, bottom-right, bottom-left
    public let leftBend: Double, rightBend: Double  // inches; 0 is a square corner

    public init(corners: [Vec2], leftBend: Double = 0, rightBend: Double = 0) {
        self.corners = corners
        self.leftBend = leftBend
        self.rightBend = rightBend
    }

    // Measures both top corners' curves where the frame gives way to the opening. A curve under a pixel is a square corner.
    static func fit(corners: [Vec2], picture: Picture) -> NetOutline {
        let map = Perspective(corners)
        func bend(onLeft: Bool) -> Double {
            let post = onLeft ? hypot(corners[3].x - corners[0].x, corners[3].y - corners[0].y)
                              : hypot(corners[2].x - corners[1].x, corners[2].y - corners[1].y)
            let bend = measuredBend(map, picture, onLeft: onLeft)
            return bend < height / post ? 0 : bend
        }
        return NetOutline(corners: corners, leftBend: bend(onLeft: true), rightBend: bend(onLeft: false))
    }

    // The same from a camera frame, the live camera's 420 or a saved video's.
    public static func fit(corners: [Vec2], frame: CVPixelBuffer) -> NetOutline {
        CVPixelBufferLockBaseAddress(frame, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(frame, .readOnly) }
        return fit(corners: corners, picture: Picture(frame: frame))
    }

    // From the left post's straight edge around to the crossbar's, in pixels.
    public var leftBendPoints: [Vec2] {
        curve(middle: Vec2(leftBend, leftBend), radius: leftBend, from: .pi, to: 1.5 * .pi).map(pixel)
    }

    // From the crossbar's straight edge around to the right post's, in pixels.
    public var rightBendPoints: [Vec2] {
        curve(middle: Vec2(Self.width - rightBend, rightBend), radius: rightBend, from: 1.5 * .pi, to: 2 * .pi).map(pixel)
    }

    // The whole outline, from the bottom of the left post up, around and down to the bottom of the right post.
    public var points: [Vec2] {
        [corners[3]] + leftBendPoints + rightBendPoints + [corners[2]]
    }

    // The 9 squares, top row first, each cut to the curves where it reaches them.
    public var squares: [[Vec2]] {
        (0..<3).flatMap { row in
            (0..<3).map { column in
                let across = Self.width / 3, down = Self.height / 3
                return square(Double(column) * across...Double(column + 1) * across,
                              Double(row) * down...Double(row + 1) * down).map(pixel)
            }
        }
    }

    private func pixel(_ inches: Vec2) -> Vec2 {
        Perspective(corners)(inches.x / Self.width, inches.y / Self.height)
    }

    private func curve(middle: Vec2, radius: Double, from start: Double, to end: Double) -> [Vec2] {
        guard radius > 0 else { return [Vec2(middle.x, middle.y)] }
        return (0...Self.curveSteps).map { step in
            let angle = start + (end - start) * Double(step) / Double(Self.curveSteps)
            return Vec2(middle.x + radius * cos(angle), middle.y + radius * sin(angle))
        }
    }

    // A grid square in inches, cut to the rounded opening: its corners that fall outside a curve give way to the curve.
    private func square(_ across: ClosedRange<Double>, _ down: ClosedRange<Double>) -> [Vec2] {
        let curves = [(middle: Vec2(leftBend, leftBend), radius: leftBend, onLeft: true),
                      (middle: Vec2(Self.width - rightBend, rightBend), radius: rightBend, onLeft: false)].filter { $0.radius > 0 }
        func isOutside(_ spot: Vec2) -> Bool {
            curves.contains { curve in
                let cornerSide = curve.onLeft ? spot.x < curve.middle.x : spot.x > curve.middle.x
                return cornerSide && spot.y < curve.middle.y && simd_distance(spot, curve.middle) > curve.radius + 1e-12
            }
        }
        func isInside(_ spot: Vec2) -> Bool {
            across.lowerBound - 1e-9...across.upperBound + 1e-9 ~= spot.x && down.lowerBound - 1e-9...down.upperBound + 1e-9 ~= spot.y
        }

        var spots = [Vec2(across.lowerBound, down.lowerBound), Vec2(across.upperBound, down.lowerBound),
                     Vec2(across.upperBound, down.upperBound), Vec2(across.lowerBound, down.upperBound)].filter { !isOutside($0) }
        for curve in curves {
            let onCornerSide = { (x: Double) in curve.onLeft ? x <= curve.middle.x : x >= curve.middle.x }
            for y in [down.lowerBound, down.upperBound] where y <= curve.middle.y && abs(y - curve.middle.y) <= curve.radius {
                let reach = (curve.radius * curve.radius - (y - curve.middle.y) * (y - curve.middle.y)).squareRoot()
                let x = curve.middle.x + (curve.onLeft ? -reach : reach)
                if across ~= x { spots.append(Vec2(x, y)) }
            }
            for x in [across.lowerBound, across.upperBound] where onCornerSide(x) && abs(x - curve.middle.x) <= curve.radius {
                let y = curve.middle.y - (curve.radius * curve.radius - (x - curve.middle.x) * (x - curve.middle.x)).squareRoot()
                if down ~= y { spots.append(Vec2(x, y)) }
            }
            let angles = curve.onLeft ? (Double.pi, 1.5 * .pi) : (1.5 * .pi, 2 * .pi)
            spots += self.curve(middle: curve.middle, radius: curve.radius, from: angles.0, to: angles.1).filter(isInside)
        }

        var kept: [Vec2] = []
        for spot in spots where !kept.contains(where: { simd_distance($0, spot) <= 1e-9 }) { kept.append(spot) }
        let middle = kept.reduce(.zero, +) / Double(max(kept.count, 1))
        return kept.sorted { atan2($0.y - middle.y, $0.x - middle.x) < atan2($1.y - middle.y, $1.x - middle.x) }
    }

    // One top corner's curve in inches: the circle that best fits where the frame gives way to the opening, along short
    // lines down from the crossbar and across from the post near that corner. 0 when the frame looks like the opening.
    private static func measuredBend(_ map: Perspective, _ picture: Picture, onLeft: Bool) -> Double {
        func color(_ along: Double, _ into: Double, downward: Bool) -> SIMD3<Double>? {
            let across = downward ? along : into, down = downward ? into : along
            let spot = map((onLeft ? across : width - across) / width, down / height)
            return picture.color(Int((spot.x + 0.5).rounded(.down)), Int((spot.y + 0.5).rounded(.down)))
                .map { SIMD3(Double($0.r), Double($0.g), Double($0.b)) }
        }

        var edges: [(along: Double, depth: Double)] = []
        for downward in [true, false] {
            for along in stride(from: 0.05, to: zone, by: 0.1) {
                guard let frame = color(along, -inset, downward: downward), let opening = color(along, zone, downward: downward),
                      simd_distance(frame, opening) > colorChange else { continue }
                func isFrame(_ into: Double) -> Bool {
                    guard let here = color(along, into, downward: downward) else { return false }
                    return simd_distance(here, frame) < simd_distance(here, opening)
                }
                var inFrame = -inset, inOpening = zone
                for _ in 0..<40 {
                    let half = (inFrame + inOpening) / 2
                    if isFrame(half) { inFrame = half } else { inOpening = half }
                }
                edges.append((along, inOpening))
            }
        }
        guard !edges.isEmpty else { return 0 }

        func miss(_ radius: Double) -> Double {
            edges.reduce(0) { total, edge in
                let off = radius - edge.along
                let depth = edge.along < radius ? radius - (radius * radius - off * off).squareRoot() : 0
                return total + (edge.depth - depth) * (edge.depth - depth)
            }
        }
        return stride(from: 0, through: zone, by: 0.005).min { miss($0) < miss($1) } ?? 0
    }
}

// The map from the net's face (0 to 1 across from the left post, 0 to 1 down from the crossbar) to the picture, fixed by
// where its 4 corners are (Heckbert's square-to-quad map).
struct Perspective {
    private let a, b, c, d, e, f, g, h: Double

    init(_ corners: [Vec2]) {
        let (x0, y0, x1, y1) = (corners[0].x, corners[0].y, corners[1].x, corners[1].y)
        let (x2, y2, x3, y3) = (corners[2].x, corners[2].y, corners[3].x, corners[3].y)
        let dx1 = x1 - x2, dx2 = x3 - x2, dx3 = x0 - x1 + x2 - x3
        let dy1 = y1 - y2, dy2 = y3 - y2, dy3 = y0 - y1 + y2 - y3
        let den = dx1 * dy2 - dx2 * dy1
        g = (dx3 * dy2 - dx2 * dy3) / den
        h = (dx1 * dy3 - dx3 * dy1) / den
        a = x1 - x0 + g * x1
        b = x3 - x0 + h * x3
        c = x0
        d = y1 - y0 + g * y1
        e = y3 - y0 + h * y3
        f = y0
    }

    func callAsFunction(_ across: Double, _ down: Double) -> Vec2 {
        let w = g * across + h * down + 1
        return Vec2((a * across + b * down + c) / w, (d * across + e * down + f) / w)
    }
}
