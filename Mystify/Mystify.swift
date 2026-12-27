import AppKit
import ScreenSaver

struct PolygonSettings {
    var active: Bool
    var randomColors: Bool
    var lines: Int
    /// Indexes into WindowsPalette.colors, used when randomColors is off.
    var startColor: Int
    var endColor: Int
}

/// Port of CORE/SHELL/SCRNSAVE/MYSTIFY/MYSTIFY.C (WM_CREATE, WM_TIMER,
/// DrawPolygon, AdjustColor).
struct MystifySimulation: Simulation {
    private static let maxVelocity = 12
    /// GenerateVelocity() in the original always returns 255.
    private static let colorSteps = 255

    private struct Point { var x = 0, y = 0 }

    private struct Polygon {
        let settings: PolygonSettings
        /// Newest first. Never longer than settings.lines.
        var trail: [[Point]]
        var head: [Point]
        var velocity: [Point]
        var source: UInt32 = 0
        var destination: UInt32 = 0
        var count = 0
        var steps = 0
    }

    private let width: Int
    private let height: Int
    private var random: WinRand
    private var polygons: [Polygon] = []

    init(width: Int, height: Int, seed: UInt32, settings: [PolygonSettings]) {
        self.width = width
        self.height = height
        random = WinRand(seed: seed)
        for options in settings where options.active {
            var head: [Point] = []
            var velocity: [Point] = []
            for _ in 0 ..< 4 {
                head.append(Point(x: random.one(width) - 1, y: random.one(height) - 1))
                velocity.append(Point(x: initialVelocity(), y: initialVelocity()))
            }
            var polygon = Polygon(settings: options, trail: [], head: head, velocity: velocity)
            polygon.destination = options.randomColors
                ? randomColor()
                : WindowsPalette.colors[options.startColor].rgb
            polygons.append(polygon)
        }
    }

    /// -12 ... -1 or 1 ... 12
    private mutating func initialVelocity() -> Int {
        let value = random.one(Self.maxVelocity * 2)
        return value > Self.maxVelocity ? -(value - Self.maxVelocity) : value
    }

    private mutating func randomColor() -> UInt32 {
        let red = random.zero(256), green = random.zero(256), blue = random.zero(256)
        return UInt32(red << 16 | green << 8 | blue)
    }

    /// AdjustColor, including its coarse integer arithmetic.
    static func blend(_ source: UInt32, _ destination: UInt32, steps: Int, count: Int) -> UInt32 {
        var result: UInt32 = 0
        for shift in [0, 8, 16] {
            let from = Int((source >> UInt32(shift)) & 0xFF)
            let to = Int((destination >> UInt32(shift)) & 0xFF)
            let value = from + ((to - from) * 10 / steps * count) / 10
            result |= UInt32(value) << UInt32(shift)
        }
        return result
    }

    private mutating func nextColor(_ polygon: inout Polygon) -> UInt32 {
        if polygon.count == polygon.steps {
            polygon.count = 0
            polygon.steps = Self.colorSteps
            polygon.source = polygon.destination
            if polygon.settings.randomColors {
                polygon.destination = randomColor()
            } else {
                let start = WindowsPalette.colors[polygon.settings.startColor].rgb
                let end = WindowsPalette.colors[polygon.settings.endColor].rgb
                polygon.destination = polygon.source == end ? start : end
            }
        } else {
            polygon.count += 1
        }
        return Self.blend(polygon.source, polygon.destination,
                          steps: polygon.steps, count: polygon.count)
    }

    private mutating func move(_ position: inout Int, _ velocity: inout Int, limit: Int) {
        position += velocity
        if position >= limit {
            position -= 2 * (position - limit + 1)
            velocity = -random.one(Self.maxVelocity)
        }
        if position < 0 {
            position = -position
            velocity = random.one(Self.maxVelocity)
        }
    }

    private func draw(_ points: [Point], _ color: UInt32, on canvas: inout Canvas) {
        for index in 0 ..< 4 {
            let a = points[index], b = points[(index + 1) % 4]
            canvas.line(from: (a.x, a.y), to: (b.x, b.y), color: color)
        }
    }

    mutating func step(on canvas: inout Canvas) {
        for index in polygons.indices {
            var polygon = polygons[index]
            let color = 0xFF00_0000 | nextColor(&polygon)

            if polygon.trail.count == polygon.settings.lines {
                draw(polygon.trail.removeLast(), Canvas.black, on: &canvas)
            }
            for corner in 0 ..< 4 {
                move(&polygon.head[corner].x, &polygon.velocity[corner].x, limit: width)
                move(&polygon.head[corner].y, &polygon.velocity[corner].y, limit: height)
            }
            polygon.trail.insert(polygon.head, at: 0)
            draw(polygon.head, color, on: &canvas)
            polygons[index] = polygon
        }
    }
}

@objc(MystifySaverView)
final class MystifySaverView: SaverView {
    private static let polygonCount = 2
    private static let lineRange = 1 ... 15

    private var sheet: SettingsSheet?
    private var editor: PolygonEditor?

    private func loadSettings() -> [PolygonSettings] {
        let store = defaults
        func number(_ key: String, _ fallback: Int, _ range: ClosedRange<Int>) -> Int {
            min(max(store.object(forKey: key) as? Int ?? fallback, range.lowerBound), range.upperBound)
        }
        let lastColor = WindowsPalette.colors.count - 1
        return (1 ... Self.polygonCount).map { n in
            PolygonSettings(
                active: number("Active\(n)", 1, 0 ... 1) == 1,
                randomColors: number("WalkRandom\(n)", 1, 0 ... 1) == 1,
                lines: number("Lines\(n)", 5, Self.lineRange),
                startColor: number("StartColor\(n)", 0, 0 ... lastColor),
                endColor: number("EndColor\(n)", lastColor, 0 ... lastColor))
        }
    }

    override func makeSimulation(width: Int, height: Int, seed: UInt32) -> Simulation {
        MystifySimulation(width: width, height: height, seed: seed, settings: loadSettings())
    }

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        let editor = PolygonEditor(settings: loadSettings(), lineRange: Self.lineRange)
        self.editor = editor
        sheet = SettingsSheet(title: "Mystify Setup", rows: editor.rows) { [weak self] in
            guard let self else { return }
            let store = self.defaults
            for (index, polygon) in editor.settings.enumerated() {
                let n = index + 1
                store.set(polygon.active ? 1 : 0, forKey: "Active\(n)")
                store.set(polygon.randomColors ? 1 : 0, forKey: "WalkRandom\(n)")
                store.set(polygon.lines, forKey: "Lines\(n)")
                store.set(polygon.startColor, forKey: "StartColor\(n)")
                store.set(polygon.endColor, forKey: "EndColor\(n)")
            }
            store.synchronize()
            self.restart()
        }
        return sheet
    }
}

/// The controls of the setup dialog, which edit one polygon at a time.
private final class PolygonEditor: NSObject {
    private(set) var settings: [PolygonSettings]
    private(set) var rows: [NSView] = []

    private let shape = NSPopUpButton()
    private let active = NSButton(checkboxWithTitle: "Active", target: nil, action: nil)
    private let lines: NumberControl
    private let twoColors = NSButton(radioButtonWithTitle: "Two colors", target: nil, action: nil)
    private let manyColors = NSButton(radioButtonWithTitle: "Multiple random colors", target: nil, action: nil)
    private let start = NSPopUpButton()
    private let end = NSPopUpButton()

    private var selected: Int { max(0, shape.indexOfSelectedItem) }

    init(settings: [PolygonSettings], lineRange: ClosedRange<Int>) {
        self.settings = settings
        lines = NumberControl(range: lineRange, value: settings[0].lines)
        super.init()

        shape.addItems(withTitles: settings.indices.map { "Polygon \($0 + 1)" })
        WindowsPalette.fill(start)
        WindowsPalette.fill(end)
        for control in [shape, active, twoColors, manyColors, start, end] as [NSControl] {
            control.target = self
            control.action = #selector(changed(_:))
        }
        lines.onChange = { [weak self] value in
            guard let self else { return }
            self.settings[self.selected].lines = value
        }

        // Radio buttons that share a superview and action behave as one group.
        rows = [
            SettingsSheet.row([NSTextField(labelWithString: "Shape:"), shape, active]),
            SettingsSheet.row([NSTextField(labelWithString: "Lines:"), lines]),
            SettingsSheet.row([twoColors, start, end]),
            SettingsSheet.row([manyColors]),
        ]
        show()
    }

    @objc private func changed(_ sender: NSControl) {
        switch sender {
        case active: settings[selected].active = active.state == .on
        case twoColors: settings[selected].randomColors = false
        case manyColors: settings[selected].randomColors = true
        case start: settings[selected].startColor = start.indexOfSelectedItem
        case end: settings[selected].endColor = end.indexOfSelectedItem
        default: break
        }
        show()
    }

    private func show() {
        let polygon = settings[selected]
        active.state = polygon.active ? .on : .off
        lines.value = polygon.lines
        twoColors.state = polygon.randomColors ? .off : .on
        manyColors.state = polygon.randomColors ? .on : .off
        start.selectItem(at: polygon.startColor)
        end.selectItem(at: polygon.endColor)
        lines.isEnabled = polygon.active
        twoColors.isEnabled = polygon.active
        manyColors.isEnabled = polygon.active
        start.isEnabled = polygon.active && !polygon.randomColors
        end.isEnabled = polygon.active && !polygon.randomColors
    }
}
