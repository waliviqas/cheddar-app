import CoreVideo
import Foundation
import Testing
import simd
@testable import CVPipeline

@Suite("Grid inside the posts")
struct GridInsidePostsTests {
    // From the side, the closer post looks big, and the grid has to stop at its edge instead of covering it.
    // In: practice pictures taken 30 or more degrees off to the side. Right answer: no part of the grid more than a
    // quarter of the post's thickness past the inside edge of either post.
    @Test("from the side, the grid stops at the edge of both posts")
    func gridStopsAtPosts() throws {
        let reader = try TestModel.reader()
        let sideways = try PhoneSpotPhoto.all().filter { $0.angle >= 30 }
        #expect(sideways.count >= 3)
        for photo in sideways {
            let picture = try photo.picture()
            let dots = try #require(reader.dots(in: picture, cutOut: photo.cutOut))
            let corners = try #require(DotCorners.corners(from: dots, width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture)), "\(photo.name)")
            let truth = try #require(DotCorners.corners(photo.answerKey), "\(photo.name)")
            func edge(_ top: Vec2, _ bottom: Vec2, at y: Double) -> Double {
                top.x + (bottom.x - top.x) * (y - top.y) / (bottom.y - top.y)
            }
            let onPost = NetOutline(corners: corners).squares.joined().map { spot in
                max(edge(truth[0], truth[3], at: spot.y) - spot.x, spot.x - edge(truth[1], truth[2], at: spot.y))
            }
            // Pixels per inch from how tall the posts look, which doesn't shrink when the net is seen from the side.
            let perInch = (simd_distance(truth[0], truth[3]) + simd_distance(truth[1], truth[2])) / 2 / 48
            let most = (onPost.max() ?? .infinity) / perInch
            #expect(most <= photo.tubeDiameter / 4, "\(photo.name): the grid goes \(most) inches onto a post")
        }
    }
}
