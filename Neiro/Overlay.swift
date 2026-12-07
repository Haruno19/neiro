import AppKit

/// One click-through window per menu bar, one level below it: above every normal window,
/// behind the menu bar's text and icons. With "Show menu bar background" turned off the menu bar
/// is transparent, and this window takes the background's place: a blur of the wallpaper (the
/// only thing ever behind the menu bar), with the tint color on top.
///
/// The window server does the blur and compositing; this process does no drawing after setup.
@MainActor
final class Overlay {
    private var windows: [NSWindow] = []
    private var config: Config

    init(config: Config) {
        self.config = config
        layout()
    }

    func apply(_ new: Config) {
        guard new != config else { return }
        if new.style != config.style { windows.forEach { $0.close() }; windows = [] } // new content for the new style
        config = new
        layout()
    }

    /// Matches the windows to the current menu bars. Call again when the screens change.
    func layout() {
        let visible = config.style != .none || config.opacity > 0
        let frames = visible ? MenuBar.frames() : []

        while windows.count > frames.count { windows.removeLast().close() }
        while windows.count < frames.count { windows.append(makeWindow()) }

        let c = config.color
        let tint = CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: config.opacity)
        for (window, frame) in zip(windows, frames) {
            (window.contentView?.subviews.last ?? window.contentView)?.layer?.backgroundColor = tint
            if window.frame != frame { window.setFrame(frame, display: false) }
            window.orderFrontRegardless()
        }
    }

    private func makeWindow() -> NSWindow {
        let window = MenuBarWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) - 1)
        // On every Space; hidden by Mission Control (transient); out of Cmd-` cycling; left out of
        // full-screen Spaces, where the menu bar hides.
        window.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenNone]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.hasShadow = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = true
        window.animationBehavior = .none

        // A container holding the blur (if any) and, on top, the tint: a bare layer, no bitmap.
        let root = NSView()
        if let blur = makeBlur() {
            blur.autoresizingMask = [.width, .height]
            root.addSubview(blur)
        }
        let tint = NSView()
        tint.wantsLayer = true
        tint.autoresizingMask = [.width, .height]
        root.addSubview(tint)
        window.contentView = root
        return window
    }

    private func makeBlur() -> NSView? {
        switch config.style {
        case .none:
            return nil
        case .glass:
            if #available(macOS 26.0, *) { return NSGlassEffectView() }
            fallthrough
        case .frosted:
            let view = NSVisualEffectView()
            view.material = .hudWindow
            view.blendingMode = .behindWindow
            view.state = .active // this app is never the active one, so don't follow it
            return view
        }
    }
}

/// AppKit moves windows out of the menu bar's area by default; this one belongs there.
private final class MenuBarWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

enum MenuBar {
    /// The frames of the menu bars on screen now, in AppKit coordinates: one per display that
    /// shows one.
    ///
    /// Taken from the window server's own menu bar windows, which have the exact height on every
    /// display (taller on notched ones). Only when none are found, as can happen at the very start
    /// of a login, it falls back to the gap above each screen's visible frame, about 1pt taller.
    static func frames() -> [NSRect] {
        let level = Int(CGWindowLevelForKey(.mainMenuWindow))
        let top = NSScreen.screens.first?.frame.maxY ?? 0 // CG coordinates are flipped from the primary screen's top
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let frames = info.compactMap { window -> NSRect? in
            guard window[kCGWindowLayer as String] as? Int == level,
                  window[kCGWindowOwnerName as String] as? String == "Window Server",
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bounds), r.height > 0, r.height < 100
            else { return nil }
            return NSRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height)
        }
        return frames.isEmpty ? NSScreen.screens.compactMap(visibleFrameGap) : frames
    }

    /// The strip above `screen`'s visible frame, or nil if it has no menu bar right now
    /// (a secondary screen when Displays have separate Spaces is off, or an auto-hiding menu bar).
    private static func visibleFrameGap(_ screen: NSScreen) -> NSRect? {
        let full = screen.frame
        let height = full.maxY - screen.visibleFrame.maxY
        guard height > 0 else { return nil }
        return NSRect(x: full.minX, y: full.maxY - height, width: full.width, height: height)
    }
}
