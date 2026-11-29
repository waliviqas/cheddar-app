import Foundation

/*
This class's only job is: keep the net's 4 corners on the net in every picture while the player records.

It follows a small patch of the net around each corner, so the corners move whether the phone moves or the net does. A
patch that can't be found is left out; when none can be found, the last good corners are held, so reading never stops.
*/
public struct NetTracker: Sendable {
    public static let checkEvery = 4  // pictures between looks, to stay well inside each picture's time
    static let side = 31, spacing = 2, nearReach = 3, farReach = 12  // a patch's width, and every other pixel in it is used
    private static let samples = (side + spacing - 1) / spacing
    static let goodMiss = 10.0  // average brightness difference a found patch may still have
    static let minTexture = 8.0  // spread of brightness a patch needs, so it can't be found in the wrong place
    private static let nearOrder = closestFirst(nearReach), farOrder = closestFirst(farReach)

    private let start: [Vec2]
    private let patches: [Patch]
    private var move = Vec2(0, 0), seen = 0
    public private(set) var corners: [Vec2]

    struct Patch: Sendable {
        let left: Int, top: Int
        let pixels: [UInt8]
    }

    init(start picture: Plane, corners: [Vec2]) {
        self.start = corners
        self.corners = corners
        patches = corners.compactMap { Self.patch(picture, around: $0) }
    }

    // The corners on this picture. Only every few pictures is looked at; the rest keep the last answer.
    mutating func step(_ picture: Plane) -> [Vec2] {
        defer { seen += 1 }
        guard seen % Self.checkEvery == 0 else { return corners }
        let moves = patches.compactMap { find($0, in: picture, order: Self.nearOrder) ?? find($0, in: picture, order: Self.farOrder) }
        guard !moves.isEmpty else { return corners }
        move = Vec2(middle(moves.map(\.x)), middle(moves.map(\.y)))
        corners = start.map { $0 + move }
        return corners
    }

    private static func patch(_ picture: Plane, around corner: Vec2) -> Patch? {
        let left = Int(corner.x.rounded()) - side / 2, top = Int(corner.y.rounded()) - side / 2
        guard left >= 0, top >= 0, left + side <= picture.width, top + side <= picture.height else { return nil }
        var pixels: [UInt8] = []
        for row in stride(from: 0, to: side, by: spacing) {
            for column in stride(from: 0, to: side, by: spacing) { pixels.append(picture.bytes[(top + row) * picture.rowBytes + left + column]) }
        }
        let mean = pixels.reduce(0.0) { $0 + Double($1) } / Double(pixels.count)
        let spread = (pixels.reduce(0.0) { $0 + (Double($1) - mean) * (Double($1) - mean) } / Double(pixels.count)).squareRoot()
        return spread >= minTexture ? Patch(left: left, top: top, pixels: pixels) : nil
    }

    // The moves within reach, nearest first, so the right spot usually comes early and the rest stop early.
    private static func closestFirst(_ reach: Int) -> [(x: Int, y: Int)] {
        (-reach...reach).flatMap { y in (-reach...reach).map { x in (x: x, y: y) } }.sorted { abs($0.x) + abs($0.y) < abs($1.x) + abs($1.y) }
    }

    // Where the patch went since the start, to a part of a pixel, if it can be found within reach of its last move.
    private func find(_ patch: Patch, in picture: Plane, order: [(x: Int, y: Int)]) -> Vec2? {
        let fromX = Int(move.x.rounded()), fromY = Int(move.y.rounded())
        var best: (x: Int, y: Int, miss: Int)?
        for step in order {
            let x = fromX + step.x, y = fromY + step.y
            guard let miss = misses(patch, picture, x, y, limit: best?.miss ?? .max) else { continue }
            if miss < best?.miss ?? .max { best = (x, y, miss) }
        }
        guard let best else { return nil }

        // The best spot must beat all 4 neighbors; at the edge of the reach, the patch may have gone farther. A parabola
        // through the neighbors then settles the part of a pixel, and how small the miss gets there.
        guard let left = misses(patch, picture, best.x - 1, best.y), let right = misses(patch, picture, best.x + 1, best.y),
              let up = misses(patch, picture, best.x, best.y - 1), let down = misses(patch, picture, best.x, best.y + 1),
              min(left, right, up, down) >= best.miss else { return nil }
        func settle(_ before: Int, _ after: Int) -> (shift: Double, drop: Double) {
            let curve = Double(before + after - 2 * best.miss)
            guard curve > 0 else { return (0, 0) }
            return (Double(before - after) / (2 * curve), Double((before - after) * (before - after)) / (8 * curve))
        }
        let across = settle(left, right), downward = settle(up, down)
        let leftOver = max(0, Double(best.miss) - across.drop - downward.drop) / Double(Self.samples * Self.samples)
        guard leftOver.squareRoot() <= Self.goodMiss else { return nil }
        return Vec2(Double(best.x) + across.shift, Double(best.y) + downward.shift)
    }

    // The summed squared brightness differences between the patch and the picture, moved by x and y, if it fits inside.
    // Adding stops once past the limit, since that spot has already lost.
    private func misses(_ patch: Patch, _ picture: Plane, _ x: Int, _ y: Int, limit: Int = .max) -> Int? {
        let left = patch.left + x, top = patch.top + y
        guard left >= 0, top >= 0, left + Self.side <= picture.width, top + Self.side <= picture.height else { return nil }
        return patch.pixels.withUnsafeBufferPointer { stored in
            var total = 0, then = stored.baseAddress!, here = picture.bytes + top * picture.rowBytes + left
            for _ in 0..<Self.samples {
                for column in 0..<Self.samples {
                    let difference = Int(here[column &* Self.spacing]) &- Int(then[column])
                    total = total &+ difference &* difference
                }
                if total >= limit { return total }
                here += picture.rowBytes &* Self.spacing
                then += Self.samples
            }
            return total
        }
    }

    private func middle(_ values: [Double]) -> Double {
        let sorted = values.sorted(), half = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[half - 1] + sorted[half]) / 2 : sorted[half]
    }
}

// One picture's brightness, a byte per pixel, rowBytes apart. It's only borrowed for the length of a call.
struct Plane {
    let width: Int, height: Int, rowBytes: Int
    let bytes: UnsafePointer<UInt8>
}
