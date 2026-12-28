import AppKit
import ScreenSaver

/// Shared host: runs a Simulation on a low resolution canvas and scales it up.
class SaverView: ScreenSaverView {
    /// Windows 3.1 timers tick at 18.2 Hz at best, whatever interval is asked for.
    static let tick = 1.0 / 18.2
    /// Height of the emulated screen (a VGA display).
    static let virtualHeight = 480.0

    private var canvas: Canvas?
    private var simulation: Simulation?
    private var canvasBounds = NSSize.zero

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        animationTimeInterval = SaverView.tick
        // Since macOS Sonoma the host process can keep running after the saver
        // is dismissed, so end it explicitly.
        if ProcessInfo.processInfo.processName.hasPrefix("legacyScreenSaver") {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(hostWillStop),
                name: Notification.Name("com.apple.screensaver.willstop"), object: nil)
        }
    }

    /// The System Settings thumbnail is 296 x 184 points. The size has to tell it
    /// apart from a real run, because the host reports isPreview as true for both.
    private var isThumbnail: Bool {
        bounds.width <= 400 || bounds.height <= 300
    }

    @objc private func hostWillStop() {
        if !isThumbnail { exit(0) }
    }

    /// Overridden by each saver.
    func makeSimulation(width: Int, height: Int, seed: UInt32) -> Simulation {
        fatalError("subclass responsibility")
    }

    var defaults: UserDefaults {
        let identifier = Bundle(for: type(of: self)).bundleIdentifier!
        return ScreenSaverDefaults(forModuleWithName: identifier)!
    }

    /// Discards the running simulation, so new settings take effect.
    func restart() {
        canvas = nil
        simulation = nil
        needsDisplay = true
    }

    private func prepare() {
        if canvas != nil && canvasBounds == bounds.size { return }
        guard bounds.width >= 1, bounds.height >= 1 else { return }
        let height = max(1, Int(min(SaverView.virtualHeight, bounds.height)))
        let width = max(1, Int((Double(height) * bounds.width / bounds.height).rounded()))
        canvasBounds = bounds.size
        canvas = Canvas(width: width, height: height)
        let seed = UInt32(truncatingIfNeeded: DispatchTime.now().uptimeNanoseconds / 1_000_000)
        simulation = makeSimulation(width: width, height: height, seed: seed)
    }

    override func startAnimation() {
        restart()
        super.startAnimation()
    }

    override func animateOneFrame() {
        prepare()
        guard canvas != nil else { return }
        simulation?.step(on: &canvas!)
        needsDisplay = true
    }

    override func draw(_ rect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        guard let context = NSGraphicsContext.current?.cgContext,
              let image = canvas?.makeImage() else { return }
        context.interpolationQuality = .none
        context.draw(image, in: bounds)
    }
}
