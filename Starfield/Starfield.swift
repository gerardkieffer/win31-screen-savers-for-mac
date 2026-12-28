import AppKit
import ScreenSaver

/// Port of CORE/SHELL/SCRNSAVE/STARS/STARS.C (WM_CREATE, WM_TIMER, CreateStar).
struct StarfieldSimulation: Simulation {
    private static let scope = 256
    private static let warpFactor = 10
    private static let size = 64
    private static let depth = scope * warpFactor

    private struct Star { var x = 0, y = 0, z = 0 }

    private let width: Int
    private let height: Int
    private var random: WinRand
    private var stars: [Star]
    private let targetWarp: Int
    private var currentWarp = 0

    init(width: Int, height: Int, seed: UInt32, warpSpeed: Int, density: Int) {
        self.width = width
        self.height = height
        random = WinRand(seed: seed)
        stars = [Star](repeating: Star(), count: density)
        targetWarp = warpSpeed * Self.warpFactor + Self.warpFactor
        for index in stars.indices { createStar(index) }
    }

    private mutating func createStar(_ index: Int) {
        stars[index].x = random.zero(width) - width / 2
        // The original also uses the screen *width* for y, which would leave the
        // bottom of a portrait display empty.
        stars[index].y = random.zero(max(width, height)) - height / 2
        stars[index].z = Self.depth
    }

    private func project(_ star: Star) -> (x: Int, y: Int, size: Int) {
        (star.x * Self.depth / star.z + width / 2,
         star.y * Self.depth / star.z + height / 2,
         (Self.depth - star.z) / (Self.size * Self.warpFactor) + 1)
    }

    mutating func step(on canvas: inout Canvas) {
        for index in stars.indices {
            var dot = project(stars[index])
            canvas.fill(x: dot.x, y: dot.y, size: dot.size, color: Canvas.black)

            // The speed changes once per star, so it ramps up within a few frames.
            if currentWarp < targetWarp { currentWarp += 1 }
            stars[index].z = max(0, stars[index].z - currentWarp)
            if stars[index].z == 0 { createStar(index) }

            dot = project(stars[index])
            if dot.x < 0 || dot.y < 0 || dot.x > width || dot.y > height {
                createStar(index)
                dot = project(stars[index])
            }
            canvas.fill(x: dot.x, y: dot.y, size: dot.size, color: Canvas.white)
        }
    }
}

@objc(StarfieldSaverView)
final class StarfieldSaverView: SaverView {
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
        StarfieldSimulation(width: width, height: height, seed: seed,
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

        let stars = NumberControl(range: Self.densityRange, value: density)

        sheet = SettingsSheet(title: "Starfield Simulation Setup", rows: [
            NSTextField(labelWithString: "Warp speed"),
            SettingsSheet.row([NSTextField(labelWithString: "Slow"), warp,
                               NSTextField(labelWithString: "Fast")]),
            SettingsSheet.row([NSTextField(labelWithString: "Number of stars (10-200)"), stars]),
        ]) { [weak self] in
            guard let self else { return }
            let store = self.defaults
            store.set(warp.integerValue, forKey: "WarpSpeed")
            store.set(stars.value, forKey: "Density")
            store.synchronize()
            self.restart()
        }
        return sheet
    }
}
