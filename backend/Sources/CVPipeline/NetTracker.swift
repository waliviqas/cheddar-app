import CoreVideo
import Foundation

/*
This class's only job is: keep the net's 4 corners on the net in every picture while the player records.

It follows a small patch of the net around each corner, so each corner moves with the net whether the phone moves or the
net does. A corner whose patch can't be found moves with the others; when none can be found, the last good corners are
held, so reading never stops.
*/
public struct NetTracker: Sendable {
    public static let checkEvery = 4  // pictures between looks, to stay well inside each picture's time
    static let side = 31, nearReach = 3, farReach = 12  // a patch's width; half its pixels are used, in a checkerboard
    private static let samples = (side * side + 1) / 2
    static let goodMiss = 10.0  // average brightness difference a found patch may still have
    static let minTexture = 8.0  // spread of brightness a patch needs, so it can't be found in the wrong place
    private static let nearOrder = closestFirst(nearReach), farOrder = closestFirst(farReach)

    private let start: [Vec2]
    private let patches: [Patch?]  // one per corner, none where there's too little to follow
    private var lean: [Vec2] = []  // what each patch's part-pixel answer reads on the first picture, where nothing has moved
    private var moves: [Vec2], seen = 0
    public private(set) var corners: [Vec2]

    struct Patch: Sendable {
        let left: Int, top: Int
        let pixels: [UInt8]
    }

    init(start picture: Plane, corners: [Vec2]) {
        self.start = corners
        self.corners = corners
        moves = corners.map { _ in Vec2(0, 0) }
        patches = corners.map { Self.patch(picture, around: $0) }
        lean = patches.map { patch in patch.flatMap { find($0, in: picture, from: Vec2(0, 0), order: Self.nearOrder) } ?? Vec2(0, 0) }
    }

    // The corners on this picture. Only every few pictures is looked at; the rest keep the last answer.
    mutating func step(_ picture: Plane) -> [Vec2] {
        defer { seen += 1 }
        guard seen % Self.checkEvery == 0 else { return corners }
        let found = patches.indices.map { corner in
            patches[corner].flatMap { patch in
                (find(patch, in: picture, from: moves[corner], order: Self.nearOrder)
                    ?? find(patch, in: picture, from: moves[corner], order: Self.farOrder)).map { $0 - lean[corner] }
            }
        }
        let good = found.compactMap { $0 }
        guard !good.isEmpty else { return corners }
        let typical = Vec2(middle(good.map(\.x)), middle(good.map(\.y)))
        moves = found.map { $0 ?? typical }
        corners = zip(start, moves).map { $0 + $1 }
        return corners
    }

    private static func patch(_ picture: Plane, around corner: Vec2) -> Patch? {
        let left = Int(corner.x.rounded()) - side / 2, top = Int(corner.y.rounded()) - side / 2
        guard left >= 0, top >= 0, left + side <= picture.width, top + side <= picture.height else { return nil }
        var pixels: [UInt8] = []
        for row in 0..<side {
            for column in stride(from: row % 2, to: side, by: 2) {
                pixels.append(picture.bytes[(top + row) * picture.rowBytes + (left + column) * picture.pixelStride])
            }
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
    private func find(_ patch: Patch, in picture: Plane, from move: Vec2, order: [(x: Int, y: Int)]) -> Vec2? {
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
        let leftOver = max(0, Double(best.miss) - across.drop - downward.drop) / Double(Self.samples)
        guard leftOver.squareRoot() <= Self.goodMiss else { return nil }
        return Vec2(Double(best.x) + across.shift, Double(best.y) + downward.shift)
    }

    // The summed squared brightness differences between the patch and the picture, moved by x and y, if it fits inside.
    // Adding stops once past the limit, since that spot has already lost.
    private func misses(_ patch: Patch, _ picture: Plane, _ x: Int, _ y: Int, limit: Int = .max) -> Int? {
        let left = patch.left + x, top = patch.top + y
        guard left >= 0, top >= 0, left + Self.side <= picture.width, top + Self.side <= picture.height else { return nil }
        return patch.pixels.withUnsafeBufferPointer { stored in
            var total = 0, then = stored.baseAddress!, here = picture.bytes + top * picture.rowBytes + left * picture.pixelStride
            let across = 2 &* picture.pixelStride
            for row in 0..<Self.side {
                let first = row & 1, count = (Self.side &- first &+ 1) / 2
                var spot = here + first &* picture.pixelStride
                for index in 0..<count {
                    let difference = Int(spot.pointee) &- Int(then[index])
                    total = total &+ difference &* difference
                    spot += across
                }
                if total >= limit { return total }
                here += picture.rowBytes
                then += count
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
    var pixelStride = 1  // bytes from one pixel to the next: 4 when reading one color out of blue, green, red and a spare

    // The brightness of a locked camera frame: a 420 frame's own brightness plane, or a red-green-blue frame's green.
    init?(frame: CVPixelBuffer) {
        if CVPixelBufferIsPlanar(frame) {
            guard let base = CVPixelBufferGetBaseAddressOfPlane(frame, 0) else { return nil }
            self.init(width: CVPixelBufferGetWidthOfPlane(frame, 0), height: CVPixelBufferGetHeightOfPlane(frame, 0),
                      rowBytes: CVPixelBufferGetBytesPerRowOfPlane(frame, 0), bytes: base.assumingMemoryBound(to: UInt8.self))
        } else {
            guard let base = CVPixelBufferGetBaseAddress(frame) else { return nil }
            self.init(width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame),
                      rowBytes: CVPixelBufferGetBytesPerRow(frame), bytes: base.assumingMemoryBound(to: UInt8.self) + 1, pixelStride: 4)
        }
    }

    init(width: Int, height: Int, rowBytes: Int, bytes: UnsafePointer<UInt8>, pixelStride: Int = 1) {
        self.width = width
        self.height = height
        self.rowBytes = rowBytes
        self.bytes = bytes
        self.pixelStride = pixelStride
    }
}
