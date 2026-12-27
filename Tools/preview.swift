// Loads a built .saver bundle outside the system screen saver.
//
//   preview <Name.saver>                        run it in a window
//   preview <Name.saver> --png out.png [frames] render a still image
//   preview <Name.saver> --sheet out.png        render the options sheet
import AppKit
import ScreenSaver

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func save(_ view: NSView, to path: String) {
    view.layoutSubtreeIfNeeded()
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fail("cannot render") }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { fail("cannot encode") }
    do { try png.write(to: URL(fileURLWithPath: path)) } catch { fail("\(error)") }
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard let path = arguments.first else { fail("usage: preview <Name.saver> [--png|--sheet out.png [frames]]") }
guard let bundle = Bundle(path: path), bundle.load() else { fail("cannot load \(path)") }
guard let type = bundle.principalClass as? ScreenSaverView.Type else { fail("no ScreenSaverView in \(path)") }

let app = NSApplication.shared
let frame = NSRect(x: 0, y: 0, width: 960, height: 600)
guard let view = type.init(frame: frame, isPreview: false) else { fail("cannot create view") }

switch arguments.dropFirst().first {
case "--png":
    let frames = arguments.count > 3 ? Int(arguments[3]) ?? 100 : 100
    for _ in 0 ..< frames { view.animateOneFrame() }
    save(view, to: arguments[2])
case "--sheet":
    guard let sheet = view.configureSheet, let content = sheet.contentView else { fail("no options sheet") }
    content.wantsLayer = true
    content.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
    save(content, to: arguments[2])
default:
    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    }
    let delegate = Delegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    let window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .resizable],
                          backing: .buffered, defer: false)
    window.title = bundle.bundleURL.deletingPathExtension().lastPathComponent
    window.contentView = view
    window.center()
    window.makeKeyAndOrderFront(nil)
    view.startAnimation()
    Timer.scheduledTimer(withTimeInterval: view.animationTimeInterval, repeats: true) { _ in
        view.animateOneFrame()
    }
    app.activate(ignoringOtherApps: true)
    app.run()
}
