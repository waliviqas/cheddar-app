import CoreVideo
import Foundation
import simd

/*
This file's only job is: cut the net out of a camera picture the way the dot model practiced, and put its dots back.

The model only ever saw 384 × 288 cut-outs made one way: a box around the net grown by a quarter, made 4 by 3, each
cut-out pixel blending the 4 nearest camera pixels, black past the picture's edge. Any other cut moves every dot.
Pixel centers sit at whole numbers, the same as practice.
*/
public struct NetCutOut: Equatable, Sendable {
    public static let width = 384, height = 288
    public let center: Vec2
    public let scale: Double  // camera pixels per cut-out pixel

    // The box is in camera pixels, around the net's front corners.
    public init(left: Double, top: Double, right: Double, bottom: Double) {
        center = Vec2((left + right) / 2, (top + bottom) / 2)
        var w = (right - left) * 1.25, h = (bottom - top) * 1.25
        if w > h * 384 / 288 { h = w * 288 / 384 } else { w = h * 384 / 288 }
        scale = w / 384
    }

    public func pixel(of dot: Vec2) -> Vec2 {
        center + (dot - Vec2(192, 144)) * scale
    }

    // Takes a 32BGRA picture or the live camera's 420 one and gives a 32BGRA cut-out, or nil for any other kind of picture.
    public func cut(from picture: CVPixelBuffer) -> CVPixelBuffer? {
        let format = CVPixelBufferGetPixelFormatType(picture), fullRange = format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        let camera = fullRange || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        guard camera || format == kCVPixelFormatType_32BGRA else { return nil }
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, Self.width, Self.height, kCVPixelFormatType_32BGRA, nil, &made)
        guard let cut = made else { return nil }
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        CVPixelBufferLockBaseAddress(cut, [])
        defer {
            CVPixelBufferUnlockBaseAddress(cut, [])
            CVPixelBufferUnlockBaseAddress(picture, .readOnly)
        }
        // The camera's 420 keeps brightness for every pixel in one plane and a color pair for each 2×2 block in another.
        guard let from = (camera ? CVPixelBufferGetBaseAddressOfPlane(picture, 0) : CVPixelBufferGetBaseAddress(picture))?
                .assumingMemoryBound(to: UInt8.self),
              let to = CVPixelBufferGetBaseAddress(cut)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let pairs = camera ? CVPixelBufferGetBaseAddressOfPlane(picture, 1)?.assumingMemoryBound(to: UInt8.self) : nil
        let width = CVPixelBufferGetWidth(picture), height = CVPixelBufferGetHeight(picture), toRow = CVPixelBufferGetBytesPerRow(cut)
        let fromRow = camera ? CVPixelBufferGetBytesPerRowOfPlane(picture, 0) : CVPixelBufferGetBytesPerRow(picture)
        let pairRow = camera ? CVPixelBufferGetBytesPerRowOfPlane(picture, 1) : 0

        // One camera pixel's blue, green and red, or black past the picture's edge.
        func color(_ x: Int, _ y: Int) -> SIMD3<Double> {
            guard x >= 0, x < width, y >= 0, y < height else { return .zero }
            if let pairs {
                let pair = pairs + (y / 2) * pairRow + x / 2 * 2
                let c = Picture.rgb(y: from[y * fromRow + x], cb: pair[0], cr: pair[1], fullRange: fullRange)
                return SIMD3(Double(c.blue), Double(c.green), Double(c.red))
            }
            let p = from + y * fromRow + x * 4
            return SIMD3(Double(p[0]), Double(p[1]), Double(p[2]))
        }
        for v in 0..<Self.height {
            let y = center.y + (Double(v) - 144) * scale
            let y0 = Int(y.rounded(.down)), fy = y - Double(y0)
            for u in 0..<Self.width {
                let x = center.x + (Double(u) - 192) * scale
                let x0 = Int(x.rounded(.down)), fx = x - Double(x0)
                let top = color(x0, y0) * (1 - fx) + color(x0 + 1, y0) * fx
                let bottom = color(x0, y0 + 1) * (1 - fx) + color(x0 + 1, y0 + 1) * fx
                let blend = (top * (1 - fy) + bottom * fy).rounded(.toNearestOrAwayFromZero)
                let q = to + v * toRow + u * 4
                q[0] = UInt8(min(max(blend.x, 0), 255))
                q[1] = UInt8(min(max(blend.y, 0), 255))
                q[2] = UInt8(min(max(blend.z, 0), 255))
                q[3] = 255
            }
        }
        return cut
    }
}
