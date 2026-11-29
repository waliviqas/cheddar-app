import Foundation
import Testing
@testable import CVPipeline

@Suite("NetOutline")
struct NetOutlineTests {
    // Tracing the rounded corners

    @Test("a square net gets sharp top corners, right on the corners")
    func squareNetStaysSquare() {
        let outline = NetOutline.fit(corners: corners, picture: netPicture(bend: 0))

        #expect(outline.leftBend == 0 && outline.rightBend == 0)
        #expect(outline.leftBendPoints == [corners[0]])
        #expect(outline.rightBendPoints == [corners[1]])
    }

    @Test("3-inch rounded top corners are measured and followed within a pixel")
    func roundedCornersFollowed() {
        let outline = NetOutline.fit(corners: corners, picture: netPicture(bend: 3))

        #expect(abs(outline.leftBend - 3) <= 0.2 && abs(outline.rightBend - 3) <= 0.2)
        #expect(outline.leftBendPoints.allSatisfy { abs(distance($0, Vec2(126.5, 126.5)) - 15) <= 1 })
        #expect(outline.rightBendPoints.allSatisfy { abs(distance($0, Vec2(456.5, 126.5)) - 15) <= 1 })
    }

    @Test("where the posts meet the ground the corners stay square, even with rounded feet")
    func bottomCornersStaySquare() {
        let outline = NetOutline.fit(corners: corners, picture: netPicture(bend: 3, roundedFeet: true))

        #expect(outline.points.first == corners[3] && outline.points.last == corners[2])
        #expect(outline.leftBendPoints.first.map { abs($0.x - 111.5) <= 1e-9 && abs($0.y - 126.5) <= 1 } == true)
        #expect(outline.rightBendPoints.last.map { abs($0.x - 471.5) <= 1e-9 && abs($0.y - 126.5) <= 1 } == true)
    }

    @Test("a frame the same color as the floor gets today's straight outline through the corners")
    func frameLikeTheFloor() {
        let outline = NetOutline.fit(corners: corners, picture: netPicture(bend: 3, frame: floorGray))

        #expect(outline.points == [corners[3], corners[0], corners[1], corners[2]])
    }

    @Test("seen from the side, each curve starts on its post's line and ends on the crossbar's line")
    func curvesStayOnTheFrame() {
        let slanted = [Vec2(100, 100), Vec2(500, 120), Vec2(480, 400), Vec2(110, 380)]
        let outline = NetOutline(corners: slanted, leftBend: 3, rightBend: 3)

        #expect(distance(outline.leftBendPoints.first!, toLine: slanted[0], slanted[3]) <= 1e-9)
        #expect(distance(outline.leftBendPoints.last!, toLine: slanted[0], slanted[1]) <= 1e-9)
        #expect(distance(outline.rightBendPoints.first!, toLine: slanted[0], slanted[1]) <= 1e-9)
        #expect(distance(outline.rightBendPoints.last!, toLine: slanted[1], slanted[2]) <= 1e-9)
    }

    // Cutting the grid squares

    @Test("the top corner squares follow the 3-inch curve exactly")
    func cornerSquaresCut() {
        let squares = NetOutline(corners: corners, leftBend: 3, rightBend: 3).squares

        #expect(isCut(squares[0], straight: [Vec2(111.5, 191.5), Vec2(111.5, 126.5), Vec2(126.5, 111.5), Vec2(231.5, 111.5),
                                             Vec2(231.5, 191.5)], curveMiddle: Vec2(126.5, 126.5)))
        #expect(isCut(squares[2], straight: [Vec2(351.5, 111.5), Vec2(456.5, 111.5), Vec2(471.5, 126.5), Vec2(471.5, 191.5),
                                             Vec2(351.5, 191.5)], curveMiddle: Vec2(456.5, 126.5)))
    }

    @Test("the other 7 squares stay plain")
    func otherSquaresPlain() {
        let squares = NetOutline(corners: corners, leftBend: 3, rightBend: 3).squares

        #expect(sameSpots(squares[1], [Vec2(231.5, 111.5), Vec2(351.5, 111.5), Vec2(351.5, 191.5), Vec2(231.5, 191.5)]))
        #expect(sameSpots(squares[6], [Vec2(111.5, 271.5), Vec2(231.5, 271.5), Vec2(231.5, 351.5), Vec2(111.5, 351.5)]))
    }

    @Test("with no curve, the top-left square is today's square")
    func noCurveIsToday() {
        let squares = NetOutline(corners: corners, leftBend: 0, rightBend: 0).squares

        #expect(sameSpots(squares[0], [Vec2(111.5, 111.5), Vec2(231.5, 111.5), Vec2(231.5, 191.5), Vec2(111.5, 191.5)]))
    }

    @Test("a 20-inch curve moves the start of the line 16 inches down to 113.520 pixels")
    func hugeCurveClipsGridLine() {
        let topLeft = NetOutline(corners: corners, leftBend: 20, rightBend: 20).squares[0]
        let onLine = topLeft.filter { abs($0.y - 191.5) <= 1e-9 }.map(\.x)

        #expect(abs((onLine.min() ?? 0) - (211.5 - 9600.0.squareRoot())) <= 0.001)
    }
}

// The opening is 360 × 240 pixels: 72 × 48 inches at 5 pixels an inch.
private let corners = [Vec2(111.5, 111.5), Vec2(471.5, 111.5), Vec2(471.5, 351.5), Vec2(111.5, 351.5)]
private let frameRed = (180, 40, 40), floorGray = (200, 200, 200)

private func netPicture(bend: Double, frame: (Int, Int, Int) = frameRed, roundedFeet: Bool = false) -> Picture {
    let radius = 5 * bend, width = 640, height = 480
    var rgb = [UInt8](repeating: 0, count: width * height * 3)
    for y in 0..<height {
        for x in 0..<width {
            let spot = Vec2(Double(x), Double(y))
            let inPosts = (100...351).contains(y) && ((100...111).contains(x) || (472...483).contains(x))
            let inBar = (100...111).contains(y) && (100...483).contains(x)
            var isFrame = inPosts || inBar
            for (middle, onLeft) in [(Vec2(111.5 + radius, 111.5 + radius), true), (Vec2(471.5 - radius, 111.5 + radius), false)]
            where radius > 0 {
                let cornerSide = onLeft ? spot.x > 111.5 && spot.x < middle.x : spot.x < 471.5 && spot.x > middle.x
                if cornerSide && spot.y > 111.5 && spot.y < middle.y && distance(spot, middle) > radius { isFrame = true }
            }
            if roundedFeet {
                for (middle, onLeft) in [(Vec2(126.5, 336.5), true), (Vec2(456.5, 336.5), false)] {
                    let cornerSide = onLeft ? spot.x > 111.5 && spot.x < middle.x : spot.x < 471.5 && spot.x > middle.x
                    if cornerSide && spot.y > middle.y && spot.y < 351.5 && distance(spot, middle) > 15 { isFrame = true }
                }
            }
            let color = isFrame ? frame : floorGray, at = (y * width + x) * 3
            rgb[at] = UInt8(color.0)
            rgb[at + 1] = UInt8(color.1)
            rgb[at + 2] = UInt8(color.2)
        }
    }
    return Picture(width: width, height: height, rgb: rgb)
}

private func distance(_ a: Vec2, _ b: Vec2) -> Double {
    hypot(a.x - b.x, a.y - b.y)
}

private func distance(_ spot: Vec2, toLine a: Vec2, _ b: Vec2) -> Double {
    abs((b.x - a.x) * (spot.y - a.y) - (b.y - a.y) * (spot.x - a.x)) / distance(a, b)
}

private func sameSpots(_ found: [Vec2], _ answer: [Vec2]) -> Bool {
    found.count == answer.count && answer.allSatisfy { spot in found.contains { distance($0, spot) <= 1e-9 } }
}

// Every straight spot is there, and every other spot sits on the curve, 15 pixels from its middle, in the corner.
private func isCut(_ square: [Vec2], straight: [Vec2], curveMiddle: Vec2) -> Bool {
    let curve = square.filter { spot in !straight.contains { distance($0, spot) <= 1e-9 } }
    return straight.allSatisfy { spot in square.contains { distance($0, spot) <= 1e-9 } } && !curve.isEmpty
        && curve.allSatisfy { abs(distance($0, curveMiddle) - 15) <= 1e-6 && abs($0.y - 111.5) < 15 }
}
