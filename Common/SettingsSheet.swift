import AppKit

/// The options window: the saver's controls above Cancel and OK buttons.
final class SettingsSheet: NSWindow {
    private var onOK: () -> Void = {}

    convenience init(title: String, rows: [NSView], onOK: @escaping () -> Void) {
        self.init(contentRect: NSRect(x: 0, y: 0, width: 340, height: 100),
                  styleMask: [.titled], backing: .buffered, defer: true)
        self.title = title
        self.onOK = onOK
        isReleasedWhenClosed = false

        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelSettings))
        cancel.keyEquivalent = "\u{1b}"
        let ok = NSButton(title: "OK", target: self, action: #selector(acceptSettings))
        ok.keyEquivalent = "\r"
        let buttons = NSStackView(views: [cancel, ok])

        let heading = NSTextField(labelWithString: title)
        heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize)

        let stack = NSStackView(views: [heading] + rows + [buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(stack)
        // Keep the right margin even next to the widest row.
        for row in stack.arrangedSubviews {
            row.trailingAnchor.constraint(lessThanOrEqualTo: stack.trailingAnchor,
                                          constant: -20).isActive = true
        }
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(greaterThanOrEqualToConstant: 340),
        ])
        contentView = content
        setContentSize(content.fittingSize)
    }

    static func row(_ views: [NSView]) -> NSStackView {
        NSStackView(views: views)
    }

    @objc private func acceptSettings() {
        onOK()
        dismiss()
    }

    @objc private func cancelSettings() {
        dismiss()
    }

    private func dismiss() {
        if let parent = sheetParent {
            parent.endSheet(self)
        } else {
            NSApp.endSheet(self)
            orderOut(nil)
        }
    }
}

/// A number field with arrows, clamped to a range.
final class NumberControl: NSStackView, NSTextFieldDelegate {
    private let field = NSTextField()
    private let stepper = NSStepper()
    var onChange: (Int) -> Void = { _ in }

    convenience init(range: ClosedRange<Int>, value: Int) {
        self.init(frame: .zero)
        stepper.minValue = Double(range.lowerBound)
        stepper.maxValue = Double(range.upperBound)
        stepper.valueWraps = false
        stepper.target = self
        stepper.action = #selector(stepped)
        field.delegate = self
        field.alignment = .right
        field.widthAnchor.constraint(equalToConstant: 48).isActive = true
        addArrangedSubview(field)
        addArrangedSubview(stepper)
        self.value = value
    }

    var value: Int {
        get { stepper.integerValue }
        set {
            stepper.integerValue = newValue
            field.integerValue = stepper.integerValue
        }
    }

    @objc private func stepped() {
        field.integerValue = stepper.integerValue
        onChange(value)
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let typed = Int(field.stringValue) else { return }
        stepper.integerValue = typed
        onChange(value)
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        field.integerValue = stepper.integerValue
    }

    var isEnabled: Bool {
        get { stepper.isEnabled }
        set {
            stepper.isEnabled = newValue
            field.isEnabled = newValue
        }
    }
}
