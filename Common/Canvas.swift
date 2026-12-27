import CoreGraphics
import Foundation

/// A small pixel buffer with the two GDI operations the savers need.
/// The origin is top-left and y grows downwards, as in Windows.
struct Canvas {
    let width: Int
    let height: Int
    /// 0xFFRRGGBB per pixel.
    private(set) var pixels: [UInt32]

    static let black: UInt32 = 0xFF00_0000
    static let white: UInt32 = 0xFFFF_FFFF

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        pixels = [UInt32](repeating: Canvas.black, count: width * height)
    }

    mutating func set(_ x: Int, _ y: Int, _ color: UInt32) {
        guard x >= 0, y >= 0, x < width, y < height else { return }
        pixels[y * width + x] = color
    }

    /// PatBlt with a solid brush.
    mutating func fill(x: Int, y: Int, size: Int, color: UInt32) {
        for row in y ..< y + size {
            for column in x ..< x + size {
                set(column, row, color)
            }
        }
    }

    mutating func clear(_ color: UInt32) {
        pixels = [UInt32](repeating: color, count: pixels.count)
    }

    /// Text drawn with a transparent background, anchored on its baseline.
    mutating func stamp(_ mask: Mask, x: Int, y: Int, color: UInt32) {
        mask.forEachPixel(x: x, y: y, canvasWidth: width, canvasHeight: height) { column, row in
            pixels[row * width + column] = color
        }
    }

    /// A one pixel line (Bresenham), without anti-aliasing.
    mutating func line(from a: (x: Int, y: Int), to b: (x: Int, y: Int), color: UInt32) {
        var x = a.x, y = a.y
        let dx = abs(b.x - a.x), dy = -abs(b.y - a.y)
        let stepX = a.x < b.x ? 1 : -1, stepY = a.y < b.y ? 1 : -1
        var error = dx + dy
        while true {
            set(x, y, color)
            if x == b.x && y == b.y { break }
            let doubled = 2 * error
            if doubled >= dy { error += dy; x += stepX }
            if doubled <= dx { error += dx; y += stepY }
        }
    }

    func makeImage() -> CGImage? {
        let data = pixels.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let provider = CGDataProvider(data: data as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let layout = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: layout), provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/// The savers' own random number generator, reproduced from STARS.C and MYSTIFY.C.
struct WinRand {
    var seed: UInt32

    mutating func next() -> Int {
        seed = seed &* 214_013 &+ 2_531_011
        return Int((seed >> 16) & 0xFFFF)
    }

    /// ZRAND(x): 0 ..< x
    mutating func zero(_ x: Int) -> Int { next() % x }

    /// RAND(x): 1 ... x
    mutating func one(_ x: Int) -> Int { next() % x + 1 }
}

protocol Simulation {
    mutating func step(on canvas: inout Canvas)
}
