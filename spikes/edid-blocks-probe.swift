// EDID blocks probe. Read-only: it sends nothing to a monitor, changes nothing, and prints no
// serial number or UUID.
//
// It answers: what does each external monitor's EDID carry, block by block? It names every
// CTA-861 data block, so a missing HDR static metadata block (where a monitor would give its
// luminance) shows at a glance. Written for "why does the Lenovo show no nits".
//
//   swiftc -O spikes/edid-blocks-probe.swift -o /tmp/edid-blocks-probe && /tmp/edid-blocks-probe
import Foundation
import IOKit
let ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)!
typealias AVCreate = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
typealias AVEDID = @convention(c) (CFTypeRef, UnsafeMutablePointer<Unmanaged<CFData>?>) -> IOReturn
let avCreate = unsafeBitCast(dlsym(ioKit, "IOAVServiceCreateWithService"), to: AVCreate.self)
let avEDID = unsafeBitCast(dlsym(ioKit, "IOAVServiceCopyEDID"), to: AVEDID.self)
func name(_ e: [UInt8]) -> String {
    for o in stride(from: 54, through: 108, by: 18) where e[o] == 0 && e[o+1] == 0 && e[o+3] == 0xFC {
        return String(decoding: e[(o+5)..<(o+18)], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return "unnamed"
}
let tags = [1: "audio", 2: "video", 3: "vendor-specific", 4: "speaker", 5: "VESA DTC", 7: "extended"]
let ext = [0: "video capability", 5: "colorimetry", 6: "HDR static metadata", 7: "HDR dynamic metadata", 13: "video format preference", 14: "YCbCr 4:2:0 video", 15: "YCbCr 4:2:0 capability map", 0x78: "HDMI forum EDID ext override", 0x79: "HDMI forum sink capability"]
var it: io_iterator_t = 0
IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &it)
while case let entry = IOIteratorNext(it), entry != 0 {
    defer { IOObjectRelease(entry) }
    guard let s = avCreate(kCFAllocatorDefault, entry)?.takeRetainedValue() else { continue }
    var d: Unmanaged<CFData>?
    guard avEDID(s, &d) == KERN_SUCCESS, let e = d.map({ [UInt8]($0.takeRetainedValue() as Data) }), e.count >= 128 else { continue }
    print("\(name(e)): EDID \(e[18]).\(e[19]), \(e.count / 128 - 1) extension(s); input byte 0x\(String(e[20], radix: 16)) (\(e[20] & 0x80 != 0 ? "digital" : "analog")), gamma \(Double(Int(e[23]) + 100) / 100)")
    // Base block descriptors other than timings
    for o in stride(from: 54, through: 108, by: 18) where e[o] == 0 && e[o+1] == 0 {
        print("  descriptor tag 0x\(String(e[o+3], radix: 16))")
    }
    var b = 128
    while b + 128 <= e.count {
        defer { b += 128 }
        print("  block \(b/128): tag 0x\(String(e[b], radix: 16)) rev \(e[b+1])")
        guard e[b] == 0x02 else { continue }
        let end = b + Int(e[b+2]); var o = b + 4
        while o < end {
            let t = Int(e[o] >> 5), l = Int(e[o] & 0x1F)
            if t == 7, l >= 1 { print("    extended tag \(e[o+1]) (\(ext[Int(e[o+1])] ?? "other")), \(l) bytes: \(e[(o+1)...(o+l)].map { String(format: "%02x", $0) }.joined(separator: " "))") }
            else if t == 3, l >= 3 { print("    vendor-specific OUI \(String(format: "%02x%02x%02x", e[o+3], e[o+2], e[o+1])), \(l) bytes") }
            else { print("    \(tags[t] ?? "tag \(t)"), \(l) bytes") }
            o += 1 + l
        }
    }
}
