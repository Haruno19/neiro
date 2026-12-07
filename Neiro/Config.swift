import Foundation

/// The tint settings, read from a plain `key = value` file at ~/.config/neiro/config.
struct Config: Equatable, Sendable {
    var color = RGB(r: 0, g: 0, b: 0)
    var opacity = 0.5
    var style = Style.glass

    /// What sits under the tint, standing in for the native menu bar background.
    enum Style: String, CaseIterable, Sendable {
        case glass   // Liquid Glass, the closest to the native background (macOS 26+, else frosted)
        case frosted // the classic blurred material
        case none    // no blur, the tint alone
    }

    struct RGB: Equatable, Sendable {
        var r, g, b: Double

        init(r: Double, g: Double, b: Double) { (self.r, self.g, self.b) = (r, g, b) }

        /// Accepts `#rrggbb`, `rrggbb`, `#rgb` or `rgb`.
        init?(hex: String) {
            var s = Substring(hex.trimmingCharacters(in: .whitespaces))
            if s.hasPrefix("#") { s = s.dropFirst() }
            if s.count == 3 { s = Substring(s.map { "\($0)\($0)" }.joined()) }
            guard s.count == 6, s.allSatisfy(\.isHexDigit), let v = UInt32(s, radix: 16) else { return nil }
            r = Double((v >> 16) & 0xFF) / 255
            g = Double((v >> 8) & 0xFF) / 255
            b = Double(v & 0xFF) / 255
        }

        var hex: String {
            func byte(_ x: Double) -> Int { Int((x * 255).rounded()) }
            return String(format: "#%02x%02x%02x", byte(r), byte(g), byte(b))
        }
    }

    // MARK: Files

    static let directory = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".config/neiro", isDirectory: true)
    static let file = directory.appendingPathComponent("config")

    static let template = """
        # neiro: menu bar tint. Saved changes apply right away.
        # style:   glass, frosted or none: the blur under the tint
        # color:   hex, #rrggbb or #rgb
        # opacity: of the color, 0.0 to 1.0, or a percentage such as 60%
        style = glass
        color = #000000
        opacity = 0.5

        """

    static func load() -> Config {
        var config = Config()
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return config }
        for line in text.split(whereSeparator: \.isNewline) {
            guard let (key, value) = entry(line) else { continue }
            switch key {
            case "color": if let c = RGB(hex: value) { config.color = c }
            case "opacity": if let o = parseOpacity(value) { config.opacity = o }
            case "style": if let s = Style(rawValue: value.lowercased()) { config.style = s }
            default: break
            }
        }
        return config
    }

    static func ensureFileExists() {
        guard !FileManager.default.fileExists(atPath: file.path) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? template.write(to: file, atomically: true, encoding: .utf8)
    }

    /// Sets one key in the file, keeping comments and every other line as they are.
    static func set(_ key: String, to value: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? template
        var lines = text.components(separatedBy: "\n")
        let matches = lines.indices.filter { entry(Substring(lines[$0]))?.key == key }
        if let first = matches.first {
            lines[first] = "\(key) = \(value)"
            for i in matches.dropFirst().reversed() { lines.remove(at: i) } // the last one would win otherwise
        } else {
            if lines.last == "" { lines.removeLast() }
            lines += ["\(key) = \(value)", ""]
        }
        try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    /// `0.6`, `60%` → 0.6. Nil when out of 0...1 or not a number.
    static func parseOpacity(_ text: String) -> Double? {
        var s = text.trimmingCharacters(in: .whitespaces)
        var scale = 1.0
        if s.hasSuffix("%") { s.removeLast(); scale = 100 }
        guard let v = Double(s), v.isFinite, (0...1).contains(v / scale) else { return nil }
        return v / scale
    }

    private static func entry(_ line: Substring) -> (key: String, value: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.hasPrefix("#"), let eq = trimmed.firstIndex(of: "=") else { return nil }
        let key = trimmed[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
        let value = trimmed[trimmed.index(after: eq)...].trimmingCharacters(in: CharacterSet(charactersIn: " \t\"'"))
        return (key, value)
    }
}
