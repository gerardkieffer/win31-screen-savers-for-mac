import AppKit
import CoreText
import ScreenSaver

struct MarqueeSettings: Equatable {
    /// The original defaults, except the font: Windows' "System" font does not
    /// exist on a Mac, so bold Arial stands in for it.
    var text = "Windows 3.1"
    var font = "Arial"
    var points = 10
    var bold = true
    var italic = false
    var underline = false
    var strikeout = false
    /// Indexes into WindowsPalette.colors.
    var textColor = 17
    var backgroundColor = 0
    var randomPosition = false
    var speed = 10

    static let textLimit = 254
    static let pointRange = 6 ... 200
    static let speedRange = 1 ... 30

    init() {}

    init(defaults: UserDefaults) {
        func number(_ key: String, _ fallback: Int, _ range: ClosedRange<Int>) -> Int {
            min(max(defaults.object(forKey: key) as? Int ?? fallback, range.lowerBound), range.upperBound)
        }
        func flag(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) as? Bool ?? fallback
        }
        let lastColor = WindowsPalette.colors.count - 1
        text = String((defaults.string(forKey: "Text") ?? text).prefix(Self.textLimit))
        font = defaults.string(forKey: "Font") ?? font
        points = number("Size", points, Self.pointRange)
        bold = flag("Bold", bold)
        italic = flag("Italic", italic)
        underline = flag("Underline", underline)
        strikeout = flag("StrikeOut", strikeout)
        textColor = number("TextColor", textColor, 0 ... lastColor)
        backgroundColor = number("BackgroundColor", backgroundColor, 0 ... lastColor)
        randomPosition = flag("Random", randomPosition)
        speed = number("Speed", speed, Self.speedRange)
    }

    func save(to defaults: UserDefaults) {
        defaults.set(String(text.prefix(Self.textLimit)), forKey: "Text")
        defaults.set(font, forKey: "Font")
        defaults.set(points, forKey: "Size")
        defaults.set(bold, forKey: "Bold")
        defaults.set(italic, forKey: "Italic")
        defaults.set(underline, forKey: "Underline")
        defaults.set(strikeout, forKey: "StrikeOut")
        defaults.set(textColor, forKey: "TextColor")
        defaults.set(backgroundColor, forKey: "BackgroundColor")
        defaults.set(randomPosition, forKey: "Random")
        defaults.set(speed, forKey: "Speed")
    }
}

/// The message as a picture, with its size as GetTextExtent would report it.
private struct Message {
    let mask: Mask
    let width: Int
    let height: Int
    let ascent: Int

    init(_ settings: MarqueeSettings, scale: Double) {
        // A VGA screen has 96 pixels to the inch, a point is 1/72 inch.
        let em = max(1, Double(settings.points) * 96 / 72 * scale)
        let manager = NSFontManager.shared
        var font = manager.font(withFamily: settings.font, traits: [], weight: 5, size: CGFloat(em))
            ?? NSFont.systemFont(ofSize: CGFloat(em))
        if settings.bold { font = manager.convert(font, toHaveTrait: .boldFontMask) }
        if settings.italic { font = manager.convert(font, toHaveTrait: .italicFontMask) }
        // Like GDI, fake the styles a font family does not have.
        let traits = manager.traits(of: font)
        let fakeBold = settings.bold && !traits.contains(.boldFontMask)
        let fakeItalic = settings.italic && !traits.contains(.italicFontMask)

        let line = CTLineCreateWithAttributedString(NSAttributedString(string: settings.text, attributes: [
            .font: font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]))
        var lineAscent: CGFloat = 0, lineDescent: CGFloat = 0
        let lineWidth = CTLineGetTypographicBounds(line, &lineAscent, &lineDescent, nil)
        let ascentPixels = Int(lineAscent.rounded(.up))
        let descentPixels = Int(lineDescent.rounded(.up))
        ascent = ascentPixels
        height = ascentPixels + descentPixels
        width = Int(lineWidth.rounded(.up)) + (fakeBold ? 1 : 0)

        // Room for italic letters that lean past the advance width.
        let margin = Int((em / 2).rounded(.up))
        let textWidth = width
        mask = Mask(width: textWidth + 2 * margin, height: height, left: -margin, top: -ascentPixels) { context in
            if fakeItalic { context.textMatrix = CGAffineTransform(a: 1, b: 0, c: 0.21, d: 1, tx: 0, ty: 0) }
            for offset in 0 ... (fakeBold ? 1 : 0) {
                context.textPosition = CGPoint(x: offset, y: 0)
                CTLineDraw(line, context)
            }
            let thickness = max(1, (em / 14).rounded())
            if settings.underline {
                context.fill(CGRect(x: 0, y: -(thickness + 1), width: Double(textWidth), height: thickness))
            }
            if settings.strikeout {
                context.fill(CGRect(x: 0, y: (em * 0.28).rounded(), width: Double(textWidth), height: thickness))
            }
        }
    }
}

/// Port of CORE/SHELL/SCRNSAVE/MARQUEE/MARQUEE.C (WM_TIMER).
struct MarqueeSimulation: Simulation {
    private static let divisor = 3

    private let settings: MarqueeSettings
    private let width: Int
    private let height: Int
    private var random: WinRand
    private let message: Message
    private(set) var position: Int
    private var top = 0
    private var velocity = 0
    private var cleared = false

    /// `scale` shrinks the text on screens lower than 480 lines.
    init(width: Int, height: Int, seed: UInt32, settings: MarqueeSettings,
         scale: Double, position: Int? = nil) {
        self.width = width
        self.height = height
        self.settings = settings
        random = WinRand(seed: seed)
        message = Message(settings, scale: scale)
        self.position = position ?? width
        top = nextTop()
    }

    private mutating func nextTop() -> Int {
        let room = height - message.height
        if !settings.randomPosition { return room / 2 }
        return room > 0 ? random.zero(room) : 0
    }

    mutating func step(on canvas: inout Canvas) {
        let background = WindowsPalette.pixel(settings.backgroundColor)
        if !cleared {
            canvas.clear(background)
            cleared = true
        }
        velocity += settings.speed
        if velocity < Self.divisor { return }

        canvas.clear(background)
        canvas.stamp(message.mask, x: position, y: top + message.ascent,
                     color: WindowsPalette.pixel(settings.textColor))

        if position >= -message.width {
            position -= velocity / Self.divisor + 1
        } else {
            position = width
            if settings.randomPosition { top = nextTop() }
        }
        velocity %= Self.divisor
    }
}

@objc(MarqueeSaverView)
final class MarqueeSaverView: SaverView {
    private var sheet: SettingsSheet?
    private var editor: MarqueeEditor?

    override func makeSimulation(width: Int, height: Int, seed: UInt32) -> Simulation {
        MarqueeSimulation(width: width, height: height, seed: seed,
                          settings: MarqueeSettings(defaults: defaults),
                          scale: Double(height) / SaverView.virtualHeight)
    }

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        let editor = MarqueeEditor(settings: MarqueeSettings(defaults: defaults))
        self.editor = editor
        sheet = SettingsSheet(title: "Marquee Setup", rows: editor.rows) { [weak self] in
            guard let self else { return }
            let store = self.defaults
            editor.settings.save(to: store)
            store.synchronize()
            self.restart()
        }
        return sheet
    }
}

/// The "Text Example" box of the setup dialog.
private final class MarqueeExample: NSView {
    private var canvas = Canvas(width: 394, height: 60)
    private var simulation: MarqueeSimulation?
    private var timer: Timer?

    var settings = MarqueeSettings() {
        didSet {
            if settings == oldValue && simulation != nil { return }
            simulation = MarqueeSimulation(width: canvas.width, height: canvas.height, seed: 1,
                                           settings: settings, scale: 1,
                                           position: simulation?.position)
            advance()
        }
    }

    override var intrinsicContentSize: NSSize { NSSize(width: canvas.width, height: canvas.height) }

    private func advance() {
        simulation?.step(on: &canvas)
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        timer?.invalidate()
        guard window != nil else { return }
        let timer = Timer(timeInterval: SaverView.tick, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            if self.window?.isVisible == true { self.advance() }
        }
        // Keep scrolling while a slider is dragged.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    override func draw(_ rect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, let image = canvas.makeImage() else { return }
        context.interpolationQuality = .none
        context.draw(image, in: bounds)
    }
}

/// The controls of the setup dialog.
private final class MarqueeEditor: NSObject, NSTextFieldDelegate {
    private(set) var settings: MarqueeSettings
    private(set) var rows: [NSView] = []

    private let centered = NSButton(radioButtonWithTitle: "Centered", target: nil, action: nil)
    private let randomly = NSButton(radioButtonWithTitle: "Random", target: nil, action: nil)
    private let speed = NSSlider()
    private let text = NSTextField()
    private let font = NSPopUpButton()
    private let size: NumberControl
    private let bold = NSButton(checkboxWithTitle: "Bold", target: nil, action: nil)
    private let italic = NSButton(checkboxWithTitle: "Italic", target: nil, action: nil)
    private let underline = NSButton(checkboxWithTitle: "Underline", target: nil, action: nil)
    private let strikeout = NSButton(checkboxWithTitle: "Strikeout", target: nil, action: nil)
    private let textColor = NSPopUpButton()
    private let backgroundColor = NSPopUpButton()
    private let example = MarqueeExample()

    init(settings: MarqueeSettings) {
        self.settings = settings
        size = NumberControl(range: MarqueeSettings.pointRange, value: settings.points)
        super.init()

        (settings.randomPosition ? randomly : centered).state = .on
        speed.minValue = Double(MarqueeSettings.speedRange.lowerBound)
        speed.maxValue = Double(MarqueeSettings.speedRange.upperBound)
        speed.integerValue = settings.speed
        speed.widthAnchor.constraint(equalToConstant: 180).isActive = true
        text.stringValue = settings.text
        text.delegate = self
        text.widthAnchor.constraint(equalToConstant: 340).isActive = true
        font.addItems(withTitles: NSFontManager.shared.availableFontFamilies)
        font.selectItem(withTitle: settings.font)
        font.widthAnchor.constraint(equalToConstant: 200).isActive = true
        bold.state = settings.bold ? .on : .off
        italic.state = settings.italic ? .on : .off
        underline.state = settings.underline ? .on : .off
        strikeout.state = settings.strikeout ? .on : .off
        WindowsPalette.fill(textColor)
        textColor.selectItem(at: settings.textColor)
        WindowsPalette.fill(backgroundColor)
        backgroundColor.selectItem(at: settings.backgroundColor)

        for control in [centered, randomly, speed, font, bold, italic, underline,
                        strikeout, textColor, backgroundColor] as [NSControl] {
            control.target = self
            control.action = #selector(changed)
        }
        size.onChange = { [weak self] _ in self?.changed() }

        // Radio buttons that share a superview and action behave as one group.
        rows = [
            SettingsSheet.row([NSTextField(labelWithString: "Position:"), centered, randomly]),
            SettingsSheet.row([NSTextField(labelWithString: "Speed:   Slow"), speed,
                               NSTextField(labelWithString: "Fast")]),
            SettingsSheet.row([NSTextField(labelWithString: "Text:"), text]),
            SettingsSheet.row([NSTextField(labelWithString: "Font:"), font, size,
                               NSTextField(labelWithString: "points")]),
            SettingsSheet.row([bold, italic, underline, strikeout]),
            SettingsSheet.row([NSTextField(labelWithString: "Text color:"), textColor]),
            SettingsSheet.row([NSTextField(labelWithString: "Background color:"), backgroundColor]),
            NSTextField(labelWithString: "Text example"),
            example,
        ]
        example.settings = settings
    }

    func controlTextDidChange(_ notification: Notification) {
        if text.stringValue.count > MarqueeSettings.textLimit {
            text.stringValue = String(text.stringValue.prefix(MarqueeSettings.textLimit))
        }
        changed()
    }

    @objc private func changed() {
        settings.randomPosition = randomly.state == .on
        settings.speed = speed.integerValue
        settings.text = text.stringValue
        settings.font = font.titleOfSelectedItem ?? settings.font
        settings.points = size.value
        settings.bold = bold.state == .on
        settings.italic = italic.state == .on
        settings.underline = underline.state == .on
        settings.strikeout = strikeout.state == .on
        settings.textColor = textColor.indexOfSelectedItem
        settings.backgroundColor = backgroundColor.indexOfSelectedItem
        example.settings = settings
    }
}
