# Windows 3.1 screen savers for macOS

Starfield, Mystify, Flying Windows and Marquee as native macOS screen savers, written in Swift. The behavior follows the original Windows 3.1 screen savers.

This is an unofficial project, not affiliated with or endorsed by Microsoft. Windows and the Windows logo are trademarks of Microsoft.

## Install

Download the zip from the Releases page and follow `INSTALL.txt`.

## Build

Needs Xcode.

```bash
./build.sh
```

## Try without installing

```bash
./preview.sh Mystify
```

The other names are `Starfield`, `FlyingWindows` and `Marquee`.

## Release

```bash
./package.sh
```

## Kept from the originals

The movement, bouncing, color fading, random number generator, default settings and setting ranges.

## Different from the originals

- They draw on an emulated screen 480 lines high, scaled up to yours, at the 18.2 Hz of a Windows timer.
- On a portrait display, Starfield and Flying Windows fill the whole height. The original code assumes a landscape screen.
- No password or Help buttons, since macOS handles locking.
- No "Clear Screen" option in Mystify, which drew over the desktop when it was off.
- Starfield's self-adjusting timer (for slow PCs) is gone.
- The 20 color choices (and the Flying Windows colors) are the standard Windows palette, entered by hand.
- Flying Windows uses the Mac's Wingdings font. The original's fallback to colored squares, for PCs without TrueType, is left out.
- Marquee starts in bold Arial, standing in for the Windows "System" font, and its font dialog is replaced by controls in the options window.
- The original set's fifth program, Default, is not ported: it loads IdleWild savers or blanks the screen.

The savers have been tested outside macOS's screen saver system, with the preview tool.
