import Foundation
import Testing
import simd
@testable import CVPipeline

@Suite("NetCutOut")
struct NetCutOutTests {
    // If the app crops the net even slightly differently than practice did, every dot moves.
    // In: the 5 saved test photos and their net boxes. Right answer: the crops practice's recipe saved on the Mac.
    @Test("the app crops all 5 test photos the way practice did")
    func cropMatchesPractice() throws {
        let photos = try NetDotsPhoto.all()
        #expect(photos.count == 5)
        for photo in photos {
            let cutOut = NetCutOut(left: photo.left, top: photo.top, right: photo.right, bottom: photo.bottom)
            let crop = try #require(cutOut.cut(from: try photo.picture()))
            let gaps = colorGaps(crop, try photo.savedCutOut())
            // The Mac's tool places each sample to the nearest 32nd of a pixel, so the sharpest edges can be a few levels off.
            #expect(gaps.average < 0.5, "\(photo.situation): average gap \(gaps.average)")
            #expect(gaps.largest <= 6, "\(photo.situation): largest gap \(gaps.largest)")
        }
    }

    // In: each photo's net box. Right answer: the crop's middle and size the Mac worked out from the same box.
    @Test("the box sets the crop's middle and size the way practice did")
    func middleAndSize() throws {
        for photo in try NetDotsPhoto.all() {
            let cutOut = NetCutOut(left: photo.left, top: photo.top, right: photo.right, bottom: photo.bottom)
            #expect(isClose(cutOut.center, to: photo.center, within: 1e-9), "\(photo.situation)")
            #expect(abs(cutOut.scale - photo.scale) < 1e-12, "\(photo.situation)")
        }
    }

    // In: the dots the model placed in each crop. Right answer: where the Mac put them back on the photo.
    @Test("dots go back onto the photo where the Mac put them")
    func dotsGoBack() throws {
        for photo in try NetDotsPhoto.all() {
            let cutOut = NetCutOut(left: photo.left, top: photo.top, right: photo.right, bottom: photo.bottom)
            for (dot, mac) in zip(photo.dotsInCutOut, photo.dotsInPicture) {
                #expect(isClose(cutOut.pixel(of: dot), to: mac, within: 0.001), "\(photo.situation)")
            }
        }
    }
}

private func isClose(_ found: Vec2, to answer: Vec2, within tolerance: Double) -> Bool {
    simd_distance(found, answer) <= tolerance
}
