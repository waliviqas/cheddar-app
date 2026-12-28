import Foundation
import simd

/*
This file's only job is: turn the dot model's 100 dots into the net's 4 inside corners, or say the model isn't sure
enough, which means asking the player to tap the corners.

A straight line goes through each post's dots and through the crossbar's. The top corners are where those lines meet,
the same as when taps are snapped, and each bottom corner is where its post's dots reach the ground. Dots on the rounded
top corners sit off the straight lines, so the fit leaves them out.
*/
public enum DotCorners {
    // The model is sure enough of the net when at least 95 of its 100 dots are this sure, the 3 at the bottom of each post
    // among them, and every dot is on the picture. On the 500 final-test pictures that used the dots for 396 of the 406
    // nets seen whole and asked for taps on 46 of the 47 cut off. A box with no net in it has no dot this sure.
    public static let sureEnough = 0.9

    // What one look at the camera found. The models decide: nil dots means the net finder didn't find all 4 corners, and a
    // dot past the picture's edge, or one the model gives the low sureness of a dot off the picture, means part of the net
    // is cut off.
    public enum Look: Equatable, Sendable {
        case outOfView
        case unsure
        case found([Vec2])
    }

    public static let offPicture = 0.6  // seen dots come out about 1.1, hidden ones 0.86, ones off the picture 0.41

    public static func look(from dots: [NetDot]?, width: Int, height: Int) -> Look {
        guard let dots, dots.count == 100 else { return .outOfView }
        let inside = dots.allSatisfy { (0...Double(width)) ~= $0.spot.x && (0...Double(height)) ~= $0.spot.y && $0.sureness >= offPicture }
        guard inside else { return .outOfView }
        return corners(from: dots, width: width, height: height).map(Look.found) ?? .unsure
    }

    // Top-left, top-right, bottom-right, bottom-left, the taps' order. nil means ask for taps.
    public static func corners(from dots: [NetDot], width: Int, height: Int) -> [Vec2]? {
        guard dots.count == 100, dots.filter({ $0.sureness >= sureEnough }).count >= 95,
              (dots.prefix(3) + dots.suffix(3)).allSatisfy({ $0.sureness >= sureEnough }),
              dots.allSatisfy({ (0...Double(width)) ~= $0.spot.x && (0...Double(height)) ~= $0.spot.y }) else { return nil }
        return corners(dots.map(\.spot))
    }

    static func corners(_ spots: [Vec2]) -> [Vec2]? {
        guard spots.count >= 12 else { return nil }
        let steps = zip(spots.dropFirst(), spots).map { $0 - $1 }
        // The left post ends at the first step that stops going up; the right post starts after the last step that isn't
        // going down. The crossbar is in between.
        guard let leftEnd = steps.firstIndex(where: { -$0.y < abs($0.x) }),
              let lastAcross = steps.lastIndex(where: { $0.y < abs($0.x) }), leftEnd <= lastAcross else { return nil }
        let rightStart = lastAcross + 1
        guard let left = NetCorners.robustLine(spots[...leftEnd].map { (t: $0.y, v: $0.x) }, minimum: 4),
              let right = NetCorners.robustLine(spots[rightStart...].map { (t: $0.y, v: $0.x) }, minimum: 4),
              let bar = NetCorners.robustLine(spots[leftEnd...rightStart].map { (t: $0.x, v: $0.y) }, minimum: 4)
        else { return nil }
        let first = spots[spots.startIndex], last = spots[spots.endIndex - 1]
        return [NetCorners.meet(post: left, bar: bar), NetCorners.meet(post: right, bar: bar),
                Vec2(right.at(last.y), last.y), Vec2(left.at(first.y), first.y)]
    }
}
