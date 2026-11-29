import Foundation
import Testing
@testable import CVPipeline

// One at a time, so the timing test has the machine to itself while this suite runs.
@Suite("NetTracker", .serialized)
struct NetTrackerTests {
    // Starting from your corners

    @Test("with nothing moving, the corners stay exactly yours, even beside a net drawn 5 pixels over")
    func startsFromYourCorners() {
        var scene = Scene(net: Vec2(5, 0))
        let found = scene.run(pictures: 480) { _, _ in }

        #expect(found.allSatisfy { isNear($0, start, within: 0.25) })
    }

    // Following the camera

    @Test("a tripod sagging 4 pixels over 10 seconds is followed within a quarter pixel")
    func slowSag() {
        var scene = Scene()
        let found = scene.run(pictures: 2_400) { scene, picture in scene.camera = Vec2(0, 4 * Double(picture) / 2_400) }

        #expect(found.enumerated().allSatisfy { picture, corners in
            isNear(corners, moved(0, 4 * Double(picture) / 2_400), within: 0.25)
        })
    }

    @Test("a 10-pixel bump is followed within 8 pictures")
    func bump() {
        var scene = Scene()
        let found = scene.run(pictures: 960) { scene, picture in scene.camera = Vec2(0, picture >= 720 ? 10 : 0) }

        #expect(found[..<720].allSatisfy { isNear($0, start, within: 0.25) })
        #expect(found[728...].allSatisfy { isNear($0, moved(0, 10), within: 0.5) })
    }

    @Test("the corners stay glued to the net when the net itself shakes or slides")
    func netMoves() {
        var scene = Scene(), shakeAt: [Int: Double] = [:], slideAt: [Int: Double] = [:]
        let shaking = scene.run(pictures: 360) { scene, picture in
            let seconds = Double(picture - 240) / 240
            scene.net = Vec2(picture >= 240 ? 6 * sin(2 * .pi * 8 * seconds) : 0, 0)
            shakeAt[picture] = scene.net.x
        }
        var sliding = Scene()
        let slid = sliding.run(pictures: 420) { scene, picture in
            scene.net = Vec2(20 * min(max(Double(picture - 240) / 60, 0), 1), 0)
            slideAt[picture] = scene.net.x
        }

        #expect(checks(360).allSatisfy { isNear(shaking[$0], moved(shakeAt[$0]!, 0), within: 1) })
        #expect(checks(420).allSatisfy { isNear(slid[$0], moved(slideAt[$0]!, 0), within: 1) })
    }

    @Test("someone walking in front doesn't move the corners")
    func walkerInFront() {
        var scene = Scene()
        let found = scene.run(pictures: 480) { scene, picture in
            let left = -300 + 2_220 * Double(picture) / 480
            scene.blocker = left...(left + 300)
        }

        #expect(found.allSatisfy { isNear($0, start, within: 0.25) })
    }

    // Holding when lost

    @Test("after half a second of black, the corners hold, then follow the net 3 pixels lower")
    func blackThenBack() {
        var scene = Scene()
        let found = scene.run(pictures: 960) { scene, picture in
            scene.black = (720..<840).contains(picture)
            scene.camera = Vec2(0, picture >= 840 ? 3 : 0)
        }

        #expect(found[720..<840].allSatisfy { isNear($0, start, within: 0.25) })
        #expect(found[848...].allSatisfy { isNear($0, moved(0, 3), within: 0.25) })
    }

    @Test("with a plain wall, the corners hold while someone stands in front of the net")
    func plainWallBlocked() {
        var scene = Scene(plainWall: true)
        let found = scene.run(pictures: 480) { scene, picture in
            scene.blocker = (240..<360).contains(picture) ? 750...1150 : nil
        }

        #expect(found.allSatisfy { isNear($0, start, within: 0.25) })
    }

    @Test("in a dark garage the tracker never makes up a move")
    func darkGarage() {
        let found = darkGarageRun(pictures: 480, shiftAt: 240, by: 3)

        #expect(found.enumerated().allSatisfy { picture, corners in
            isNear(corners, start, within: 0.5) || (picture >= 240 && isNear(corners, moved(0, 3), within: 0.5))
        })
    }

    // Handing out corners

    @Test("4 real corners come out for every picture, from the very first")
    func cornersEveryPicture() {
        var scene = Scene()
        let found = scene.run(pictures: 2_400) { scene, picture in scene.camera = Vec2(0, 4 * Double(picture) / 2_400) }

        #expect(found.count == 2_400)
        #expect(found.allSatisfy { $0.count == 4 && $0.allSatisfy { $0.x.isFinite && $0.y.isFinite } })
    }

    // Keeping up

    // 2,400 pictures, timed as 5 runs of 480 at high priority, keeping the cleanest run, and counting only the time the
    // tracker itself works: the other tests running at the same time would otherwise slow the count, not the tracker.
    @Test("following the net takes under half a millisecond a picture on average, and under 2 at worst")
    func keepsUp() {
        pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0)
        var scene = Scene()
        scene.render()
        var average = Double.infinity, slowest = Double.infinity
        scene.pixels.withUnsafeBufferPointer { bytes in
            let plane = Plane(width: width, height: height, rowBytes: width, bytes: bytes.baseAddress!)
            for _ in 0..<5 {
                var tracker = NetTracker(start: plane, corners: start), times: [Double] = []
                for _ in 0..<480 {
                    let began = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                    _ = tracker.step(plane)
                    times.append(Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - began) / 1_000_000)
                }
                average = min(average, times.reduce(0, +) / Double(times.count))
                slowest = min(slowest, times.max()!)
            }
        }

        #expect(average < 0.5, "\(average) milliseconds on average")
        #expect(slowest < 2, "\(slowest) milliseconds at worst")
    }
}

private let width = 1920, height = 1080
// The opening's inside corners: 300 × 200 pixels, with a 12-pixel frame around the top and sides.
private let start = [Vec2(800, 300), Vec2(1100, 300), Vec2(1100, 500), Vec2(800, 500)]

private func moved(_ x: Double, _ y: Double) -> [Vec2] {
    start.map { $0 + Vec2(x, y) }
}

private func isNear(_ found: [Vec2], _ answer: [Vec2], within tolerance: Double) -> Bool {
    found.count == 4 && zip(found, answer).allSatisfy { abs($0.x - $1.x) <= tolerance && abs($0.y - $1.y) <= tolerance }
}

private func checks(_ pictures: Int) -> [Int] {
    Array(stride(from: 0, to: pictures, by: NetTracker.checkEvery))
}

// A made-up recording: a gray background with 60 dark squares, the net's dark frame, and whatever moves in front. Shapes
// are drawn with their exact share of each pixel, so a part-pixel move shows up in the picture.
private struct Scene {
    var camera = Vec2(0, 0), net = Vec2(0, 0), blocker: ClosedRange<Double>?, black = false
    let plainWall: Bool
    private(set) var pixels = [UInt8](repeating: 0, count: width * height)
    private let squares: [(box: (x: ClosedRange<Double>, y: ClosedRange<Double>), shade: Double)]

    init(net: Vec2 = Vec2(0, 0), plainWall: Bool = false) {
        self.net = net
        self.plainWall = plainWall
        var seed: UInt64 = 1, squares: [(box: (x: ClosedRange<Double>, y: ClosedRange<Double>), shade: Double)] = []
        func next(_ range: ClosedRange<Int>) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return range.lowerBound + Int((seed >> 33) % UInt64(range.count))
        }
        while !plainWall && squares.count < 60 {
            let size = Double(next(12...40)), x = Double(next(0...1880)), y = Double(next(0...1040))
            let nearNet = x + size > 788 - 40 && x < 1112 + 40 && y + size > 288 - 40 && y < 500 + 40
            if !nearNet { squares.append(((x...(x + size), y...(y + size)), Double(next(20...90)))) }
        }
        self.squares = squares
    }

    mutating func render() {
        pixels.withUnsafeMutableBufferPointer { $0.update(repeating: black ? 0 : 170) }
        guard !black else { return }
        for square in squares {
            paint(x: square.box.x, y: square.box.y, shade: square.shade, shift: camera)
        }
        let netShift = camera + net
        paint(x: 788...1112, y: 288...300, shade: 60, shift: netShift)
        paint(x: 788...800, y: 300...500, shade: 60, shift: netShift)
        paint(x: 1100...1112, y: 300...500, shade: 60, shift: netShift)
        if let blocker { paint(x: blocker, y: 0...Double(height), shade: 20, shift: Vec2(0, 0)) }
    }

    // Each pixel covers its middle ± half a pixel, so a shape covering part of it mixes in by that share.
    private mutating func paint(x: ClosedRange<Double>, y: ClosedRange<Double>, shade: Double, shift: Vec2) {
        let left = x.lowerBound + shift.x, right = x.upperBound + shift.x, top = y.lowerBound + shift.y, bottom = y.upperBound + shift.y
        let columns = max(0, Int(left.rounded(.down)))...min(width - 1, Int(right.rounded(.up)))
        let rows = max(0, Int(top.rounded(.down)))...min(height - 1, Int(bottom.rounded(.up)))
        guard columns.lowerBound <= columns.upperBound, rows.lowerBound <= rows.upperBound else { return }
        for row in rows {
            let down = max(0, min(bottom, Double(row) + 0.5) - max(top, Double(row) - 0.5))
            guard down > 0 else { continue }
            for column in columns {
                let across = max(0, min(right, Double(column) + 0.5) - max(left, Double(column) - 0.5))
                let share = across * down, at = row * width + column
                guard share > 0 else { continue }
                pixels[at] = UInt8((Double(pixels[at]) * (1 - share) + shade * share).rounded())
            }
        }
    }

    // What's drawn, so a picture that hasn't changed isn't drawn again.
    private var state: [Double] {
        [camera.x, camera.y, net.x, net.y, blocker?.lowerBound ?? -1e9, blocker?.upperBound ?? -1e9, black ? 1 : 0]
    }

    // Plays the recording through a tracker started on its first picture, and keeps the corners from every picture.
    mutating func run(pictures: Int, change: (inout Scene, Int) -> Void) -> [[Vec2]] {
        change(&self, 0)
        render()
        var tracker = pixels.withUnsafeBufferPointer {
            NetTracker(start: Plane(width: width, height: height, rowBytes: width, bytes: $0.baseAddress!), corners: start)
        }
        var found: [[Vec2]] = [], drawn = state
        for picture in 0..<pictures {
            change(&self, picture)
            if state != drawn {
                render()
                drawn = state
            }
            found.append(pixels.withUnsafeBufferPointer {
                tracker.step(Plane(width: width, height: height, rowBytes: width, bytes: $0.baseAddress!))
            })
        }
        return found
    }
}

// A dark garage: brightness 25, with the net only 6 brighter, and ±3 of grain. The camera shifts by whole
// pixels, so one grainy picture, a little bigger than the screen, is looked at from a shifted spot.
private func darkGarageRun(pictures: Int, shiftAt: Int, by step: Int) -> [[Vec2]] {
    let pad = 8, wide = width + 2 * pad, tall = height + 2 * pad
    var seed: UInt64 = 7, grainy = [UInt8](repeating: 25, count: wide * tall)
    for y in 0..<tall {
        for x in 0..<wide {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let onNet = ((788 + pad)..<(1112 + pad)).contains(x) && ((288 + pad)..<(300 + pad)).contains(y)
                || (((788 + pad)..<(800 + pad)).contains(x) || ((1100 + pad)..<(1112 + pad)).contains(x)) && ((300 + pad)..<(500 + pad)).contains(y)
            grainy[y * wide + x] = UInt8(25 + (onNet ? 6 : 0) + Int((seed >> 33) % 7) - 3)
        }
    }
    return grainy.withUnsafeBufferPointer { bytes in
        func plane(shift: Int) -> Plane {
            Plane(width: width, height: height, rowBytes: wide, bytes: bytes.baseAddress! + (pad - shift) * wide + pad)
        }
        var tracker = NetTracker(start: plane(shift: 0), corners: start)
        return (0..<pictures).map { tracker.step(plane(shift: $0 >= shiftAt ? step : 0)) }
    }
}
