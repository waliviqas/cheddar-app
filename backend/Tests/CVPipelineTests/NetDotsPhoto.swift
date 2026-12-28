import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
@testable import CVPipeline

// The 5 test photos saved from practice on the Mac, each with its net box and what the Mac got from the dot model.
struct NetDotsPhoto {
    let name: String
    let situation: String
    let left: Double, top: Double, right: Double, bottom: Double
    let center: Vec2
    let scale: Double
    let dotsInCutOut: [Vec2]
    let dotsInPicture: [Vec2]
    let sureness: [Double]
    let answerKey: [Vec2]
    let shown: [Int]  // 2 seen, 1 hidden behind something, 0 off the picture

    static func all() throws -> [NetDotsPhoto] {
        let url = try folder().appendingPathComponent("answers.json")
        let file = try JSONDecoder().decode(AnswerSheet.self, from: Data(contentsOf: url))
        return file.tests.map { t in
            NetDotsPhoto(
                name: String(t.picture.dropLast(4)), situation: t.situation,
                left: t.box[0], top: t.box[1], right: t.box[2], bottom: t.box[3],
                center: Vec2(t.center[0], t.center[1]), scale: t.pixels_per_cutout_pixel,
                dotsInCutOut: t.dots_in_cutout.map { Vec2($0[0], $0[1]) },
                dotsInPicture: t.dots_in_picture.map { Vec2($0[0], $0[1]) },
                sureness: t.sureness,
                answerKey: t.answer_key.map { Vec2($0[0], $0[1]) },
                shown: t.answer_key.map { Int($0[2]) })
        }
    }

    func picture() throws -> CVPixelBuffer { try Self.bgra(name + ".png") }
    func savedCutOut() throws -> CVPixelBuffer { try Self.bgra(name + "-cutout.png") }

    private static func folder() throws -> URL { try netDotsFolder() }
    private static func bgra(_ file: String) throws -> CVPixelBuffer { try loadBGRA(folder().appendingPathComponent(file)) }

    private struct AnswerSheet: Decodable {
        let tests: [Entry]
        struct Entry: Decodable {
            let picture: String, situation: String
            let box: [Double], center: [Double], pixels_per_cutout_pixel: Double
            let dots_in_cutout: [[Double]], dots_in_picture: [[Double]], sureness: [Double], answer_key: [[Double]]
        }
    }
}

func netDotsFolder() throws -> URL {
    guard let url = Bundle.module.url(forResource: "net-dots", withExtension: nil, subdirectory: "Resources") else {
        throw CocoaError(.fileNoSuchFile)
    }
    return url
}

// Copies a PNG's own bytes, with no color changes, into the 32BGRA layout camera frames use.
func loadBGRA(_ url: URL) throws -> CVPixelBuffer {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          image.bitsPerComponent == 8, image.bitmapInfo.intersection(.byteOrderMask).rawValue == 0,
          let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data)
    else { throw CocoaError(.fileReadCorruptFile) }
    let step = image.bitsPerPixel / 8
    let alphaFirst = [.first, .premultipliedFirst, .noneSkipFirst].contains(image.alphaInfo)
    let red = step == 4 && alphaFirst ? 1 : 0
    var made: CVPixelBuffer?
    CVPixelBufferCreate(nil, image.width, image.height, kCVPixelFormatType_32BGRA, nil, &made)
    guard let buffer = made else { throw CocoaError(.fileReadCorruptFile) }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    let out = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
    let outRow = CVPixelBufferGetBytesPerRow(buffer)
    for y in 0..<image.height {
        for x in 0..<image.width {
            let p = bytes + y * image.bytesPerRow + x * step + red
            let q = out + y * outRow + x * 4
            q[0] = p[2]; q[1] = p[1]; q[2] = p[0]; q[3] = 255
        }
    }
    return buffer
}

// How far apart two same-size 32BGRA pictures are, in color levels from 0 to 255, over red, green and blue.
func colorGaps(_ a: CVPixelBuffer, _ b: CVPixelBuffer) -> (average: Double, largest: Int) {
    CVPixelBufferLockBaseAddress(a, .readOnly); CVPixelBufferLockBaseAddress(b, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(a, .readOnly); CVPixelBufferUnlockBaseAddress(b, .readOnly) }
    let w = CVPixelBufferGetWidth(a), h = CVPixelBufferGetHeight(a)
    guard w == CVPixelBufferGetWidth(b), h == CVPixelBufferGetHeight(b) else { return (.infinity, 255) }
    let pa = CVPixelBufferGetBaseAddress(a)!.assumingMemoryBound(to: UInt8.self)
    let pb = CVPixelBufferGetBaseAddress(b)!.assumingMemoryBound(to: UInt8.self)
    let ra = CVPixelBufferGetBytesPerRow(a), rb = CVPixelBufferGetBytesPerRow(b)
    var total = 0, largest = 0
    for y in 0..<h {
        for x in 0..<w {
            for c in 0..<3 {
                let gap = abs(Int(pa[y * ra + x * 4 + c]) - Int(pb[y * rb + x * 4 + c]))
                total += gap
                largest = max(largest, gap)
            }
        }
    }
    return (Double(total) / Double(w * h * 3), largest)
}

extension NetDotsPhoto {
    var cutOut: NetCutOut { NetCutOut(left: left, top: top, right: right, bottom: bottom) }
}
