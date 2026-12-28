import CoreVideo
import Foundation
import Testing
import simd
@testable import CVPipeline

@Suite("Phone spot")
struct PhoneSpotTests {
    // The speed math needs to know where the phone is, and the app works that out from the net's corners.
    // In: practice pictures where we know exactly where the phone stood. Right answer: the phone's distance from the net,
    // which the speed scales with, to within 1 in 100, keeping a 60 mile per hour shot within about half a mile per hour.
    // The spot itself within 5 in 100: straight on from far away, 4 corners can't pin the phone's side-to-side spot as
    // tightly, but a phone put on the wrong side or at the wrong height would be far more off than that.
    @Test("the app works out where the phone stood in each practice picture")
    func phoneSpot() throws {
        let reader = try TestModel.reader()
        let photos = try PhoneSpotPhoto.all()
        #expect(photos.count == 5)
        for photo in photos {
            let picture = try photo.picture()
            let dots = try #require(reader.dots(in: picture, cutOut: photo.cutOut))
            let corners = try #require(DotCorners.corners(from: dots, width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture)), "\(photo.name)")
            let pose = try #require(CameraPose(corners: corners, lens: photo.lens), "\(photo.name)")
            let distance = simd_distance(photo.phone, Vec3(36, 0, 24))
            let off = simd_distance(pose.position, photo.phone)
            let found = simd_distance(pose.position, Vec3(36, 0, 24))
            #expect(abs(found - distance) <= distance / 100, "\(photo.name): \(found) inches from the net, really \(distance)")
            #expect(off <= distance * 5 / 100, "\(photo.name): the spot is \(off) inches off, \(off / distance * 100) in 100")
        }
    }
}
