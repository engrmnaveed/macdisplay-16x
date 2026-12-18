// The video maker behind scripts/video/make-video. It reads a scene list, voices or times
// each line of narration, lays renders of the app out on frames, and writes the video, its
// captions, its description with chapter times, a thumbnail and a storyboard. Every picture
// of the app comes from the render harness; this only places, scales and fades them, and
// draws words and the background around them.
//
//   video SCENES --app DIR --out DIR [--icon PNG] [--draft] [--storyboard] [--still S,S…] [--from SECONDS] [--until SECONDS]
//
// The scene list's format is described in scripts/video/README.md.
import AppKit
import AVFoundation
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import WebKit

// MARK: Small helpers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data(("make-video: " + message + "\n").utf8))
    exit(1)
}

func warn(_ message: String) {
    FileHandle.standardError.write(Data(("make-video: " + message + "\n").utf8))
}

func smooth(_ x: Double) -> Double {
    let t = min(max(x, 0), 1)
    return t * t * (3 - 2 * t)
}

func lerp(_ a: CGRect, _ b: CGRect, _ t: Double) -> CGRect {
    let t = CGFloat(t)
    return CGRect(x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
                  width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
}

func clock(_ seconds: Double, fraction: Bool = false) -> String {
    let whole = Int(seconds)
    if fraction {
        let ms = Int(((seconds - Double(whole)) * 1000).rounded())
        return String(format: "%02d:%02d:%02d,%03d", whole / 3600, (whole / 60) % 60, whole % 60, min(ms, 999))
    }
    return String(format: "%d:%02d", whole / 60, whole % 60)
}

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func loadImage(_ path: String) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fail("cannot read \(path)") }
    return image
}

func savePNG(_ image: CGImage, _ path: String) {
    guard let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fail("cannot write \(path)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fail("cannot write \(path)") }
}

@discardableResult
func run(_ tool: String, _ arguments: [String], quiet: Bool = false) -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = [tool] + arguments
    if quiet {
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
    }
    do { try process.run() } catch { fail("cannot run \(tool): \(error)") }
    process.waitUntilExit()
    return process.terminationStatus
}

/// A canvas with its origin at the top left, for words and pictures alike.
final class Canvas {
    let context: CGContext
    let size: CGSize

    init(_ size: CGSize) {
        self.size = size
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: Int(size.width) * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { fail("cannot make a canvas of \(size)") }
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .high
        self.context = context
    }

    func image() -> CGImage { context.makeImage()! }

    func draw(_ image: CGImage, in rect: CGRect, alpha: CGFloat = 1) {
        context.saveGState()
        context.setAlpha(alpha)
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }

    func words(_ text: NSAttributedString, in rect: CGRect) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        text.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        NSGraphicsContext.restoreGraphicsState()
    }

    func fill(_ rect: CGRect, _ fill: NSColor, radius: CGFloat = 0) {
        context.setFillColor(fill.cgColor)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }
}

func measure(_ text: NSAttributedString, width: CGFloat) -> CGSize {
    let box = text.boundingRect(with: CGSize(width: width, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading])
    return CGSize(width: ceil(box.width), height: ceil(box.height))
}

/// What words are for. Each can have a family, and a weight, of its own.
enum Role: String, CaseIterable { case headline, text, label }

/// The fonts the scene list names. One that comes from a file in the repository is read for
/// this run only: nothing is installed or registered, so no other app sees it.
enum Fonts {
    struct File {
        var family: String
        var base: CTFontDescriptor
        var data: Data
        var weight: ClosedRange<Int>     // a variable font's range; one weight otherwise
        var optical: ClosedRange<CGFloat>?
    }

    static var files: [File] = []
    /// The family of a role, and the weight the scene list names for it, if any.
    static var faces: [Role: (family: String, weight: Int?)] = [:]
    static let weights: [(NSFont.Weight, Int)] = [(.black, 900), (.heavy, 800), (.bold, 700), (.semibold, 600), (.medium, 500), (.regular, 400), (.light, 300)]

    static func load(_ path: String, line: Int) {
        let relative = Renders.checkTracked(path, kind: "font")
        guard [".ttf", ".otf"].contains(where: { relative.lowercased().hasSuffix($0) }) else { fail("line \(line): a font file is a .ttf or .otf") }
        let url = URL(fileURLWithPath: relative)
        guard let data = try? Data(contentsOf: url), let base = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first else {
            fail("line \(line): cannot read the font \(relative)")
        }
        let font = CTFontCreateWithFontDescriptor(base, 20, nil)
        let own = weightClass(font)
        files.append(File(family: CTFontCopyFamilyName(font) as String, base: base, data: data,
                          weight: axis(font, "wght").map { Int($0.lowerBound)...Int($0.upperBound) } ?? own...own, optical: axis(font, "opsz")))
    }

    static func tag(_ name: String) -> Int { name.utf8.reduce(0) { $0 << 8 | Int($1) } }

    static func axis(_ font: CTFont, _ name: String) -> ClosedRange<CGFloat>? {
        for axis in CTFontCopyVariationAxes(font) as? [[CFString: Any]] ?? [] where axis[kCTFontVariationAxisIdentifierKey] as? Int == tag(name) {
            if let low = axis[kCTFontVariationAxisMinimumValueKey] as? CGFloat, let high = axis[kCTFontVariationAxisMaximumValueKey] as? CGFloat { return low...high }
        }
        return nil
    }

    /// The weight the font's own OS/2 table gives, 100 to 900.
    static func weightClass(_ font: CTFont) -> Int {
        guard let table = CTFontCopyTable(font, CTFontTableTag(tag("OS/2")), []) as Data?, table.count > 5 else { return 400 }
        return Int(table[4]) << 8 | Int(table[5])
    }

    static func family(_ name: String) -> [File] { files.filter { $0.family.caseInsensitiveCompare(name) == .orderedSame } }

    /// The weights an installed family has.
    static func installed(_ name: String) -> [(weight: Int, name: String)] {
        (NSFontManager.shared.availableMembers(ofFontFamily: name) ?? []).compactMap { member in
            guard let face = member.first as? String, let traits = member.last as? Int, traits & Int(NSFontTraitMask.italicFontMask.rawValue) == 0, let font = NSFont(name: face, size: 20) else { return nil }
            return (weightClass(font as CTFont), face)
        }
    }

    /// Gives a role its family. A named weight the family does not have stops the run, so the
    /// weight in the scene list is always the one drawn.
    static func set(_ role: Role, _ name: String, weight: Int?) {
        let own = family(name)
        guard !own.isEmpty || NSFontManager.shared.availableMembers(ofFontFamily: name) != nil else {
            return warn("the font family \(name) is in no font-file and not installed; the system font is used")
        }
        if let weight {
            let ranges = own.isEmpty ? installed(name).map { $0.weight...$0.weight } : own.map(\.weight)
            guard ranges.contains(where: { $0.contains(weight) }) else {
                let list = Set(ranges).sorted { $0.lowerBound < $1.lowerBound }.map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound) to \($0.upperBound)" }
                fail("\(name) has no weight \(weight); it has \(list.joined(separator: ", "))")
            }
        }
        faces[role] = (name, weight)
    }

    /// The font for a role, or nil for the ways the tool had before: a family without a file or a named weight, or the system font.
    static func font(_ role: Role, _ size: CGFloat, _ weight: NSFont.Weight) -> NSFont? {
        guard let face = faces[role] else { return nil }
        let own = family(face.family)
        let wanted = face.weight ?? weights.first { weight.rawValue >= $0.0.rawValue - 0.01 }?.1 ?? 200
        if own.isEmpty {
            return face.weight.flatMap { named in installed(face.family).first { $0.weight == named } }.flatMap { NSFont(name: $0.name, size: size) }
        }
        func distance(_ file: File) -> Int { abs(min(max(wanted, file.weight.lowerBound), file.weight.upperBound) - wanted) }
        let file = own.min { distance($0) < distance($1) }!
        guard file.weight.count > 1 else { return CTFontCreateWithFontDescriptor(file.base, size, nil) as NSFont }
        var values: [Int: CGFloat] = [tag("wght"): CGFloat(min(max(wanted, file.weight.lowerBound), file.weight.upperBound))]
        if let optical = file.optical { values[tag("opsz")] = min(max(size, optical.lowerBound), optical.upperBound) }
        let varied = CTFontDescriptorCreateCopyWithAttributes(file.base, [kCTFontVariationAttribute: values] as CFDictionary)
        return CTFontCreateWithFontDescriptor(varied, size, nil) as NSFont
    }

    /// The font files an SVG names, by family.
    static func named(in svg: String) -> [File] { files.filter { svg.contains($0.family) } }

    /// WebKit draws in a process of its own, where a font registered here is not found; a font
    /// in the page itself is. So the page carries the files the SVG names.
    static func css(_ files: [File]) -> String {
        files.map { file in
            let range = file.weight.count > 1 ? "\(file.weight.lowerBound) \(file.weight.upperBound)" : "\(file.weight.lowerBound)"
            return "@font-face{font-family:'\(file.family)';src:url(data:font/ttf;base64,\(file.data.base64EncodedString()));font-weight:\(range)}"
        }.joined()
    }
}

func textFont(_ size: CGFloat, _ weight: NSFont.Weight, _ role: Role) -> NSFont {
    if let font = Fonts.font(role, size, weight) { return font }
    if let textFamily = Fonts.faces[role]?.family {
        let steps: [(NSFont.Weight, Int)] = [(.black, 12), (.heavy, 11), (.bold, 9), (.semibold, 8), (.medium, 6), (.regular, 5), (.light, 4)]
        let wanted = steps.first(where: { weight.rawValue >= $0.0.rawValue - 0.01 })?.1 ?? 3
        if let font = NSFontManager.shared.font(withFamily: textFamily, traits: [], weight: wanted, size: size) { return font }
    }
    return NSFont.systemFont(ofSize: size, weight: weight)
}

func hexColor(_ text: String) -> NSColor? {
    let digits = text.hasPrefix("#") ? String(text.dropFirst()) : text
    guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else { return nil }
    let rgb = digits.count == 8 ? value >> 8 : value
    let alpha = digits.count == 8 ? CGFloat(value & 0xFF) / 255 : 1
    return color(UInt32(rgb), alpha)
}

func styled(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor, role: Role = .text, mono: Bool = false,
            align: NSTextAlignment = .left, kern: CGFloat = 0, lineHeight: CGFloat = 1.12, accent: NSColor? = nil) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = align
    paragraph.lineHeightMultiple = lineHeight
    let font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : textFont(size, weight, role)
    let result = NSMutableAttributedString()
    // *Words between stars* take the accent color.
    for (index, part) in text.components(separatedBy: "*").enumerated() {
        let tint = (index % 2 == 1 && accent != nil) ? accent! : color
        result.append(NSAttributedString(string: part, attributes: [.font: font, .foregroundColor: tint, .paragraphStyle: paragraph, .kern: kern]))
    }
    return result
}

// MARK: The scene list

struct Scene {
    var line: Int
    var kind = "show"            // title, show, play, row, card, quote, number, fault, end
    var parts: [String] = []     // the line that started it, split at " | "
    var title = ""
    var subtitle = ""
    var pictures: [String] = []
    var motion = ""
    var fps = 24.0
    var focus: [CGRect] = []
    var code: [String] = []
    var head = ""
    var lines: [String] = []
    var chapter = ""             // the chapter this scene starts, if any
    var kicker = ""              // the chapter it belongs to
    var ownKicker = ""           // a kicker of its own, over the chapter's
    var caption = ""             // shown for the whole scene
    var seconds = 0.0            // its length exactly, when set
    var figures: [(value: String, label: String)] = []
    var cues: [String] = []
    var hold = 0.0
    var note = ""
    var start = 0.0
    var duration = 0.0
    var cueTimes: [(start: Double, length: Double)] = []
    var motionStart = 0.0
}

struct Video {
    var name = ""
    var size = CGSize(width: 1920, height: 1080)
    var look = "dark"
    var fps = 30.0
    var voice = "none"           // none, say, files
    var voiceName = ""
    var voiceRate = 180
    var voiceFolder = ""
    var voiceModel = ""          // voice ollama MODEL [VOICE]
    var captions = "burn"        // burn, file
    var brand = ""
    var pronounce: [(String, String)] = []
    var thumbnail: (picture: String, focus: CGRect?, at: CGRect?, text: String)?
    var thumbnailBackground = ""
    var fade = 0.4
    var colors: [String: [NSColor]] = [:]
    var fonts: [(role: Role?, family: String, weight: Int?)] = []
    var backgroundPicture = ""
    var icon = ""
    var scenes: [Scene] = []
    var directory = URL(fileURLWithPath: ".")

    var vertical: Bool { size.height > size.width }
}

func parse(_ url: URL) -> Video {
    guard let text = try? String(contentsOf: url, encoding: .utf8) else { fail("cannot read \(url.path)") }
    var video = Video()
    video.name = url.deletingPathExtension().lastPathComponent
    video.directory = url.deletingLastPathComponent()
    var scene: Scene?
    var pendingChapter = ""
    var kicker = ""
    func close() {
        if let done = scene { video.scenes.append(done) }
        scene = nil
    }
    func numbers(_ words: [Substring], _ line: Int) -> CGRect {
        let values = words.compactMap { Double($0) }
        guard values.count == 4 else { fail("line \(line): a rectangle is X Y WIDTH HEIGHT, in points") }
        return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
    }
    for (offset, raw) in text.components(separatedBy: .newlines).enumerated() {
        let number = offset + 1
        var line = raw.trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("#") || line.isEmpty { continue }
        if let hash = line.range(of: "  #") { line = String(line[..<hash.lowerBound]).trimmingCharacters(in: .whitespaces) }
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        let key = parts[0]
        let rest = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        let words = rest.split(separator: " ")
        func needScene() -> Scene {
            guard let current = scene else { fail("line \(number): '\(key)' needs a scene before it") }
            return current
        }
        switch key {
        case "size":
            let sides = rest.split(separator: "x").compactMap { Double($0) }
            guard sides.count == 2 else { fail("line \(number): size is WIDTHxHEIGHT") }
            video.size = CGSize(width: sides[0], height: sides[1])
        case "look":
            guard ["light", "dark"].contains(rest) else { fail("line \(number): look is light or dark") }
            video.look = rest
        case "fps":
            video.fps = Double(rest) ?? 30
        case "voice":
            let kind = words.first.map(String.init) ?? "none"
            video.voice = kind
            switch kind {
            case "say":
                // voice say NAME [RATE]; a name may have spaces, the rate is a number at the end.
                var name = Array(words.dropFirst())
                if let last = name.last, let rate = Int(last) { video.voiceRate = rate; name.removeLast() }
                video.voiceName = name.joined(separator: " ")
            case "files":
                video.voiceFolder = words.dropFirst().joined(separator: " ")
            case "ollama":
                // voice ollama MODEL:TAG [VOICE]: the exact tag, so a clip is spoken by one model only.
                guard words.count >= 2, words.count <= 3 else { fail("line \(number): voice ollama MODEL:TAG [VOICE]") }
                let model = String(words[1])
                let tag = model.split(separator: ":").last.map(String.init) ?? ""
                guard model.contains(":"), !tag.isEmpty, tag != "latest" else {
                    fail("line \(number): name the model's exact tag, such as phonon:31m-en, never latest")
                }
                video.voiceModel = model
                video.voiceName = words.count == 3 ? String(words[2]) : ""
            case "none":
                break
            default:
                fail("line \(number): voice is none, say NAME [RATE], files FOLDER, or ollama MODEL:TAG [VOICE]")
            }
        case "captions":
            guard ["burn", "file"].contains(rest) else { fail("line \(number): captions is burn or file") }
            video.captions = rest
        case "brand":
            video.brand = rest
        case "pronounce":
            let pair = rest.components(separatedBy: " = ")
            guard pair.count == 2 else { fail("line \(number): pronounce WRITTEN = SPOKEN") }
            video.pronounce.append((pair[0], pair[1]))
        case "thumbnail":
            // thumbnail PICTURE [X Y W H] [at X Y WIDTH] [| TEXT]
            let halves = rest.components(separatedBy: " |")
            let text = halves.count > 1 ? halves[1].trimmingCharacters(in: .whitespaces) : ""
            let placed = halves[0].components(separatedBy: " at ")
            let head = placed[0].split(separator: " ")
            guard head.count == 1 || head.count == 5 else { fail("line \(number): thumbnail PICTURE [X Y W H] [at X Y WIDTH] [| TEXT]") }
            var at: CGRect?
            if placed.count > 1 {
                let values = placed[1].split(separator: " ").compactMap { Double($0) }
                guard values.count == 3 else { fail("line \(number): at X Y WIDTH, in pixels of the thumbnail") }
                at = CGRect(x: values[0], y: values[1], width: values[2], height: 0)
            }
            video.thumbnail = (String(head[0]), head.count == 5 ? numbers(Array(head.dropFirst()), number) : nil, at, text)
        case "fade":
            guard let value = Double(rest) else { fail("line \(number): fade SECONDS") }
            video.fade = value
        case "font-file":
            Fonts.load(rest, line: number)
        case "font", "font-headline", "font-text", "font-label":
            // FAMILY [WEIGHT]: the weight is the last word, 100 to 900.
            var family = words.map(String.init)
            var weight: Int?
            if key != "font", family.count > 1, let value = Int(family.last!), (1...1000).contains(value) {
                weight = value
                family.removeLast()
            }
            guard !family.isEmpty else { fail("line \(number): \(key) FAMILY\(key == "font" ? "" : " [WEIGHT]")") }
            video.fonts.append((Role(rawValue: String(key.dropFirst(5))), family.joined(separator: " "), weight))
        case "background-picture":
            video.backgroundPicture = rest
        case "icon":
            video.icon = rest
        case "color":
            let names = ["background", "glow", "surface", "line", "text", "muted", "accent", "fault", "caption"]
            guard let name = words.first.map(String.init), names.contains(name) else { fail("line \(number): color is one of \(names.joined(separator: ", ")), then #RRGGBB or #RRGGBBAA") }
            let colors = words.dropFirst().map { hexColor(String($0)) }
            guard !colors.isEmpty, colors.allSatisfy({ $0 != nil }) else { fail("line \(number): colors are #RRGGBB or #RRGGBBAA") }
            video.colors[name] = colors.compactMap { $0 }
        case "thumbnail-background":
            video.thumbnailBackground = rest
        case "chapter":
            close()
            pendingChapter = rest
            kicker = rest
        case "title", "show", "play", "card", "row", "quote", "number", "fault", "end":
            close()
            var next = Scene(line: number, kind: key, chapter: pendingChapter, kicker: kicker)
            next.parts = rest.isEmpty ? [] : rest.components(separatedBy: " | ")
            pendingChapter = ""
            switch key {
            case "title":
                let halves = rest.components(separatedBy: " | ")
                next.title = halves[0]
                next.subtitle = halves.count > 1 ? halves[1] : ""
            case "show", "row":
                next.pictures = words.map(String.init)
                guard !next.pictures.isEmpty else { fail("line \(number): \(key) needs a picture") }
                if key == "row", next.pictures.count > 3 { fail("line \(number): row takes one to three pictures") }
            case "quote", "fault":
                guard !next.parts.isEmpty else { fail("line \(number): \(key) LABEL | TEXT") }
            case "play":
                guard let first = words.first else { fail("line \(number): play needs a motion") }
                next.motion = String(first)
                if words.count > 1, let fps = Double(words[1]) { next.fps = fps }
            default:
                break
            }
            scene = next
        case "focus":
            var current = needScene()
            current.focus.append(numbers(words, number))
            scene = current
        case "code":
            var current = needScene()
            current.code.append(rest)
            scene = current
        case "head":
            var current = needScene()
            current.head = rest
            scene = current
        case "line":
            var current = needScene()
            current.lines.append(rest)
            scene = current
        case "say":
            var current = needScene()
            current.cues.append(rest)
            scene = current
        case "hold":
            var current = needScene()
            current.hold = Double(rest) ?? 0
            scene = current
        case "seconds":
            var current = needScene()
            guard let value = Double(rest), value > 0 else { fail("line \(number): seconds is a number") }
            current.seconds = value
            scene = current
        case "kicker":
            var current = needScene()
            current.ownKicker = rest
            scene = current
        case "caption":
            var current = needScene()
            current.caption = rest
            scene = current
        case "figure":
            var current = needScene()
            let pair = rest.components(separatedBy: " | ")
            current.figures.append((pair[0], pair.count > 1 ? pair[1] : ""))
            if current.figures.count > 3 { fail("line \(number): a number scene takes one to three figures") }
            scene = current
        case "note":
            var current = needScene()
            current.note = rest
            scene = current
        default:
            fail("line \(number): unknown word '\(key)'")
        }
    }
    close()
    if video.scenes.isEmpty { fail("\(url.path) has no scenes") }
    // `font` is for every role; a role's own line comes over it, wherever the two stand.
    if let all = video.fonts.last(where: { $0.role == nil }) {
        for role in Role.allCases where !video.fonts.contains(where: { $0.role == role }) { Fonts.set(role, all.family, weight: nil) }
    }
    for font in video.fonts { if let role = font.role { Fonts.set(role, font.family, weight: font.weight) } }
    return video
}

// MARK: Renders of the app

struct Entry: Decodable {
    var id: String
    var group: String
    var width: Double
    var files: [String: String]
}

/// Says when WebKit has loaded a page.
final class SVGPage: NSObject, WKNavigationDelegate {
    var done = false
    var failed = false

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { done = true }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { done = true; failed = true }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { done = true; failed = true }
}

final class Renders {
    let folders: [URL]
    var entries: [String: (entry: Entry, folder: URL)] = [:]
    var groups: [String: [String]] = [:]
    var cache: [String: CGImage] = [:]
    let look: String

    init(app: URL, look: String) {
        self.look = look
        folders = [app.appendingPathComponent("surfaces"), app.appendingPathComponent("motion")]
        for folder in folders {
            let index = folder.appendingPathComponent("index.json")
            guard let data = try? Data(contentsOf: index) else { continue }
            guard let list = try? JSONDecoder().decode([Entry].self, from: data) else { fail("cannot read \(index.path)") }
            for entry in list {
                entries[entry.id] = (entry, folder)
                groups[entry.group, default: []].append(entry.id)
            }
        }
        if entries.isEmpty { fail("no renders in \(app.path). Run make-video with --fresh") }
    }

    /// A picture file, such as a diagram, rather than a render: its name ends in .svg, .png or .jpg.
    static func isFile(_ name: String) -> Bool {
        [".svg", ".png", ".jpg", ".jpeg"].contains { name.lowercased().hasSuffix($0) }
    }

    /// Where SVGs are kept once drawn: renders/video/NAME/pictures/.
    var pictures: URL?

    /// A picture file, taken at two pixels a point. A PNG or JPEG is used as it is. An SVG is
    /// drawn by WebKit at the pixels its width and height give, once: the PNG is kept in
    /// `pictures` and drawn again only when the SVG is newer.
    func file(_ path: String) -> (image: CGImage, scale: CGFloat) {
        if let image = cache[path] { return (image, 2) }
        let relative = Renders.checkTracked(path)
        var image: CGImage
        if path.lowercased().hasSuffix(".svg") {
            // Drawn again with another version of a font it names, too.
            let fonts = Fonts.named(in: (try? String(contentsOfFile: path, encoding: .utf8)) ?? "")
            let mark = fonts.isEmpty ? "" : "-" + SHA256.hash(data: fonts.reduce(Data()) { $0 + $1.data }).prefix(4).map { String(format: "%02x", $0) }.joined()
            let kept = pictures?.appendingPathComponent(relative.replacingOccurrences(of: "/", with: "-") + mark + ".png")
            let changed = { (url: URL) in (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
            if let kept, FileManager.default.fileExists(atPath: kept.path), changed(kept) >= changed(URL(fileURLWithPath: path)) {
                image = loadImage(kept.path)
            } else {
                image = Renders.drawSVG(path)
                if let kept {
                    try? FileManager.default.createDirectory(at: kept.deletingLastPathComponent(), withIntermediateDirectories: true)
                    savePNG(image, kept.path)
                }
            }
        } else {
            image = loadImage(path)
        }
        cache[path] = image
        return (image, 2)
    }

    /// A picture file must be in the repository and tracked by git (added counts), so that a
    /// video is made from the repository's files alone.
    @discardableResult
    static func checkTracked(_ path: String, kind: String = "picture") -> String {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).resolvingSymlinksInPath().path
        let full = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
        guard full.hasPrefix(root + "/") else { fail("\(path) is outside the repository; a \(kind) file must be in it") }
        guard FileManager.default.fileExists(atPath: full) else { fail("no \(kind) at \(path)") }
        let relative = String(full.dropFirst(root.count + 1))
        guard run("git", ["ls-files", "--error-unmatch", "--", relative], quiet: true) == 0 else {
            fail("\(relative) is not tracked by git; add it first")
        }
        return relative
    }

    /// Draws an SVG through WebKit, in this process, on a transparent page, at the pixels its
    /// width and height give. Whatever sips draws comes out the same; stylesheets, the system
    /// font with its weights, tspan colors and markers work as well. Nothing it names outside
    /// itself is loaded.
    static func drawSVG(_ path: String) -> CGImage {
        let url = URL(fileURLWithPath: path)
        guard var text = try? String(contentsOf: url, encoding: .utf8), let measured = NSImage(contentsOf: url), measured.size.width > 0 else {
            fail("cannot read the SVG \(path)")
        }
        for pattern in ["<\\?xml[^>]*\\?>", "<!DOCTYPE[^>]*>"] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        let size = measured.size
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        let web = WKWebView(frame: CGRect(origin: .zero, size: size))
        web.setValue(false, forKey: "drawsBackground")
        window.contentView = web
        let page = SVGPage()
        web.navigationDelegate = page
        let style = "html,body{margin:0;padding:0;background:transparent;overflow:hidden}body>svg{display:block;width:\(Int(size.width))px;height:\(Int(size.height))px}"
        let fonts = Fonts.named(in: text)
        web.loadHTMLString("<!doctype html><html><head><meta charset=\"utf-8\"><style>\(Fonts.css(fonts))\(style)</style></head><body>\(text)</body></html>", baseURL: nil)
        let deadline = Date().addingTimeInterval(30)
        while !page.done, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        guard page.done, !page.failed else { fail("WebKit did not draw \(path)") }
        if !fonts.isEmpty {
            var loaded: Bool?
            web.callAsyncJavaScript("await Promise.all([...document.fonts].map(f => f.load())); await document.fonts.ready; return true", arguments: [:], in: nil, in: .page) { result in
                if case .success = result { loaded = true } else { loaded = false }
            }
            while loaded == nil, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
            guard loaded == true else { fail("WebKit could not read a font that \(path) names: \(fonts.map(\.family).joined(separator: ", "))") }
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let configuration = WKSnapshotConfiguration()
        configuration.rect = CGRect(origin: .zero, size: size)
        configuration.snapshotWidth = NSNumber(value: Double(size.width))
        var snapshot: NSImage?
        var finished = false
        web.takeSnapshot(with: configuration) { image, _ in
            snapshot = image
            finished = true
        }
        while !finished, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        guard let snapshot else { fail("WebKit did not draw \(path)") }
        // Its own pixels, whatever the scale of the screen.
        let canvas = Canvas(size)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas.context, flipped: true)
        snapshot.draw(in: CGRect(origin: .zero, size: canvas.size), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        window.close()
        return canvas.image()
    }

    /// A picture by id, in the video's look, or in another with ID@light or ID@dark; or a
    /// picture file by its path from the repository.
    func picture(_ name: String) -> (image: CGImage, scale: CGFloat) {
        if Renders.isFile(name) { return file(name) }
        var name = name
        for folder in ["surfaces/", "motion/"] where name.hasPrefix(folder) { name.removeFirst(folder.count) }
        let parts = name.split(separator: "@").map(String.init)
        let id = parts[0]
        let wanted = parts.count > 1 ? parts[1] : look
        guard let found = entries[id] else { fail("no render named \(id)") }
        guard let file = found.entry.files[wanted] else { fail("\(id) has no \(wanted) picture") }
        let path = found.folder.appendingPathComponent(file).path
        let image = cache[path] ?? loadImage(path)
        cache[path] = image
        return (image, CGFloat(image.width) / CGFloat(found.entry.width))
    }

    func motion(_ name: String) -> [String] {
        guard let frames = groups[name], !frames.isEmpty else { fail("no motion named \(name)") }
        return frames.sorted()
    }

    func check(_ video: Video) {
        for scene in video.scenes {
            for name in scene.pictures { _ = picture(name) }
            if !scene.motion.isEmpty { _ = motion(scene.motion) }
        }
        if let thumbnail = video.thumbnail { _ = picture(thumbnail.picture) }
        for path in [video.thumbnailBackground, video.backgroundPicture] where !path.isEmpty { _ = picture(path) }
    }
}

// MARK: Narration and timing

let lead = 0.5, gap = 0.35, tail = 0.8

/// A speech model in the Ollama that is already running here. The tool never starts Ollama
/// and never pulls a model: it asks the running server first, and stops when it cannot.
enum Ollama {
    static var checked = false

    /// OLLAMA_HOST as the ollama command reads it, 127.0.0.1:11434 by default.
    static var host: String {
        var value = ProcessInfo.processInfo.environment["OLLAMA_HOST"] ?? ""
        if value.isEmpty { value = "127.0.0.1:11434" }
        if !value.contains("://") { value = "http://" + value }
        if let url = URL(string: value), url.port == nil { value += ":11434" }
        return value
    }

    static func request(_ path: String, body: [String: Any]? = nil) -> (status: Int, json: [String: Any])? {
        guard let url = URL(string: host + path) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 5)
        if let body {
            request.httpMethod = "POST"
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        var result: (Int, [String: Any])?
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            if let response = response as? HTTPURLResponse {
                let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
                result = (response.statusCode, json)
            }
            done.signal()
        }.resume()
        done.wait()
        return result
    }

    /// Stops with one sentence when Ollama is not running, or has not the model, the speech or the voice.
    static func check(model: String, voice: String) {
        if checked { return }
        guard request("/api/version") != nil else {
            fail("Ollama is not running at \(host); start it yourself, the tool does not.")
        }
        guard let shown = request("/api/show", body: ["model": model]), shown.status == 200 else {
            fail("Ollama has no model \(model); the tool does not download it.")
        }
        let capabilities = shown.json["capabilities"] as? [String] ?? []
        guard capabilities.contains("speech") else { fail("\(model) in Ollama is not a speech model.") }
        let voices = shown.json["voices"] as? [String] ?? []
        if !voice.isEmpty, !voices.isEmpty, !voices.contains(voice) {
            fail("\(model) has no voice \(voice); it has \(voices.joined(separator: ", ")).")
        }
        checked = true
    }

    /// How long one line may take. The longest line measured, 399 letters and 24 s of speech,
    /// took under half a second with the model loaded; this leaves room for loading it.
    static let limit: TimeInterval = 60

    enum Outcome { case spoken, timedOut, failed(String) }

    /// Speaks cue NUMBER into FILE. A line that runs out of time is stopped and tried once more;
    /// a second time, or any other failure, stops the run with a sentence that names the line.
    static func speak(_ text: String, number: Int, model: String, voice: String, to file: URL) {
        let opening = text.split(separator: " ").prefix(6).joined(separator: " ")
        for attempt in 1...2 {
            switch once(text, model: model, voice: voice, to: file) {
            case .spoken:
                return
            case .failed(let reason):
                fail(String(format: "ollama could not speak line %02d (\u{201C}%@\u{2026}\u{201D}): %@", number, opening, reason))
            case .timedOut where attempt == 1:
                warn(String(format: "line %02d took over %d s in ollama; stopped it, trying once more", number, Int(limit)))
            case .timedOut:
                fail(String(format: "ollama took over %d s twice on line %02d (\u{201C}%@\u{2026}\u{201D}); stopped it, and kept nothing for that line.", Int(limit), number, opening))
            }
        }
    }

    /// `ollama run MODEL [--voice VOICE] -- TEXT < /dev/null`, its WAV on standard output; `--`
    /// keeps a line that starts with a dash from being read as a flag. A run that outlasts
    /// `limit` is stopped, and its file removed.
    static func once(_ text: String, model: String, voice: String, to file: URL) -> Outcome {
        let errorsFile = file.appendingPathExtension("err")
        try? FileManager.default.removeItem(at: file)
        FileManager.default.createFile(atPath: file.path, contents: nil)
        FileManager.default.createFile(atPath: errorsFile.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: errorsFile) }
        guard let output = try? FileHandle(forWritingTo: file), let errors = try? FileHandle(forWritingTo: errorsFile) else {
            fail("cannot write \(file.path)")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["ollama", "run", model] + (voice.isEmpty ? [] : ["--voice", voice]) + ["--", text]
        // ollama run reads standard input when it is not a terminal and waits for it to end:
        // with an input left open, as a background job may have, it waits for ever.
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = errors
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        do { try process.run() } catch { fail("cannot run ollama: \(error)") }
        if ended.wait(timeout: .now() + limit) == .timedOut {
            process.terminate()
            if ended.wait(timeout: .now() + 3) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = ended.wait(timeout: .now() + 3)
            }
            try? output.close()
            try? FileManager.default.removeItem(at: file)
            return .timedOut
        }
        try? output.close()
        try? errors.close()
        let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        guard process.terminationStatus == 0, size > 44 else {
            try? FileManager.default.removeItem(at: file)
            let said = (try? String(contentsOf: errorsFile, encoding: .utf8)) ?? ""
            return .failed(said.split(separator: "\n").last.map(String.init) ?? "no sound came back")
        }
        return .spoken
    }
}

final class Voice {
    let video: Video
    let folder: URL
    /// With --draft nothing is spoken: a line without a kept take is timed by its length.
    let draft: Bool
    var unspoken: Set<Int> = []
    var clips: [URL?] = []

    init(_ video: Video, out: URL, draft: Bool) {
        self.video = video
        self.draft = draft
        folder = out.appendingPathComponent("voice")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func spoken(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "*", with: "")
        for (written, said) in video.pronounce { result = result.replacingOccurrences(of: written, with: said) }
        return result
    }

    /// The narration for cue NUMBER, as a 48 kHz mono WAV, or nil to time it for reading.
    func clip(_ text: String, number: Int) -> URL? {
        switch video.voice {
        case "say":
            let line = spoken(text)
            let key = SHA256.hash(data: Data("\(video.voiceName)|\(video.voiceRate)|\(line)".utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
            let wav = folder.appendingPathComponent("\(key).wav")
            if FileManager.default.fileExists(atPath: wav.path) { return wav }
            let words = folder.appendingPathComponent("\(key).txt")
            let aiff = folder.appendingPathComponent("\(key).aiff")
            try? Data(line.utf8).write(to: words)
            guard run("say", ["-v", video.voiceName, "-r", String(video.voiceRate), "-f", words.path, "-o", aiff.path]) == 0 else {
                fail("say could not use the voice \(video.voiceName). `say -v '?'` lists the voices")
            }
            convert(aiff, to: wav)
            try? FileManager.default.removeItem(at: aiff)
            try? FileManager.default.removeItem(at: words)
            return wav
        case "files":
            let base = URL(fileURLWithPath: video.voiceFolder)
            for ext in ["wav", "m4a", "aiff", "mp3", "caf"] {
                let file = base.appendingPathComponent(String(format: "%02d.", number) + ext)
                guard FileManager.default.fileExists(atPath: file.path) else { continue }
                let wav = folder.appendingPathComponent(String(format: "recorded-%02d.wav", number))
                convert(file, to: wav)
                return wav
            }
            warn(String(format: "no recording %02d in %@; timed for reading instead", number, base.path))
            return nil
        case "ollama":
            let line = spoken(text)
            let key = SHA256.hash(data: Data("ollama|\(video.voiceModel)|\(video.voiceName)|\(line)".utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
            let wav = folder.appendingPathComponent("\(key).wav")
            if FileManager.default.fileExists(atPath: wav.path) { return wav }
            if draft {
                unspoken.insert(number)
                return nil
            }
            Ollama.check(model: video.voiceModel, voice: video.voiceName)
            let spokenFile = folder.appendingPathComponent("\(key).ollama.wav")
            Ollama.speak(line, number: number, model: video.voiceModel, voice: video.voiceName, to: spokenFile)
            convert(spokenFile, to: wav)
            try? FileManager.default.removeItem(at: spokenFile)
            return wav
        default:
            return nil
        }
    }

    /// Writes OUTPUT under a temporary name and moves it into place when it is complete, so a
    /// stopped run never leaves half a clip where a kept one would be found.
    func convert(_ input: URL, to output: URL) {
        let part = output.appendingPathExtension("part")
        try? FileManager.default.removeItem(at: part)
        guard run("afconvert", ["-f", "WAVE", "-d", "LEF32@48000", "-c", "1", input.path, part.path]) == 0 else {
            try? FileManager.default.removeItem(at: part)
            fail("afconvert could not read \(input.path)")
        }
        try? FileManager.default.removeItem(at: output)
        do { try FileManager.default.moveItem(at: part, to: output) } catch { fail("cannot write \(output.path): \(error)") }
    }

    static func length(_ url: URL) -> Double {
        guard let file = try? AVAudioFile(forReading: url) else { fail("cannot read \(url.path)") }
        return Double(file.length) / file.fileFormat.sampleRate
    }

    /// The length of a line nobody has spoken yet: 15.2 letters a second, measured over the
    /// 37 lines of the guide's first narrated cut.
    func guess(_ text: String) -> Double {
        max(1.0, Double(spoken(text).count) / 15.2)
    }

    /// Reading time for captions alone: about 150 words a minute, never under 1.6 seconds.
    static func reading(_ text: String) -> Double {
        max(1.6, Double(text.split(separator: " ").count) / 2.5 + 0.3)
    }
}

func time(_ video: inout Video, voice: Voice, renders: Renders) {
    var clock = 0.0
    var number = 0
    for index in video.scenes.indices {
        var scene = video.scenes[index]
        scene.start = clock
        var at = lead
        if !scene.motion.isEmpty {
            scene.motionStart = lead
        }
        for cue in scene.cues {
            number += 1
            let clip = voice.clip(cue, number: number)
            voice.clips.append(clip)
            let length = clip.map(Voice.length) ?? (voice.unspoken.contains(number) ? voice.guess(cue) : Voice.reading(cue))
            scene.cueTimes.append((clock + at, length))
            at += length + gap
        }
        var length = scene.cues.isEmpty ? lead + tail : at - gap + tail
        if !scene.motion.isEmpty {
            let frames = Double(renders.motion(scene.motion).count)
            length = max(length, scene.motionStart + frames / scene.fps + tail + 0.6)
        }
        if scene.seconds > 0 {
            if length > scene.seconds + 0.05, !scene.cues.isEmpty {
                warn("line \(scene.line): its narration needs \(String(format: "%.1f", length)) s, and the scene has \(scene.seconds)")
            }
            scene.duration = scene.seconds
        } else {
            scene.duration = max(length, scene.hold, 2.0)
        }
        clock += scene.duration
        video.scenes[index] = scene
    }
}

func writeVoice(_ video: Video, voice: Voice, to url: URL, until: Double) {
    let rate = 48_000.0
    let total = Int(until * rate)
    var samples = [Float](repeating: 0, count: total)
    var number = 0
    for scene in video.scenes {
        for (start, _) in scene.cueTimes {
            defer { number += 1 }
            guard let clip = voice.clips[number], let file = try? AVAudioFile(forReading: clip, commonFormat: .pcmFormatFloat32, interleaved: false),
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { continue }
            try? file.read(into: buffer)
            guard let channel = buffer.floatChannelData?[0] else { continue }
            let offset = Int(start * rate)
            for i in 0..<Int(buffer.frameLength) where offset + i < total { samples[offset + i] += channel[i] }
        }
    }
    let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
    guard let file = try? AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false),
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(total, 1))) else { fail("cannot write \(url.path)") }
    buffer.frameLength = AVAudioFrameCount(total)
    samples.withUnsafeBufferPointer { source in
        buffer.floatChannelData![0].update(from: source.baseAddress!, count: total)
    }
    do { try file.write(from: buffer) } catch { fail("cannot write \(url.path): \(error)") }
}

// MARK: Captions

struct Caption {
    var start: Double
    var end: Double
    var text: String
}

/// A scene's caption shows for the whole scene, from just after the fade into it.
func sceneCaptions(_ video: Video) -> [Caption] {
    video.scenes.enumerated().compactMap { index, scene in
        guard !scene.caption.isEmpty else { return nil }
        let start = scene.start + (index == 0 ? 0 : video.fade * 0.6)
        return Caption(start: start, end: scene.start + scene.duration, text: scene.caption.replacingOccurrences(of: "*", with: ""))
    }
}

/// Each cue split into pieces short enough for two lines, of about equal length, broken after
/// a sentence, or a comma, where one is near. Each piece is timed by its share of letters.
func captions(_ video: Video) -> [Caption] {
    let limit = video.vertical ? 64 : 92
    var result: [Caption] = []
    for scene in video.scenes {
        for (cue, timing) in zip(scene.cues, scene.cueTimes) {
            let words = cue.replacingOccurrences(of: "*", with: "").split(separator: " ").map(String.init)
            let length = words.joined(separator: " ").count
            let count = max(1, Int((Double(length) / Double(limit)).rounded(.up)))
            var pieces: [String] = []
            var from = 0
            for piece in 1..<count {
                // The word boundary nearest the ideal place, a stop or comma winning within 18 letters.
                let ideal = length * piece / count
                var best = from + 1, bestScore = Int.max, at = 0
                for index in 0..<words.count {
                    at += words[index].count + 1
                    guard index >= from, index < words.count - 1 else { continue }
                    var score = abs(at - ideal)
                    if let last = words[index].last { score -= ".:?!".contains(last) ? 26 : ",;".contains(last) ? 14 : 0 }
                    if score < bestScore { bestScore = score; best = index + 1 }
                }
                pieces.append(words[from..<best].joined(separator: " "))
                from = best
            }
            pieces.append(words[from...].joined(separator: " "))
            let letters = Double(pieces.reduce(0) { $0 + $1.count })
            var start = timing.start
            for piece in pieces where !piece.isEmpty {
                let share = timing.length * Double(piece.count) / letters
                result.append(Caption(start: start, end: start + share, text: piece))
                start += share
            }
        }
    }
    return (result + sceneCaptions(video)).sorted { $0.start < $1.start }
}

func writeSubtitles(_ list: [Caption], to url: URL) {
    var text = ""
    for (index, caption) in list.enumerated() {
        text += "\(index + 1)\n\(clock(caption.start, fraction: true)) --> \(clock(caption.end, fraction: true))\n\(caption.text)\n\n"
    }
    try? Data(text.utf8).write(to: url)
}

// MARK: Drawing

struct Palette {
    var top: NSColor, bottom: NSColor, glow: NSColor
    var text: NSColor, secondary: NSColor, accent: NSColor
    var codeBack: NSColor, codeText: NSColor, captionBack: NSColor, captionText: NSColor, note: NSColor
    var surface: NSColor, line: NSColor, fault: NSColor

    static func of(_ look: String) -> Palette {
        look == "light"
            ? Palette(top: color(0xF4F7FB), bottom: color(0xDCE5EF), glow: color(0x4DF2CF, 0.22),
                      text: color(0x0F1B2B), secondary: color(0x4A5A70), accent: color(0x0A8F7E),
                      codeBack: color(0x16253A), codeText: color(0xE6F2FF), captionBack: color(0x0F1B2B, 0.82), captionText: color(0xFFFFFF), note: color(0xF2B84D),
                      surface: color(0xFFFFFF), line: color(0xC9D3E0), fault: color(0xB7791F))
            : Palette(top: color(0x0B1320), bottom: color(0x16253A), glow: color(0x4DF2CF, 0.13),
                      text: color(0xF4F7FB), secondary: color(0xA9B6C8), accent: color(0x4DF2CF),
                      codeBack: color(0x060C16, 0.85), codeText: color(0xCFE9FF), captionBack: color(0x000000, 0.62), captionText: color(0xFFFFFF), note: color(0xF2B84D),
                      surface: color(0x16253A), line: color(0x2A3B55), fault: color(0xF2B84D))
    }

    /// The look with the scene list's `color` lines over it.
    func with(_ colors: [String: [NSColor]]) -> Palette {
        var result = self
        for (name, list) in colors {
            switch name {
            case "background":
                result.top = list[0]
                result.bottom = list.count > 1 ? list[1] : list[0]
            case "glow": result.glow = list[0]
            case "surface": result.surface = list[0]
            case "line": result.line = list[0]
            case "text": result.text = list[0]
            case "muted": result.secondary = list[0]
            case "accent": result.accent = list[0]
            case "fault": result.fault = list[0]
            case "caption": result.captionBack = list[0]
            default: break
            }
        }
        return result
    }
}

/// Where things go on a frame of this size.
struct Layout {
    let size: CGSize
    let vertical: Bool
    let captionBand: CGFloat

    init(_ video: Video) {
        size = video.size
        vertical = video.vertical
        captionBand = video.captions == "burn" ? (vertical ? 0 : 150) : 0
    }

    var unit: CGFloat { min(size.width, size.height) / 1080 }
    /// Words, beside the picture or above it.
    var column: CGRect {
        vertical
            ? CGRect(x: 80 * unit, y: 200 * unit, width: size.width - 160 * unit, height: 330 * unit)
            : CGRect(x: 120 * unit, y: 0, width: 640 * unit, height: size.height - captionBand)
    }
    /// The picture's focus fills this.
    var picture: CGRect {
        vertical
            ? CGRect(x: 60 * unit, y: 560 * unit, width: size.width - 120 * unit, height: 780 * unit)
            : CGRect(x: 860 * unit, y: 70 * unit, width: size.width - 940 * unit, height: size.height - 140 * unit - captionBand)
    }
    /// The picture's focus fills this when the scene has no words beside it.
    var full: CGRect {
        vertical
            ? CGRect(x: 60 * unit, y: 260 * unit, width: size.width - 120 * unit, height: 1160 * unit)
            : CGRect(x: 80 * unit, y: 60 * unit, width: size.width - 160 * unit, height: size.height - 90 * unit - captionBand)
    }
    /// Words alone sit in this: the whole frame above the captions.
    var words: CGRect {
        CGRect(x: 0, y: 0, width: size.width, height: size.height - (vertical ? 500 * unit : captionBand))
    }
    /// Pictures are seen through this, with soft edges toward the words.
    var window: CGRect {
        vertical
            ? CGRect(x: 0, y: 470 * unit, width: size.width, height: 960 * unit)
            : CGRect(x: 800 * unit, y: 0, width: size.width - 800 * unit, height: size.height)
    }
    var caption: CGRect {
        vertical
            ? CGRect(x: 70 * unit, y: 1430 * unit, width: size.width - 200 * unit, height: 190 * unit)
            : CGRect(x: 160 * unit, y: size.height - captionBand + 6 * unit, width: size.width - 320 * unit, height: captionBand - 40 * unit)
    }
}

final class Painter {
    let video: Video
    let renders: Renders
    let layout: Layout
    let palette: Palette
    let icon: CGImage?
    var background: CGImage!
    var windowMask: CGImage!
    var statics: [Int: CGImage] = [:]
    var captionImages: [String: (CGImage, CGRect)] = [:]

    init(_ video: Video, renders: Renders, icon: CGImage?) {
        self.video = video
        self.renders = renders
        layout = Layout(video)
        palette = Palette.of(video.look).with(video.colors)
        self.icon = icon
        background = makeBackground(video.size, glowAt: CGPoint(x: layout.picture.midX, y: layout.picture.midY))
        windowMask = makeMask()
    }

    func makeBackground(_ size: CGSize, glowAt point: CGPoint) -> CGImage {
        let canvas = Canvas(size)
        if !video.backgroundPicture.isEmpty {
            canvas.draw(renders.picture(video.backgroundPicture).image, in: CGRect(origin: .zero, size: size))
            return canvas.image()
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let linear = CGGradient(colorsSpace: space, colors: [palette.top.cgColor, palette.bottom.cgColor] as CFArray, locations: [0, 1])!
        canvas.context.drawLinearGradient(linear, start: .zero, end: CGPoint(x: size.width * 0.3, y: size.height), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        let glow = CGGradient(colorsSpace: space, colors: [palette.glow.cgColor, palette.glow.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
        canvas.context.drawRadialGradient(glow, startCenter: point, startRadius: 0, endCenter: point, endRadius: max(size.width, size.height) * 0.5, options: [])
        return canvas.image()
    }

    /// White where pictures show, fading to black at the edges that face the words.
    func makeMask() -> CGImage {
        let size = video.size
        let gray = CGColorSpaceCreateDeviceGray()
        let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        let window = layout.window
        let soft = 90 * layout.unit
        let gradient = CGGradient(colorsSpace: gray, colors: [CGColor(gray: 0, alpha: 1), CGColor(gray: 1, alpha: 1)] as CFArray, locations: [0, 1])!
        context.saveGState()
        context.clip(to: window)
        if layout.vertical {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: window.minY), end: CGPoint(x: 0, y: window.minY + soft), options: [.drawsAfterEndLocation])
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            let bottom = CGRect(x: 0, y: window.maxY - soft, width: size.width, height: soft)
            context.clip(to: bottom)
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: window.maxY), end: CGPoint(x: 0, y: window.maxY - soft), options: [])
        } else {
            context.drawLinearGradient(gradient, start: CGPoint(x: window.minX, y: 0), end: CGPoint(x: window.minX + soft, y: 0), options: [.drawsAfterEndLocation])
        }
        context.restoreGState()
        // CGContext.clip(to:mask:) reads the mask with the origin at the bottom left.
        let image = context.makeImage()!
        let flipped = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        flipped.translateBy(x: 0, y: size.height)
        flipped.scaleBy(x: 1, y: -1)
        flipped.draw(image, in: CGRect(origin: .zero, size: size))
        return flipped.makeImage()!
    }

    // MARK: What does not move in a scene

    func staticLayer(_ index: Int) -> CGImage {
        if let done = statics[index] { return done }
        let scene = video.scenes[index]
        let canvas = Canvas(video.size)
        canvas.draw(background, in: CGRect(origin: .zero, size: video.size))
        let unit = layout.unit
        switch scene.kind {
        case "title": drawTitle(scene, canvas)
        case "quote": drawQuote(scene, canvas)
        case "number": drawNumber(scene, canvas)
        case "fault": drawFault(scene, canvas)
        case "end": drawEnd(scene, canvas)
        case "card":
            drawBrand(canvas)
            drawColumn(scene, canvas, centered: true)
        default:
            drawBrand(canvas)
            if !isFull(scene) { drawColumn(scene, canvas, centered: false) }
        }
        if !scene.note.isEmpty {
            let text = styled(scene.note.uppercased(), size: 22 * unit, weight: .bold, color: color(0x1A1200), role: .label, kern: 1.2)
            let box = measure(text, width: 900 * unit)
            let rect = CGRect(x: video.size.width - box.width - 70 * unit, y: 36 * unit, width: box.width + 32 * unit, height: box.height + 16 * unit)
            canvas.fill(rect, palette.note, radius: rect.height / 2)
            canvas.words(text, in: rect.insetBy(dx: 16 * unit, dy: 8 * unit))
        }
        let image = canvas.image()
        statics[index] = image
        return image
    }

    func drawBrand(_ canvas: Canvas) {
        guard !video.brand.isEmpty else { return }
        let unit = layout.unit
        var x = (layout.vertical ? 80 : 120) * unit
        let y = (layout.vertical ? 110 : 56) * unit
        if let icon {
            canvas.draw(icon, in: CGRect(x: x, y: y, width: 44 * unit, height: 44 * unit))
            x += 58 * unit
        }
        var words = video.brand.split(separator: " ").map(String.init)
        let last = words.popLast() ?? ""
        let text = styled(words.joined(separator: " ") + " *\(last)*", size: 26 * unit, weight: .semibold, color: palette.text, role: .headline, accent: palette.accent)
        let box = measure(text, width: 600 * unit)
        canvas.words(text, in: CGRect(x: x, y: y + (44 * unit - box.height) / 2, width: 600 * unit, height: box.height))
    }

    func drawTitle(_ scene: Scene, _ canvas: Canvas) {
        let unit = layout.unit
        let width = video.size.width - 240 * unit
        var blocks: [(NSAttributedString, CGFloat)] = []
        if !scene.ownKicker.isEmpty {
            blocks.append((styled(scene.ownKicker.uppercased(), size: 30 * unit, weight: .bold, color: palette.accent, role: .label, align: .center, kern: 3), 22 * unit))
        }
        let title = styled(scene.title, size: (layout.vertical ? 104 : 96) * unit, weight: .bold, color: palette.text, role: .headline, align: .center, accent: palette.accent)
        blocks.append((title, 18 * unit))
        if !scene.subtitle.isEmpty {
            blocks.append((styled(scene.subtitle, size: (layout.vertical ? 46 : 40) * unit, weight: .medium, color: palette.secondary, align: .center, lineHeight: 1.2, accent: palette.accent), 34 * unit))
        }
        for line in scene.lines {
            blocks.append((styled(line, size: 34 * unit, weight: .medium, color: palette.secondary, align: .center, accent: palette.accent), 14 * unit))
        }
        let iconSide = (icon == nil ? 0 : 168) * unit
        let codeHeight = codeBlockHeight(scene.code, width: width)
        var height = iconSide + (icon == nil ? 0 : 40 * unit) + codeHeight
        for (text, space) in blocks { height += measure(text, width: width).height + space }
        var y = (video.size.height - height) / 2 - (layout.vertical ? 60 * unit : 0)
        if let icon {
            canvas.draw(icon, in: CGRect(x: (video.size.width - iconSide) / 2, y: y, width: iconSide, height: iconSide))
            y += iconSide + 40 * unit
        }
        for (text, space) in blocks {
            let box = measure(text, width: width)
            canvas.words(text, in: CGRect(x: 120 * unit, y: y, width: width, height: box.height))
            y += box.height + space
        }
        drawCode(scene.code, canvas, at: CGPoint(x: video.size.width / 2, y: y), width: width, centered: true)
    }

    func drawColumn(_ scene: Scene, _ canvas: Canvas, centered: Bool) {
        let unit = layout.unit
        let column = centered ? CGRect(x: 160 * unit, y: 0, width: video.size.width - 320 * unit, height: video.size.height - layout.captionBand) : layout.column
        let align: NSTextAlignment = (layout.vertical || centered) ? .center : .left
        var blocks: [(NSAttributedString, CGFloat)] = []
        let kicker = scene.ownKicker.isEmpty ? scene.kicker : scene.ownKicker
        if !kicker.isEmpty {
            blocks.append((styled(kicker.uppercased(), size: 24 * unit, weight: .bold, color: palette.accent, role: .label, align: align, kern: 2.4), 18 * unit))
        }
        if !scene.head.isEmpty {
            blocks.append((styled(scene.head, size: (layout.vertical ? 68 : 62) * unit, weight: .bold, color: palette.text, role: .headline, align: align, lineHeight: 1.05, accent: palette.accent), 30 * unit))
        }
        for line in scene.lines {
            blocks.append((styled(line, size: (layout.vertical ? 40 : 34) * unit, weight: .medium, color: palette.secondary, align: align, lineHeight: 1.15, accent: palette.accent), 16 * unit))
        }
        let codeWidth = column.width
        var height = codeBlockHeight(scene.code, width: codeWidth)
        for (text, space) in blocks { height += measure(text, width: column.width).height + space }
        var y = layout.vertical && !centered ? column.minY : column.minY + (column.height - height) / 2
        for (text, space) in blocks {
            let box = measure(text, width: column.width)
            canvas.words(text, in: CGRect(x: column.minX, y: y, width: column.width, height: box.height))
            y += box.height + space
        }
        drawCode(scene.code, canvas, at: CGPoint(x: align == .left ? column.minX : column.midX, y: y), width: codeWidth, centered: align != .left)
    }

    /// A scene with no words of its own beside the picture: the picture takes the frame.
    func isFull(_ scene: Scene) -> Bool {
        scene.head.isEmpty && scene.lines.isEmpty && scene.code.isEmpty
    }

    /// Blocks of words, one above the other, centered in the area.
    func stack(_ blocks: [(NSAttributedString, CGFloat)], in area: CGRect, width: CGFloat, x: CGFloat, _ canvas: Canvas) -> CGRect {
        var height: CGFloat = 0
        for (index, (text, space)) in blocks.enumerated() { height += measure(text, width: width).height + (index < blocks.count - 1 ? space : 0) }
        var y = area.minY + (area.height - height) / 2
        let top = y
        for (text, space) in blocks {
            let box = measure(text, width: width)
            canvas.words(text, in: CGRect(x: x, y: y, width: width, height: box.height))
            y += box.height + space
        }
        return CGRect(x: x, y: top, width: width, height: height)
    }

    func wordsArea(_ scene: Scene) -> CGRect {
        scene.caption.isEmpty && scene.cues.isEmpty ? CGRect(origin: .zero, size: video.size) : layout.words
    }

    /// A sentence from a file, with its label above and a large quotation mark.
    func drawQuote(_ scene: Scene, _ canvas: Canvas) {
        let unit = layout.unit
        let width = min(1440 * unit, video.size.width - 200 * unit)
        let x = (video.size.width - width) / 2
        let label = scene.parts.count > 1 ? scene.parts[0] : scene.ownKicker
        let sentence = scene.parts.last ?? ""
        var blocks: [(NSAttributedString, CGFloat)] = []
        if !label.isEmpty { blocks.append((styled(label, size: 30 * unit, weight: .semibold, color: palette.accent, role: .label, kern: 0.6), 34 * unit)) }
        blocks.append((styled(sentence, size: (layout.vertical ? 60 : 54) * unit, weight: .medium, color: palette.text, lineHeight: 1.2, accent: palette.accent), 0))
        let placed = stack(blocks, in: wordsArea(scene), width: width, x: x, canvas)
        let mark = styled("\u{201C}", size: 220 * unit, weight: .heavy, color: palette.accent.withAlphaComponent(0.35), role: .headline)
        canvas.words(mark, in: CGRect(x: x - 110 * unit, y: placed.minY - 120 * unit, width: 200 * unit, height: 260 * unit))
    }

    /// One large figure with its label, or up to three side by side on tiles.
    func drawNumber(_ scene: Scene, _ canvas: Canvas) {
        let unit = layout.unit
        let area = wordsArea(scene)
        let count = max(scene.figures.count, 1)
        var top = area.minY
        if !scene.ownKicker.isEmpty {
            let kicker = styled(scene.ownKicker.uppercased(), size: 28 * unit, weight: .bold, color: palette.accent, role: .label, align: .center, kern: 3)
            let box = measure(kicker, width: area.width)
            let y = area.minY + area.height * (count == 1 ? 0.2 : 0.16)
            canvas.words(kicker, in: CGRect(x: 0, y: y, width: area.width, height: box.height))
            top = y + box.height
        }
        let body = CGRect(x: area.minX, y: top, width: area.width, height: area.maxY - top)
        if count == 1, let figure = scene.figures.first {
            let blocks = [
                (styled(figure.value, size: (layout.vertical ? 200 : 220) * unit, weight: .heavy, color: palette.accent, role: .headline, align: .center, lineHeight: 1), 18 * unit),
                (styled(figure.label, size: 40 * unit, weight: .medium, color: palette.secondary, align: .center), CGFloat(0)),
            ]
            _ = stack(blocks, in: body, width: area.width - 200 * unit, x: 100 * unit, canvas)
            return
        }
        let gapSize = 40 * unit
        let tileWidth = min(480 * unit, (video.size.width - 240 * unit - gapSize * CGFloat(count - 1)) / CGFloat(count))
        let tileHeight = 380 * unit
        var x = (video.size.width - (tileWidth * CGFloat(count) + gapSize * CGFloat(count - 1))) / 2
        let y = body.minY + (body.height - tileHeight) / 2
        for figure in scene.figures {
            let tile = CGRect(x: x, y: y, width: tileWidth, height: tileHeight)
            canvas.fill(tile, palette.line, radius: 30 * unit)
            canvas.fill(tile.insetBy(dx: 2 * unit, dy: 2 * unit), palette.surface, radius: 28 * unit)
            let blocks = [
                (styled(figure.value, size: 140 * unit, weight: .heavy, color: palette.accent, role: .headline, align: .center, lineHeight: 1), 10 * unit),
                (styled(figure.label, size: 34 * unit, weight: .medium, color: palette.secondary, align: .center), CGFloat(0)),
            ]
            _ = stack(blocks, in: tile, width: tileWidth - 40 * unit, x: x + 20 * unit, canvas)
            x += tileWidth + gapSize
        }
    }

    /// A dated fault: the date, a heading, and lines under it, beside a bar in the fault color.
    func drawFault(_ scene: Scene, _ canvas: Canvas) {
        let unit = layout.unit
        let x = (layout.vertical ? 120 : 260) * unit
        let width = video.size.width - x - 160 * unit
        let date = scene.parts.count > 1 ? scene.parts[0] : ""
        let heading = scene.parts.last ?? ""
        var blocks: [(NSAttributedString, CGFloat)] = []
        if !date.isEmpty { blocks.append((styled(date.uppercased(), size: 30 * unit, weight: .bold, color: palette.fault, role: .label, kern: 3), 20 * unit)) }
        blocks.append((styled(heading, size: (layout.vertical ? 76 : 84) * unit, weight: .bold, color: palette.text, role: .headline, lineHeight: 1.05, accent: palette.fault), 26 * unit))
        for line in scene.lines {
            blocks.append((styled(line, size: 38 * unit, weight: .medium, color: palette.secondary, lineHeight: 1.2), 14 * unit))
        }
        let placed = stack(blocks, in: wordsArea(scene), width: width, x: x, canvas)
        canvas.fill(CGRect(x: x - 48 * unit, y: placed.minY, width: 10 * unit, height: placed.height), palette.fault, radius: 5 * unit)
    }

    /// The last card: a line, then the studio, its address and a footer.
    func drawEnd(_ scene: Scene, _ canvas: Canvas) {
        let unit = layout.unit
        let width = video.size.width - 240 * unit
        let parts = scene.parts + Array(repeating: "", count: max(0, 4 - scene.parts.count))
        var blocks: [(NSAttributedString, CGFloat)] = []
        if !parts[0].isEmpty { blocks.append((styled(parts[0], size: (layout.vertical ? 76 : 72) * unit, weight: .bold, color: palette.text, role: .headline, align: .center, lineHeight: 1.08, accent: palette.accent), 70 * unit)) }
        if !parts[1].isEmpty { blocks.append((styled(parts[1], size: 50 * unit, weight: .heavy, color: palette.accent, role: .headline, align: .center), 12 * unit)) }
        if !parts[2].isEmpty { blocks.append((styled(parts[2], size: 34 * unit, weight: .medium, color: palette.text, role: .label, align: .center), 56 * unit)) }
        if !parts[3].isEmpty { blocks.append((styled(parts[3], size: 28 * unit, weight: .medium, color: palette.secondary, align: .center), 0)) }
        for line in scene.lines { blocks.append((styled(line, size: 28 * unit, weight: .medium, color: palette.secondary, align: .center), 10 * unit)) }
        _ = stack(blocks, in: wordsArea(scene), width: width, x: 120 * unit, canvas)
    }

    func codeText(_ code: [String], width: CGFloat) -> NSAttributedString {
        let unit = layout.unit
        // Long lines get a smaller size, so a command stays on one line.
        let longest = CGFloat(code.map(\.count).max() ?? 1)
        let size = min(36 * unit, (width - 64 * unit) / (longest * 0.64))
        return styled(code.joined(separator: "\n"), size: size, weight: .medium, color: palette.codeText, mono: true, lineHeight: 1.35)
    }

    func codeBlockHeight(_ code: [String], width: CGFloat) -> CGFloat {
        code.isEmpty ? 0 : measure(codeText(code, width: width), width: width).height + 44 * layout.unit
    }

    func drawCode(_ code: [String], _ canvas: Canvas, at point: CGPoint, width: CGFloat, centered: Bool) {
        guard !code.isEmpty else { return }
        let unit = layout.unit
        let text = codeText(code, width: width)
        let box = measure(text, width: width - 64 * unit)
        let rect = CGRect(x: centered ? point.x - (box.width + 64 * unit) / 2 : point.x, y: point.y, width: box.width + 64 * unit, height: box.height + 44 * unit)
        canvas.fill(rect, palette.codeBack, radius: 18 * unit)
        canvas.words(text, in: rect.insetBy(dx: 32 * unit, dy: 22 * unit))
    }

    // MARK: What moves

    func frame(_ index: Int, at local: Double, global: Double, into canvas: Canvas, captionsOn: [Caption]) {
        let scene = video.scenes[index]
        canvas.draw(staticLayer(index), in: CGRect(origin: .zero, size: video.size))
        drawPicture(scene, at: local, canvas)
        if video.captions == "burn", let caption = captionsOn.first(where: { global >= $0.start && global < $0.end }) {
            drawCaption(caption.text, canvas)
        }
    }

    /// One to three pictures side by side, each fitted to its share of the frame, moving in slowly together.
    func drawRow(_ scene: Scene, at local: Double, _ canvas: Canvas) {
        let unit = layout.unit
        let region = layout.full
        let count = CGFloat(scene.pictures.count)
        let gapSize = 48 * unit
        let cell = (region.width - gapSize * (count - 1)) / count
        let zoom = 1 + 0.03 * CGFloat(smooth(local / scene.duration))
        canvas.context.saveGState()
        canvas.context.translateBy(x: region.midX, y: region.midY)
        canvas.context.scaleBy(x: zoom, y: zoom)
        canvas.context.translateBy(x: -region.midX, y: -region.midY)
        for (index, name) in scene.pictures.enumerated() {
            let (image, scale) = renders.picture(name)
            let size = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
            let fit = min(cell / size.width, region.height / size.height, 2.4 * unit)
            let x = region.minX + CGFloat(index) * (cell + gapSize) + (cell - size.width * fit) / 2
            canvas.draw(image, in: CGRect(x: x, y: region.midY - size.height * fit / 2, width: size.width * fit, height: size.height * fit))
        }
        canvas.context.restoreGState()
    }

    func drawPicture(_ scene: Scene, at local: Double, _ canvas: Canvas) {
        if scene.kind == "row" { return drawRow(scene, at: local, canvas) }
        var layers: [(name: String, alpha: CGFloat)] = []
        if !scene.motion.isEmpty {
            let frames = renders.motion(scene.motion)
            let span = Double(frames.count) / scene.fps
            let progress = smooth((local - scene.motionStart) / span)
            layers = [(frames[min(frames.count - 1, Int(progress * Double(frames.count - 1) + 0.5))], 1)]
        } else if !scene.pictures.isEmpty {
            let share = scene.duration / Double(scene.pictures.count)
            let current = min(scene.pictures.count - 1, Int(local / share))
            let into = local - Double(current) * share
            if current > 0, into < 0.3 {
                layers = [(scene.pictures[current - 1], 1), (scene.pictures[current], CGFloat(smooth(into / 0.3)))]
            } else {
                layers = [(scene.pictures[current], 1)]
            }
        }
        guard !layers.isEmpty else { return }
        let full = isFull(scene)
        canvas.context.saveGState()
        // The soft edge toward the words is for renders, whose edges are empty; a diagram keeps its own.
        if !full, !layers.allSatisfy({ Renders.isFile($0.name) }) {
            canvas.context.clip(to: CGRect(origin: .zero, size: video.size), mask: windowMask)
        }
        for layer in layers {
            let (image, scale) = renders.picture(layer.name)
            let whole = CGRect(x: 0, y: 0, width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
            var focus = scene.focus.first ?? whole
            if scene.focus.count > 1 {
                let span = max(scene.duration - lead - tail - 0.4, 0.5)
                focus = lerp(scene.focus[0], scene.focus[1], smooth((local - lead) / span))
            } else {
                // A slow push in, four percent over the scene.
                let zoom = 1 + 0.04 * CGFloat(smooth(local / scene.duration))
                focus = focus.insetBy(dx: focus.width * (1 - 1 / zoom) / 2, dy: focus.height * (1 - 1 / zoom) / 2)
            }
            var region = full ? layout.full : layout.picture
            if full, Renders.isFile(layer.name) {
                // A diagram the size of the frame fills it; a part of one fills the frame above the captions.
                region = scene.focus.isEmpty || video.captions != "burn"
                    ? CGRect(origin: .zero, size: video.size)
                    : CGRect(x: 0, y: 0, width: video.size.width, height: video.size.height - layout.captionBand - 70 * layout.unit)
            }
            let fit = min(region.width / focus.width, region.height / focus.height)
            let drawn = CGRect(x: region.midX - (focus.midX - whole.minX) * fit, y: region.midY - (focus.midY - whole.minY) * fit,
                               width: whole.width * fit, height: whole.height * fit)
            canvas.draw(image, in: drawn, alpha: layer.alpha)
        }
        canvas.context.restoreGState()
    }

    func drawCaption(_ text: String, _ canvas: Canvas) {
        if captionImages[text] == nil {
            let unit = layout.unit
            let area = layout.caption
            // Two lines at most: a long caption gets a smaller size.
            var size = (layout.vertical ? 46 : 40) * unit
            var words = styled(text, size: size, weight: .semibold, color: palette.captionText, align: .center, lineHeight: 1.15)
            let one = measure(styled("Ag", size: size, weight: .semibold, color: palette.captionText, lineHeight: 1.15), width: 1000).height
            while measure(words, width: area.width - 56 * unit).height > one * 2.3 * size / ((layout.vertical ? 46 : 40) * unit), size > 26 * unit {
                size -= 2 * unit
                words = styled(text, size: size, weight: .semibold, color: palette.captionText, align: .center, lineHeight: 1.15)
            }
            let box = measure(words, width: area.width - 56 * unit)
            let pill = CGSize(width: box.width + 56 * unit, height: box.height + 28 * unit)
            let piece = Canvas(pill)
            piece.fill(CGRect(origin: .zero, size: pill), palette.captionBack, radius: 16 * unit)
            piece.words(words, in: CGRect(x: 28 * unit, y: 14 * unit, width: box.width, height: box.height))
            let rect = CGRect(x: area.midX - pill.width / 2, y: layout.vertical ? area.minY : area.midY - pill.height / 2, width: pill.width, height: pill.height)
            captionImages[text] = (piece.image(), rect)
        }
        let (image, rect) = captionImages[text]!
        canvas.draw(image, in: rect)
    }

    // MARK: Thumbnail and storyboard

    func thumbnail(to url: URL, backgroundPath: String?) {
        guard let thumb = video.thumbnail else { return }
        let size = video.vertical ? CGSize(width: 1080, height: 1920) : CGSize(width: 1280, height: 720)
        let canvas = Canvas(size)
        let unit = min(size.width, size.height) / 720
        if let backgroundPath {
            canvas.draw(renders.picture(backgroundPath).image, in: CGRect(origin: .zero, size: size))
        } else {
            canvas.draw(makeBackground(size, glowAt: CGPoint(x: size.width * 0.72, y: size.height * 0.5)), in: CGRect(origin: .zero, size: size))
        }
        let (image, scale) = renders.picture(thumb.picture)
        let whole = CGRect(x: 0, y: 0, width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        let focus = thumb.focus ?? whole
        if let at = thumb.at {
            // The part of the picture placed exactly, in pixels of the thumbnail.
            let fit = at.width / focus.width
            canvas.context.saveGState()
            canvas.context.clip(to: CGRect(x: at.minX, y: at.minY, width: at.width, height: focus.height * fit))
            canvas.draw(image, in: CGRect(x: at.minX - focus.minX * fit, y: at.minY - focus.minY * fit, width: whole.width * fit, height: whole.height * fit))
            canvas.context.restoreGState()
        }
        let region = video.vertical
            ? CGRect(x: 40 * unit, y: size.height * 0.42, width: size.width - 80 * unit, height: size.height * 0.52)
            : CGRect(x: size.width * 0.50, y: 30 * unit, width: size.width * 0.48, height: size.height - 60 * unit)
        let fit = min(region.width / focus.width, region.height / focus.height)
        if thumb.at == nil {
            canvas.context.saveGState()
            canvas.context.clip(to: video.vertical ? region : region.insetBy(dx: -40 * unit, dy: -30 * unit))
            canvas.draw(image, in: CGRect(x: region.midX - focus.midX * fit, y: region.midY - focus.midY * fit, width: whole.width * fit, height: whole.height * fit))
            canvas.context.restoreGState()
        }
        guard !thumb.text.isEmpty else { return savePNG(canvas.image(), url.path) }
        let column = video.vertical
            ? CGRect(x: 60 * unit, y: 150 * unit, width: size.width - 120 * unit, height: size.height * 0.36)
            : CGRect(x: 56 * unit, y: 0, width: size.width * 0.47 - 56 * unit, height: size.height)
        let text = styled(thumb.text, size: (video.vertical ? 76 : 64) * unit, weight: .heavy, color: palette.text, role: .headline, align: video.vertical ? .center : .left, lineHeight: 1.0, accent: palette.accent)
        let box = measure(text, width: column.width)
        canvas.words(text, in: CGRect(x: column.minX, y: column.midY - box.height / 2, width: column.width, height: box.height))
        if let icon {
            let side = 64 * unit
            canvas.draw(icon, in: CGRect(x: video.vertical ? (size.width - side) / 2 : column.minX, y: video.vertical ? 50 * unit : column.midY - box.height / 2 - side - 24 * unit, width: side, height: side))
        }
        savePNG(canvas.image(), url.path)
    }

    func storyboard(to url: URL, total: Double, voiceLabel: String, unspoken: Set<Int>) {
        let columns = video.vertical ? 5 : 3
        let tileWidth: CGFloat = video.vertical ? 300 : 560
        let tileHeight = tileWidth * video.size.height / video.size.width
        let textHeight: CGFloat = video.vertical ? 360 : 230
        let gapSize: CGFloat = 28
        let rows = (video.scenes.count + columns - 1) / columns
        let size = CGSize(width: CGFloat(columns) * (tileWidth + gapSize) + gapSize, height: 120 + CGFloat(rows) * (tileHeight + textHeight + gapSize))
        let canvas = Canvas(size)
        canvas.fill(CGRect(origin: .zero, size: size), color(0xF5F7FA))
        let heading = styled("\(video.name): \(video.scenes.count) scenes, \(clock(total)) · \(Int(video.size.width))×\(Int(video.size.height)) · \(voiceLabel)", size: 30, weight: .bold, color: color(0x0F1B2B))
        canvas.words(heading, in: CGRect(x: gapSize, y: 36, width: size.width - 2 * gapSize, height: 60))
        let frameCanvas = Canvas(video.size)
        let list = captions(video)
        var number = 0
        for (index, scene) in video.scenes.enumerated() {
            let column = index % columns, row = index / columns
            let x = gapSize + CGFloat(column) * (tileWidth + gapSize)
            let y = 120 + CGFloat(row) * (tileHeight + textHeight + gapSize)
            let at = scene.motion.isEmpty ? scene.duration * 0.6 : scene.duration - tail
            frame(index, at: at, global: scene.start + at, into: frameCanvas, captionsOn: list)
            canvas.draw(frameCanvas.image(), in: CGRect(x: x, y: y, width: tileWidth, height: tileHeight))
            var label = "\(index + 1)  ·  \(clock(scene.start))  ·  \(String(format: "%.1f", scene.duration)) s"
            if !scene.chapter.isEmpty { label += "  ·  chapter: \(scene.chapter)" }
            let lines = NSMutableAttributedString(attributedString: styled(label + "\n", size: 17, weight: .bold, color: color(0x0A8F7E)))
            for cue in scene.cues {
                number += 1
                let isNew = unspoken.contains(number)
                lines.append(styled((isNew ? "NEW  " : "") + cue.replacingOccurrences(of: "*", with: "") + " ", size: 15, weight: isNew ? .semibold : .regular, color: color(isNew ? 0xB4470B : 0x24344A), lineHeight: 1.15))
            }
            lines.append(styled(scene.caption.replacingOccurrences(of: "*", with: ""), size: 15, color: color(0x24344A), lineHeight: 1.15))
            canvas.words(lines, in: CGRect(x: x, y: y + tileHeight + 10, width: tileWidth, height: textHeight - 14))
        }
        savePNG(canvas.image(), url.path)
    }
}

// MARK: Writing the video

func encode(_ video: Video, painter: Painter, audio: URL?, from: Double, until: Double, to url: URL) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    let w = Int(video.size.width), h = Int(video.size.height)
    var arguments = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                     "-f", "rawvideo", "-pix_fmt", "bgra", "-s", "\(w)x\(h)", "-r", String(video.fps), "-i", "-"]
    if let audio { arguments += ["-ss", String(from), "-i", audio.path] }
    arguments += ["-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p",
                  "-c:v", "libx264", "-preset", "slow", "-crf", "16", "-tune", "animation",
                  "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-movflags", "+faststart"]
    if audio != nil { arguments += ["-af", "loudnorm=I=-16:TP=-1.5:LRA=11", "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-shortest"] }
    arguments.append(url.path)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardInput = pipe
    do { try process.run() } catch { fail("cannot start ffmpeg: \(error)") }
    let canvas = Canvas(video.size)
    let previous = Canvas(video.size)
    let list = captions(video)
    let first = Int((from * video.fps).rounded(.down))
    let frames = Int((until * video.fps).rounded(.up))
    var scene = 0
    for number in first..<frames {
        let t = Double(number) / video.fps
        while scene < video.scenes.count - 1, t >= video.scenes[scene + 1].start { scene += 1 }
        let local = t - video.scenes[scene].start
        painter.frame(scene, at: local, global: t, into: canvas, captionsOn: list)
        if scene > 0, local < video.fade {
            let before = video.scenes[scene - 1]
            painter.frame(scene - 1, at: before.duration, global: t, into: previous, captionsOn: [])
            let incoming = canvas.image()
            previous.draw(incoming, in: CGRect(origin: .zero, size: video.size), alpha: CGFloat(smooth(local / video.fade)))
            write(previous, to: pipe)
        } else {
            write(canvas, to: pipe)
        }
        if number % Int(video.fps * 10) == 0 { print("  \(clock(t)) of \(clock(until))") }
    }
    try? pipe.fileHandleForWriting.close()
    process.waitUntilExit()
    if process.terminationStatus != 0 { fail("ffmpeg stopped with \(process.terminationStatus)") }
}

func write(_ canvas: Canvas, to pipe: Pipe) {
    guard let data = canvas.context.data else { return }
    let bytes = canvas.context.bytesPerRow * canvas.context.height
    pipe.fileHandleForWriting.write(Data(bytesNoCopy: data, count: bytes, deallocator: .none))
}

// MARK: Description and script

func writeDescription(_ video: Video, total: Double, to url: URL) {
    var chapters: [String] = []
    var starts: [Double] = []
    for scene in video.scenes where !scene.chapter.isEmpty {
        chapters.append("\(clock(scene.start)) \(scene.chapter)")
        starts.append(scene.start)
    }
    for (index, start) in starts.enumerated() {
        let end = index + 1 < starts.count ? starts[index + 1] : total
        if end - start < 10 { warn("chapter \"\(chapters[index])\" is shorter than the 10 seconds YouTube needs") }
    }
    if !starts.isEmpty, starts[0] > 0 { warn("the first chapter must start at 0:00 for YouTube") }
    let template = video.directory.appendingPathComponent(video.name + ".description")
    guard let text = try? String(contentsOf: template, encoding: .utf8) else { return warn("no \(template.lastPathComponent); no description written") }
    let filled = text.replacingOccurrences(of: "{chapters}", with: chapters.joined(separator: "\n"))
        .replacingOccurrences(of: "{duration}", with: clock(total))
    try? Data(filled.utf8).write(to: url)
}

func writeScript(_ video: Video, total: Double, unspoken: Set<Int>, to url: URL) {
    var text = "\(video.name): \(clock(total)), \(video.scenes.count) scenes\n"
    var number = 0
    for (index, scene) in video.scenes.enumerated() {
        if !scene.chapter.isEmpty { text += "\n== \(scene.chapter) (\(clock(scene.start)))\n" }
        text += "\n[\(index + 1)] \(clock(scene.start)), \(String(format: "%.1f", scene.duration)) s"
        let words = scene.kind == "title" ? scene.title : !scene.head.isEmpty ? scene.head : ["quote", "fault", "end"].contains(scene.kind) ? scene.parts.joined(separator: " / ") : scene.figures.map { "\($0.value) \($0.label)" }.joined(separator: " / ")
        let shown = words.isEmpty ? "" : " · \(scene.kind == "title" ? "title" : "on screen"): \(words)"
        text += shown.replacingOccurrences(of: "*", with: "")
        if !scene.note.isEmpty { text += " · NOTE: \(scene.note)" }
        text += "\n"
        for cue in scene.cues {
            number += 1
            text += String(format: "  %02d  ", number) + (unspoken.contains(number) ? "NEW  " : "") + cue.replacingOccurrences(of: "*", with: "") + "\n"
        }
        if !scene.caption.isEmpty { text += "  caption: " + scene.caption.replacingOccurrences(of: "*", with: "") + "\n" }
    }
    try? Data(text.utf8).write(to: url)
}

// MARK: Main

var arguments = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
    let value = arguments[index + 1]
    arguments.removeSubrange(index...index + 1)
    return value
}
func flag(_ name: String) -> Bool {
    guard let index = arguments.firstIndex(of: name) else { return false }
    arguments.remove(at: index)
    return true
}
guard let appPath = option("--app"), let outPath = option("--out") else { fail("usage: video SCENES --app DIR --out DIR [--icon PNG] [--draft] [--storyboard] [--still S,S…] [--from SECONDS] [--until SECONDS]") }
let iconPath = option("--icon")
let untilValue = option("--until").flatMap(Double.init)
let fromValue = option("--from").flatMap(Double.init) ?? 0
let draft = flag("--draft")
let boardOnly = flag("--storyboard") || draft
let stills = option("--still").map { $0.split(separator: ",").compactMap { Double($0) } } ?? []
guard let scenesPath = arguments.first else { fail("name a scene list") }

var video = parse(URL(fileURLWithPath: scenesPath))
let out = URL(fileURLWithPath: outPath, isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let renders = Renders(app: URL(fileURLWithPath: appPath, isDirectory: true), look: video.look)
renders.pictures = out.appendingPathComponent("pictures", isDirectory: true)
renders.check(video)
let voice = Voice(video, out: out, draft: draft)
time(&video, voice: voice, renders: renders)
let total = video.scenes.last.map { $0.start + $0.duration } ?? 0
if !video.icon.isEmpty, video.icon != "none" { Renders.checkTracked(video.icon) }
let chosenIcon = video.icon == "none" ? nil : video.icon.isEmpty ? iconPath : video.icon
let painter = Painter(video, renders: renders, icon: chosenIcon.map(loadImage))
let newLines = voice.unspoken
let voiceLabel = draft && !newLines.isEmpty ? "draft: \(newLines.count) new lines, marked, not spoken yet" : video.voice == "say" ? "voice: \(video.voiceName)" : video.voice == "files" ? "voice: recorded"
    : video.voice == "ollama" ? "voice: \(video.voiceModel)\(video.voiceName.isEmpty ? "" : " " + video.voiceName)" : "captions only"
let base = out.appendingPathComponent(video.name).path

painter.storyboard(to: URL(fileURLWithPath: base + "-storyboard.png"), total: total, voiceLabel: voiceLabel, unspoken: newLines)
writeScript(video, total: total, unspoken: newLines, to: URL(fileURLWithPath: base + "-script.txt"))
writeDescription(video, total: total, to: URL(fileURLWithPath: base + "-description.txt"))
writeSubtitles(captions(video), to: URL(fileURLWithPath: base + ".srt"))
let background = video.thumbnailBackground.isEmpty ? nil : URL(fileURLWithPath: video.thumbnailBackground).path
painter.thumbnail(to: URL(fileURLWithPath: base + "-thumbnail.png"), backgroundPath: background)
print("\(video.name): \(video.scenes.count) scenes, \(clock(total))")
for second in stills {
    // One frame at full size, to check a scene.
    let canvas = Canvas(video.size)
    let index = video.scenes.lastIndex(where: { $0.start <= second }) ?? 0
    painter.frame(index, at: second - video.scenes[index].start, global: second, into: canvas, captionsOn: captions(video))
    savePNG(canvas.image(), base + String(format: "-still-%06.2f.png", second))
}
if boardOnly || !stills.isEmpty { exit(0) }

let until = min(untilValue ?? total, total)
var audio: URL?
if video.voice != "none" {
    let url = out.appendingPathComponent("voice.wav")
    writeVoice(video, voice: voice, to: url, until: until)
    audio = url
}
let from = min(max(fromValue, 0), until)
encode(video, painter: painter, audio: audio, from: from, until: until, to: URL(fileURLWithPath: base + ".mp4"))
print("Wrote \(base).mp4")
