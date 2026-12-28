import CoreML
import CVPipeline

/*
This file's only job is: find the net's 4 inside corners in a camera frame with no taps, using the dot model
(NetDots.mlpackage), or say the player has to tap them.

The net finder's corners box the net, the dot model puts its 100 dots along the frame inside that box, and the dots give
the corners. A second look boxes the corners the first look found, the box the tests check the model with.
*/
enum DotModelCorners {
    private static let reader = (try? NetDots(configuration: MLModelConfiguration())).map { NetDotsReader(model: $0.model) }

    // Loads the model before the first look needs it.
    static func load() {
        _ = reader
    }

    // Whether the whole net is in view, and its corners in video pixels and the taps' order once the dot model is sure.
    static func look(in frame: CVPixelBuffer) -> DotCorners.Look {
        guard let reader, var corners = ModelCorners.surest(in: frame) else { return .outOfView }
        let width = CVPixelBufferGetWidth(frame), height = CVPixelBufferGetHeight(frame)
        var look = DotCorners.Look.outOfView
        for _ in 0..<2 {
            let xs = corners.map(\.x), ys = corners.map(\.y)
            let box = NetCutOut(left: xs.min()!, top: ys.min()!, right: xs.max()!, bottom: ys.max()!)
            look = DotCorners.look(from: reader.dots(in: frame, cutOut: box), width: width, height: height)
            guard case .found(let found) = look else { return look }
            corners = found
        }
        return look
    }
}
