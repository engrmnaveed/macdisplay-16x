// Nits probe. Read-only: it sends nothing to a monitor, changes nothing, and prints no serial
// number or UUID.
//
// It answers: what does the Mac know about each display's luminance, and from where? It
// reads every place this repository has found a figure in, and compares them:
//   1. the EDID itself: CTA-861 HDR static metadata (desired max, max frame-average and min
//      luminance) and DisplayID blocks that carry luminance;
//   2. the I/O registry: the framebuffer's DisplayAttributes, which hold macOS's own reading
//      of the EDID, and any other key that looks like a luminance;
//   3. ColorSync: the luminance tag ('lumi') of the profile in use, which an ICC profile may
//      carry as the white point's absolute luminance;
//   4. AppKit: the screen's headroom, which with HDR on is the peak over reference white.
//
//   swiftc -O spikes/nits-probe.swift -o /tmp/nits-probe && /tmp/nits-probe
import AppKit
import ColorSync
import Foundation
import IOKit

setvbuf(stdout, nil, _IOLBF, 0)

func hex(_ value: UInt32) -> String { String(format: "0x%04X", value) }

// MARK: 1. The EDID, as the monitor sends it

let ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)!
typealias AVCreate = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
typealias AVEDID = @convention(c) (CFTypeRef, UnsafeMutablePointer<Unmanaged<CFData>?>) -> IOReturn
let avCreate = unsafeBitCast(dlsym(ioKit, "IOAVServiceCreateWithService"), to: AVCreate.self)
let avEDID = unsafeBitCast(dlsym(ioKit, "IOAVServiceCopyEDID"), to: AVEDID.self)

func monitorName(_ edid: [UInt8]) -> String {
    guard edid.count >= 128 else { return "unnamed" }
    for offset in stride(from: 54, through: 108, by: 18) where edid[offset] == 0 && edid[offset + 1] == 0 && edid[offset + 3] == 0xFC {
        return String(decoding: edid[(offset + 5)..<(offset + 18)], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return "unnamed"
}

/// CTA-861 HDR static metadata: luminance code values as the standard defines them.
func ctaLuminance(_ edid: [UInt8]) -> [String] {
    var found: [String] = []
    var block = 128
    while block + 128 <= edid.count {
        defer { block += 128 }
        guard edid[block] == 0x02 else {
            if edid[block] == 0x70 { found.append("DisplayID extension present (block \(block / 128)), first bytes \(edid[block..<min(block + 8, edid.count)].map { String(format: "%02x", $0) }.joined(separator: " "))") }
            continue
        }
        let dtdStart = Int(edid[block + 2])
        var offset = block + 4
        while offset < block + dtdStart, offset < edid.count {
            let header = edid[offset]
            let tag = header >> 5
            let length = Int(header & 0x1F)
            if tag == 7, length >= 2, offset + 1 < edid.count, edid[offset + 1] == 0x06 {
                // Extended tag 6: HDR static metadata. Bytes: EOTFs, metadata types, then
                // max, max frame-average and min luminance code values when the block is long enough.
                let bytes = Array(edid[(offset + 1)...min(offset + length, edid.count - 1)])
                var line = "CTA HDR static metadata, \(length) bytes:"
                if bytes.count > 3 {
                    let maxCode = Double(bytes[3])
                    let maximum = 50 * pow(2, maxCode / 32)
                    line += String(format: " desired max %.1f nits (code %d)", maximum, bytes[3])
                    if bytes.count > 4 { line += String(format: ", max frame-average %.1f nits (code %d)", 50 * pow(2, Double(bytes[4]) / 32), bytes[4]) }
                    if bytes.count > 5 {
                        let minimum = maximum * pow(Double(bytes[5]) / 255, 2) / 100
                        line += String(format: ", desired min %.3f nits (code %d)", minimum, bytes[5])
                    }
                } else {
                    line += " no luminance values"
                }
                found.append(line)
            }
            offset += 1 + length
        }
    }
    return found
}

print("1. EDID")
var iterator: io_iterator_t = 0
IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator)
while case let entry = IOIteratorNext(iterator), entry != 0 {
    defer { IOObjectRelease(entry) }
    guard let service = avCreate(kCFAllocatorDefault, entry)?.takeRetainedValue() else { continue }
    var data: Unmanaged<CFData>?
    guard avEDID(service, &data) == KERN_SUCCESS, let edid = data.map({ [UInt8]($0.takeRetainedValue() as Data) }), edid.count >= 128 else { continue }
    let vendorCode = UInt32(edid[8]) << 8 | UInt32(edid[9])
    let product = UInt32(edid[10]) | UInt32(edid[11]) << 8
    print("  \(monitorName(edid)): \(edid.count) bytes, \(edid.count / 128 - 1) extension block(s), product \(hex(product)), vendor code \(hex(vendorCode)), EDID \(edid[18]).\(edid[19])")
    let lines = ctaLuminance(edid)
    if lines.isEmpty { print("    no luminance in any extension block") }
    for line in lines { print("    \(line)") }
}

// MARK: 2. The I/O registry

print("\n2. I/O registry, framebuffers (macOS's own reading of the EDID)")
func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
    IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
}

/// Keys anywhere under a dictionary whose name suggests a luminance or a brightness range.
func luminanceKeys(_ value: Any, path: String, into found: inout [String]) {
    if let dictionary = value as? [String: Any] {
        for (key, inner) in dictionary.sorted(by: { $0.key < $1.key }) {
            let lower = key.lowercased()
            let named = lower.contains("lumin") || lower.contains("nit") || lower.contains("candela") || lower.contains("brightness") || lower.contains("headroom")
            if named, !(inner is [String: Any]), !(inner is [Any]) { found.append("\(path)\(key) = \(inner)") }
            luminanceKeys(inner, path: "\(path)\(key).", into: &found)
        }
    } else if let array = value as? [Any] {
        for (index, inner) in array.prefix(4).enumerated() { luminanceKeys(inner, path: "\(path)[\(index)].", into: &found) }
    }
}

IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOMobileFramebufferShim"), &iterator)
var framebuffer = 0
while case let entry = IOIteratorNext(iterator), entry != 0 {
    defer { IOObjectRelease(entry) }
    framebuffer += 1
    guard let attributes = property(entry, "DisplayAttributes") as? [String: Any] else {
        print("  #\(framebuffer): no display attached")
        continue
    }
    let product = attributes["ProductAttributes"] as? [String: Any]
    let name = product?["ProductName"] as? String ?? "unnamed"
    print("  #\(framebuffer) \(name)")
    if let luminance = attributes["Luminance"] as? [String: NSNumber] {
        let nits = luminance.mapValues { String(format: "%.2f", $0.doubleValue / 65536) }
        print("    Luminance (16.16): max \(nits["Max"] ?? "?"), frame average \(nits["MaxFrameAverage"] ?? "?"), min \(nits["Min"] ?? "?")")
    } else {
        print("    Luminance: not given")
    }
    var found: [String] = []
    luminanceKeys(attributes, path: "", into: &found)
    for line in found where !line.hasPrefix("Luminance.") { print("    \(line)") }
}

// Backlight entries carry figures for built-in panels.
print("\n   backlight entries with luminance-like keys")
for className in ["AppleARMBacklight", "IOMobileFramebufferShim"] {
    IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator)
    while case let entry = IOIteratorNext(iterator), entry != 0 {
        defer { IOObjectRelease(entry) }
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(entry, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dictionary = properties?.takeRetainedValue() as? [String: Any] else { continue }
        var found: [String] = []
        luminanceKeys(dictionary.filter { $0.key != "DisplayAttributes" }, path: "", into: &found)
        if !found.isEmpty { print("  \(className): " + found.prefix(8).joined(separator: "; ")) }
    }
}

// MARK: 3. ColorSync

print("\n3. ColorSync, the profile in use")
var onlineCount: UInt32 = 0
CGGetOnlineDisplayList(0, nil, &onlineCount)
var online = [CGDirectDisplayID](repeating: 0, count: Int(onlineCount))
CGGetOnlineDisplayList(onlineCount, &online, &onlineCount)
let screens = Dictionary(uniqueKeysWithValues: NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, NSScreen)? in
    guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
    return (CGDirectDisplayID(number.uint32Value), screen)
})
for id in online {
    let name = screens[id]?.localizedName ?? "display \(id)"
    var line = "  \(name): "
    if let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
       let profile = ColorSyncProfileCreateWithDisplayID(id)?.takeRetainedValue() {
        _ = uuid
        if let tag = ColorSyncProfileCopyTag(profile, "lumi" as CFString)?.takeRetainedValue() as Data?, tag.count >= 20 {
            // XYZType: 'XYZ ', 4 reserved, then X, Y, Z as s15Fixed16. Y is the luminance.
            let bytes = [UInt8](tag)
            let y = Int32(bitPattern: UInt32(bytes[12]) << 24 | UInt32(bytes[13]) << 16 | UInt32(bytes[14]) << 8 | UInt32(bytes[15]))
            line += String(format: "luminance tag %.1f cd/m²", Double(y) / 65536)
        } else {
            line += "no luminance tag"
        }
        if let description = ColorSyncProfileCopyDescriptionString(profile)?.takeRetainedValue() { line += " (profile \"\(description)\")" }
    } else {
        line += "no profile"
    }
    print(line)
}

// MARK: 4. AppKit

print("\n4. AppKit headroom (with HDR on, the potential headroom is the peak over reference white)")
for (id, screen) in screens.sorted(by: { $0.key < $1.key }) {
    print("  \(screen.localizedName) (display \(id)): now \(screen.maximumExtendedDynamicRangeColorComponentValue), potential \(screen.maximumPotentialExtendedDynamicRangeColorComponentValue), reference \(screen.maximumReferenceExtendedDynamicRangeColorComponentValue)")
}
