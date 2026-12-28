import CoreVideo
import Foundation
@testable import CVPipeline

// Practice pictures of full-size nets standing straight, seen whole from a spread of side angles, each with exactly where
// the phone stood. Rebuilt from the scenes that drew them, so the phone's spot and lens are exact.
struct PhoneSpotPhoto {
    let name: String
    let angle: Double  // degrees off straight in front of the net
    let left: Double, top: Double, right: Double, bottom: Double  // box around the net's 4 front corners
    let trueCorners: [Vec2]
    let phone: Vec3  // inches: across from the left post's inside, out toward the shooter, up from the ground
    let lens: Lens
    let answerKey: [Vec2]
    let tubeDiameter: Double  // inches

    static func all() throws -> [PhoneSpotPhoto] {
        let url = try netDotsFolder().appendingPathComponent("phone-spots/answers.json")
        let file = try JSONDecoder().decode(AnswerSheet.self, from: Data(contentsOf: url))
        return file.tests.map { t in
            PhoneSpotPhoto(
                name: String(t.picture.dropLast(4)), angle: t.camera.angleDegrees,
                left: t.box[0], top: t.box[1], right: t.box[2], bottom: t.box[3],
                trueCorners: t.true_corners.map { Vec2($0[0], $0[1]) },
                phone: Vec3(t.phone_inches[0], t.phone_inches[1], t.phone_inches[2]),
                lens: Lens(zoom: t.lens.zoom, centerX: t.lens.centerX, centerY: t.lens.centerY),
                answerKey: t.answer_key.map { Vec2($0[0], $0[1]) }, tubeDiameter: t.tube_diameter)
        }
    }

    func picture() throws -> CVPixelBuffer {
        try loadBGRA(netDotsFolder().appendingPathComponent("phone-spots/\(name).png"))
    }

    var cutOut: NetCutOut { NetCutOut(left: left, top: top, right: right, bottom: bottom) }

    private struct AnswerSheet: Decodable {
        let tests: [Entry]
        struct Entry: Decodable {
            let picture: String
            let box: [Double], true_corners: [[Double]], phone_inches: [Double], answer_key: [[Double]]
            let tube_diameter: Double
            let lens: LensEntry, camera: CameraEntry
        }
        struct LensEntry: Decodable { let zoom: Double, centerX: Double, centerY: Double }
        struct CameraEntry: Decodable { let angleDegrees: Double }
    }
}
