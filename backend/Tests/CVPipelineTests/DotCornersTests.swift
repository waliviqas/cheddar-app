import CoreVideo
import Foundation
import Testing
import simd
@testable import CVPipeline

@Suite("DotCorners")
struct DotCornersTests {
    // The grid and the speed math both start from the net's 4 corners, so corners in the wrong spot skew everything.
    // In: 100 dots along a known net's inside edge, with rounded top corners. Right answer: where its straight edges meet.
    @Test("dots along a known net give its exact corners")
    func knownNet() throws {
        let truth = [Vec2(120, 80), Vec2(520, 110), Vec2(530, 400), Vec2(115, 380)]
        let found = try #require(DotCorners.corners(edgeDots(truth, bend: 14)))
        for (corner, answer) in zip(found, truth) {
            #expect(simd_distance(corner, answer) < 0.05, "\(corner) should be \(answer)")
        }
    }

    // In: the model's dots on every test picture where it sees the whole net. Right answer: the corners from the answer
    // key's dots, worked out the same way.
    @Test("the model's dots give the answer key's corners")
    func modelDotsGiveTrueCorners() throws {
        let reader = try TestModel.reader()
        var pictures = try NetDotsPhoto.all().filter { $0.shown.allSatisfy { $0 == 2 } }
            .map { (name: $0.situation, dots: $0.dotsInPicture, key: $0.answerKey) }
        for photo in try PhoneSpotPhoto.all() {
            let picture = try photo.picture()
            let dots = try #require(reader.dots(in: picture, cutOut: photo.cutOut))
            pictures.append((photo.name, dots.map(\.spot), photo.answerKey))
        }
        for picture in pictures {
            let found = try #require(DotCorners.corners(picture.dots), "\(picture.name)")
            let truth = try #require(DotCorners.corners(picture.key), "\(picture.name)")
            // Pixels per inch from how tall the posts look, which doesn't shrink when the net is seen from the side.
            let perInch = (simd_distance(truth[0], truth[3]) + simd_distance(truth[1], truth[2])) / 2 / 48
            for (corner, answer) in zip(found, truth) {
                let inches = simd_distance(corner, answer) / perInch
                // 1 in 100 of the net's 72-inch width, the same share the phone-spot test allows.
                #expect(inches <= 0.72, "\(picture.name): a corner is \(inches) inches off")
            }
        }
    }

    // A guessed outline gives wrong speeds, so when the model can't see the whole net the app asks for taps.
    // In: the cut-off net, the net with a player in front of it, and a box with no net in it. Right answer: ask for taps.
    @Test("a net the model can't fully see means asking for taps")
    func unsureMeansTaps() throws {
        let reader = try TestModel.reader()
        let photos = try NetDotsPhoto.all()
        for photo in photos where ["cut off", "player"].contains(photo.situation) {
            let picture = try photo.picture()
            let dots = try #require(reader.dots(in: picture, cutOut: photo.cutOut))
            #expect(DotCorners.corners(from: dots, width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture)) == nil, "\(photo.situation)")
        }
        let plain = try #require(photos.first { $0.situation == "plain" })
        let floor = NetCutOut(left: 790, top: 480, right: 955, bottom: 655)
        let picture = try plain.picture()
        let dots = try #require(reader.dots(in: picture, cutOut: floor))
        #expect(DotCorners.corners(from: dots, width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture)) == nil, "a box on the floor beside the net")
    }

    // In: dots along a known net, some made unsure. Right answer: corners while 95 or more are sure, the post bottoms
    // among them and all on the picture; taps otherwise.
    @Test("the line between using the dots and asking for taps")
    func sureEnoughLine() {
        let spots = edgeDots([Vec2(120, 80), Vec2(520, 110), Vec2(530, 400), Vec2(115, 380)], bend: 14)
        func dots(unsure: Set<Int>, moved: [Int: Vec2] = [:]) -> [NetDot] {
            spots.enumerated().map { NetDot(spot: moved[$0.offset] ?? $0.element, sureness: unsure.contains($0.offset) ? 0.8 : 1.1) }
        }
        #expect(DotCorners.corners(from: dots(unsure: Set(40..<45)), width: 640, height: 480) != nil)
        #expect(DotCorners.corners(from: dots(unsure: Set(40..<46)), width: 640, height: 480) == nil)
        #expect(DotCorners.corners(from: dots(unsure: [0]), width: 640, height: 480) == nil)
        #expect(DotCorners.corners(from: dots(unsure: [99]), width: 640, height: 480) == nil)
        #expect(DotCorners.corners(from: dots(unsure: [], moved: [50: Vec2(300, -2)]), width: 640, height: 480) == nil)
    }

    // In: every test picture where the model sees the whole net. Right answer: corners, with no tapping.
    @Test("a net the model sees whole needs no taps")
    func sureMeansNoTaps() throws {
        let reader = try TestModel.reader()
        for photo in try NetDotsPhoto.all() where !["cut off", "player"].contains(photo.situation) {
            let picture = try photo.picture()
            let dots = try #require(reader.dots(in: picture, cutOut: photo.cutOut))
            #expect(DotCorners.corners(from: dots, width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture)) != nil, "\(photo.situation)")
        }
        for photo in try PhoneSpotPhoto.all() {
            let picture = try photo.picture()
            let dots = try #require(reader.dots(in: picture, cutOut: photo.cutOut))
            #expect(DotCorners.corners(from: dots, width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture)) != nil, "\(photo.name)")
        }
    }
}

// 100 dots spaced evenly along a net's inside edge, the way the model places them: up the left post from the ground,
// around a rounded top corner, across the crossbar, around the other corner and down the right post.
private func edgeDots(_ corners: [Vec2], bend: Double) -> [Vec2] {
    let (topLeft, topRight, bottomRight, bottomLeft) = (corners[0], corners[1], corners[2], corners[3])
    func toward(_ from: Vec2, _ to: Vec2) -> Vec2 { from + simd_normalize(to - from) * bend }
    func curve(_ start: Vec2, _ corner: Vec2, _ end: Vec2) -> [Vec2] {
        (0...40).map { i in
            let t = Double(i) / 40
            return start * (1 - t) * (1 - t) + corner * 2 * t * (1 - t) + end * t * t
        }
    }
    let path = [bottomLeft] + curve(toward(topLeft, bottomLeft), topLeft, toward(topLeft, topRight))
        + curve(toward(topRight, topLeft), topRight, toward(topRight, bottomRight)) + [bottomRight]
    var run = [0.0]
    for i in 1..<path.count { run.append(run[i - 1] + simd_distance(path[i], path[i - 1])) }
    return (0..<100).map { k in
        let target = run[run.count - 1] * Double(k) / 99
        var i = 1
        while i < path.count - 1 && run[i] < target { i += 1 }
        let t = (target - run[i - 1]) / max(run[i] - run[i - 1], 1e-12)
        return path[i - 1] + (path[i] - path[i - 1]) * t
    }
}
