import AppKit
import CoreText
import ScreenSaver

/// The Windows logo in the Wingdings font, at the sizes CreateT2Font made.
private struct Logo {
    private var masks: [Int: Mask] = [:]
    private let scale: Double

    init(scale: Double) {
        self.scale = scale
    }

    mutating func mask(size: Int) -> Mask {
        // CreateT2Font clamps the height and keeps one font for every two sizes.
        let index = max(1, min(max(size, 1), 255) / 2)
        if let mask = masks[index] { return mask }
        let mask = Self.render(height: max(2, Double(index * 2) * scale))
        masks[index] = mask
        return mask
    }

    /// `height` is the height of the character cell (ascent plus descent).
    private static func render(height: Double) -> Mask {
        let probe = CTFontCreateWithName("Wingdings" as CFString, 100, nil)
        let pointSize = height * 100 / Double(CTFontGetAscent(probe) + CTFontGetDescent(probe))
        let font = CTFontCreateWithName("Wingdings" as CFString, CGFloat(pointSize), nil)

        // Character 255 of a symbol font.
        var character: [UniChar] = [0xF0FF]
        var glyph: [CGGlyph] = [0]
        CTFontGetGlyphsForCharacters(font, &character, &glyph, 1)

        var advance = CGSize.zero
        CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
        var box = CGRect.zero
        CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, &box, 1)

        // TA_CENTER | TA_BASELINE: the anchor is the middle of the advance width.
        let origin = -advance.width / 2
        let left = Int((origin + box.minX).rounded(.down))
        let right = Int((origin + box.maxX).rounded(.up))
        let top = -Int(box.maxY.rounded(.up))
        let bottom = -Int(box.minY.rounded(.down))
        return Mask(width: right - left, height: bottom - top, left: left, top: top) { context in
            var position = CGPoint(x: origin, y: 0)
            CTFontDrawGlyphs(font, &glyph, &position, 1, context)
        }
    }
}

/// Port of CORE/SHELL/SCRNSAVE/FLYWIN/FLYWIN.C (TimerProc, CreateStar), in its
/// TrueType mode.
struct FlyingWindowsSimulation: Simulation {
    private static let scope = 256
    private static let warpFactor = 10
    private static let depth = scope * warpFactor
    private static let sizeFactor = 2 * warpFactor

    private struct Star {
        var x = 0, y = 0, z = 0
        var color: UInt32 = Canvas.white
        var drawn: (x: Int, y: Int, size: Int)?
    }

    private let width: Int
    private let height: Int
    private var random: WinRand
    private var stars: [Star]
    private let targetWarp: Int
    private var currentWarp = 0
    private var logo: Logo

    init(width: Int, height: Int, seed: UInt32, warpSpeed: Int, density: Int) {
        self.width = width
        self.height = height
        random = WinRand(seed: seed)
        stars = [Star](repeating: Star(), count: density)
        targetWarp = warpSpeed * Self.warpFactor + Self.warpFactor
        // Below 480 lines (the preview thumbnail) the logos shrink to match.
        logo = Logo(scale: Double(height) / SaverView.virtualHeight)
        for index in stars.indices { createStar(index) }
    }

    private mutating func createStar(_ index: Int) {
        stars[index].x = random.zero(width) - width / 2
        // The original also uses the screen *width* for y, which would leave the
        // bottom of a portrait display empty.
        stars[index].y = random.zero(max(width, height)) - height / 2
        stars[index].z = Self.depth
        // Palette entries 1 to 14: never black or white.
        stars[index].color = WindowsPalette.pixel(random.zero(14) + 1)
    }

    private func project(_ star: Star) -> (x: Int, y: Int) {
        (star.x * Self.depth / star.z + width / 2,
         star.y * Self.depth / star.z + height / 2)
    }

    mutating func step(on canvas: inout Canvas) {
        for index in stars.indices {
            if currentWarp < targetWarp { currentWarp += 1 }
            stars[index].z = max(0, stars[index].z - currentWarp)
            if stars[index].z == 0 { createStar(index) }

            var point = project(stars[index])
            if point.x < 0 || point.y < 0 || point.x > width || point.y > height {
                createStar(index)
                point = project(stars[index])
            }
            let size = (Self.depth - stars[index].z) / Self.sizeFactor + 1

            if let old = stars[index].drawn {
                canvas.stamp(logo.mask(size: old.size), x: old.x, y: old.y, color: Canvas.black)
            }
            canvas.stamp(logo.mask(size: size), x: point.x, y: point.y, color: stars[index].color)
            stars[index].drawn = (point.x, point.y, size)
        }
    }
}

@objc(FlyingWindowsSaverView)
final class FlyingWindowsSaverView: SaverView {
    private static let warpRange = 0 ... 10
    private static let densityRange = 10 ... 200

    private var sheet: SettingsSheet?

    private func setting(_ key: String, _ fallback: Int, _ range: ClosedRange<Int>) -> Int {
        let stored = defaults.object(forKey: key) as? Int ?? fallback
        return min(max(stored, range.lowerBound), range.upperBound)
    }

    private var warpSpeed: Int { setting("WarpSpeed", 5, Self.warpRange) }
    private var density: Int { setting("Density", 25, Self.densityRange) }

    override func makeSimulation(width: Int, height: Int, seed: UInt32) -> Simulation {
        FlyingWindowsSimulation(width: width, height: height, seed: seed,
                                warpSpeed: warpSpeed, density: density)
    }

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        let warp = NSSlider(value: Double(warpSpeed),
                            minValue: Double(Self.warpRange.lowerBound),
                            maxValue: Double(Self.warpRange.upperBound),
                            target: nil, action: nil)
        warp.numberOfTickMarks = Self.warpRange.count
        warp.allowsTickMarkValuesOnly = true
        warp.widthAnchor.constraint(equalToConstant: 180).isActive = true

        let windows = NumberControl(range: Self.densityRange, value: density)

        sheet = SettingsSheet(title: "Flying Windows Setup", rows: [
            NSTextField(labelWithString: "Warp speed"),
            SettingsSheet.row([NSTextField(labelWithString: "Slow"), warp,
                               NSTextField(labelWithString: "Fast")]),
            SettingsSheet.row([NSTextField(labelWithString: "Number of windows (10-200)"), windows]),
        ]) { [weak self] in
            guard let self else { return }
            let store = self.defaults
            store.set(warp.integerValue, forKey: "WarpSpeed")
            store.set(windows.value, forKey: "Density")
            store.synchronize()
            self.restart()
        }
        return sheet
    }
}
