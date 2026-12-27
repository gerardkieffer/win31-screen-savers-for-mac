import CoreGraphics

/// A one bit picture of some text, used to draw it on a Canvas without anti-aliasing.
struct Mask {
    let width: Int
    let height: Int
    /// Offset of the top-left corner from the anchor point (on the baseline).
    let left: Int
    let top: Int
    private let bits: [Bool]

    /// `draw` receives a context whose origin is the anchor point, with y growing upwards.
    init(width: Int, height: Int, left: Int, top: Int, draw: (CGContext) -> Void) {
        self.width = max(1, width)
        self.height = max(1, height)
        self.left = left
        self.top = top
        var pixels = [UInt8](repeating: 0, count: self.width * self.height)
        let (w, h) = (self.width, self.height)
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h,
                                          bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            context.setShouldAntialias(false)
            context.setShouldSmoothFonts(false)
            context.setFillColor(gray: 1, alpha: 1)
            context.translateBy(x: CGFloat(-left), y: CGFloat(h + top))
            draw(context)
        }
        bits = pixels.map { $0 > 127 }
    }

    /// Calls `body` for each set pixel that lands inside a canvas of the given size
    /// when the anchor is at (x, y).
    func forEachPixel(x: Int, y: Int, canvasWidth: Int, canvasHeight: Int,
                      _ body: (Int, Int) -> Void) {
        let originX = x + left, originY = y + top
        let firstColumn = max(0, -originX), endColumn = min(width, canvasWidth - originX)
        let firstRow = max(0, -originY), endRow = min(height, canvasHeight - originY)
        // The picture may lie entirely outside the canvas.
        guard firstColumn < endColumn, firstRow < endRow else { return }
        for row in firstRow ..< endRow {
            for column in firstColumn ..< endColumn where bits[row * width + column] {
                body(originX + column, originY + row)
            }
        }
    }
}
