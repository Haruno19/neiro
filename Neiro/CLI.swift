import AppKit

@MainActor
enum CLI {
    static let label = "com.haru.neiro"
    static let agentPlist = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Library/LaunchAgents/\(label).plist")

    static let usage = """
        neiro: tints the menu bar on every display.

        usage:
          neiro                    run the tint (what starts at login)
          neiro color [#rrggbb]    show or set the color
          neiro opacity [0-1|%]    show or set the color's opacity
          neiro style [name]       show or set the blur: glass, frosted or none
          neiro status             show config, login item and running state
          neiro install            start now and at every login
          neiro uninstall          stop and remove from login

        config: ~/.config/neiro/config (a running neiro applies changes on save)

        """

    static func run(_ args: [String]) -> Int32 {
        switch (args.first ?? "", args.count) {
        case ("color", 1):
            print(Config.load().color.hex)
        case ("color", 2):
            guard let color = Config.RGB(hex: args[1]) else { return fail("not a hex color: \(args[1])") }
            return save("color", color.hex)
        case ("opacity", 1):
            print(format(Config.load().opacity))
        case ("opacity", 2):
            guard let opacity = Config.parseOpacity(args[1]) else { return fail("opacity must be 0 to 1, or 0% to 100%: \(args[1])") }
            return save("opacity", format(opacity))
        case ("style", 1):
            print(Config.load().style.rawValue)
        case ("style", 2):
            guard let style = Config.Style(rawValue: args[1].lowercased()) else {
                return fail("style must be one of: \(Config.Style.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            return save("style", style.rawValue)
        case ("status", 1):
            let config = Config.load()
            print("""
                config   \(Config.file.path)
                style    \(config.style.rawValue)
                color    \(config.color.hex)
                opacity  \(format(config.opacity))
                login    \(FileManager.default.fileExists(atPath: agentPlist.path) ? "installed" : "not installed")
                running  \(Lock.isHeld ? "yes" : "no")
                """)
        case ("install", 1):
            return install()
        case ("uninstall", 1):
            return uninstall()
        case ("help", _), ("-h", _), ("--help", _):
            print(usage, terminator: "")
        default:
            FileHandle.standardError.write(Data(usage.utf8))
            return 64
        }
        return 0
    }

    // MARK: Login item (a per-user LaunchAgent)

    private static func install() -> Int32 {
        guard let resolved = Bundle.main.executableURL?.resolvingSymlinksInPath().path else { return fail("can't find own executable") }
        let exe = homebrewStablePath(resolved) ?? resolved
        if exe.contains("/DerivedData/") || exe.contains("/build/") {
            print("note: registering the copy in a build folder. Move neiro.app to /Applications and run install from there to keep it.")
        }
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [exe],
            "RunAtLoad": true,
            "KeepAlive": ["SuccessfulExit": false], // restart after a crash, not after a clean exit
            "LimitLoadToSessionType": "Aqua",
        ]
        do {
            try FileManager.default.createDirectory(at: agentPlist.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: agentPlist, options: .atomic)
        } catch {
            return fail("can't write \(agentPlist.path): \(error.localizedDescription)")
        }
        Config.ensureFileExists()
        launchctl("bootout", "\(domain)/\(label)", quiet: true) // reload if it was already there
        guard launchctl("bootstrap", domain, agentPlist.path) == 0 else { return fail("launchctl bootstrap failed") }
        print("installed: running now and at every login (\(exe))")
        return 0
    }

    private static func uninstall() -> Int32 {
        launchctl("bootout", "\(domain)/\(label)", quiet: true)
        let existed = FileManager.default.fileExists(atPath: agentPlist.path)
        try? FileManager.default.removeItem(at: agentPlist)
        LegacyWallpapers.clean()
        print(existed ? "uninstalled" : "was not installed")
        return 0
    }

    /// A Homebrew install lives in a versioned folder (`<prefix>/Cellar/neiro/1.0/...`) that an upgrade
    /// deletes. `<prefix>/opt/neiro` always points at the current version, so the login item keeps working.
    private static func homebrewStablePath(_ path: String) -> String? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard let cellar = parts.lastIndex(of: "Cellar"), cellar + 3 < parts.count else { return nil }
        let stable = (parts[..<cellar] + ["opt", parts[cellar + 1]] + parts[(cellar + 3)...]).joined(separator: "/")
        return FileManager.default.isExecutableFile(atPath: stable) ? stable : nil
    }

    private static var domain: String { "gui/\(getuid())" }

    @discardableResult
    private static func launchctl(_ args: String..., quiet: Bool = false) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = args
        if quiet {
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
        }
        guard (try? process.run()) != nil else { return -1 }
        process.waitUntilExit()
        return process.terminationStatus
    }

    // MARK: Helpers

    private static func save(_ key: String, _ value: String) -> Int32 {
        do { try Config.set(key, to: value) } catch { return fail("can't write \(Config.file.path): \(error.localizedDescription)") }
        print("\(key) = \(value)")
        return 0
    }

    private static func format(_ x: Double) -> String {
        String(format: "%g", (x * 1000).rounded() / 1000)
    }

    private static func fail(_ message: String) -> Int32 {
        FileHandle.standardError.write(Data("neiro: \(message)\n".utf8))
        return 1
    }
}

/// Keeps a single instance running: two would stack their tints. The lock is released by the
/// kernel when the process exits, however it exits.
enum Lock {
    static let path = NSTemporaryDirectory() + "com.haru.neiro.lock"

    /// True if this process now holds the lock. The descriptor stays open for the process's lifetime.
    static func acquire() -> Bool {
        let fd = open(path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { return true } // can't lock: run anyway
        if flock(fd, LOCK_EX | LOCK_NB) == 0 { return true }
        close(fd)
        return false
    }

    static var isHeld: Bool {
        let fd = open(path, O_RDONLY)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        return flock(fd, LOCK_SH | LOCK_NB) != 0
    }
}
