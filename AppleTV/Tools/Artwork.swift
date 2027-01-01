import CoreGraphics
// Run with Swift on macOS to regenerate the procedural background and icon layers.
import Foundation
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: "Sources/Assets.xcassets")
let brand = root.appendingPathComponent("App Icon & Top Shelf Image.brandassets")
func json(_ url: URL, _ values: [String: Any]) throws {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    var object = values
    object["info"] = ["author": "xcode", "version": 1]
    try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(
        to: url.appendingPathComponent("Contents.json"))
}
func paint(_ url: URL, _ w: Int, _ h: Int, opaque: Bool = true, _ draw: (CGContext) -> Void) {
    let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 4 * w,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue)!
    c.translateBy(x: 0, y: CGFloat(h))
    c.scaleBy(x: 1, y: -1)
    draw(c)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, c.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
}
func hash(_ a: Int, _ b: Int) -> Double {
    var v = UInt64(truncatingIfNeeded: a &* 179_424_691 &+ b &* 99_999_989)
    v ^= v >> 30
    v &*= 0xbf58_476d_1ce4_e5b9
    v ^= v >> 27
    v &*= 0x94d0_49bb_1331_11eb
    v ^= v >> 31
    return Double(v & 65535) / 65535
}
func noise(_ x: Double, _ y: Double) -> Double {
    let a = Int(floor(x))
    let b = Int(floor(y))
    let u = x - floor(x)
    let v = y - floor(y)
    let s = u * u * (3 - 2 * u)
    let t = v * v * (3 - 2 * v)
    return (hash(a, b) * (1 - s) + hash(a + 1, b) * s) * (1 - t)
        + (hash(a, b + 1) * (1 - s) + hash(a + 1, b + 1) * s) * t
}
func byte(_ x: Double) -> UInt8 { UInt8(max(0, min(x, 255))) }
func orbit(_ c: CGContext, _ width: Int, _ height: Int) {
    let b = c.data!.assumingMemoryBound(to: UInt8.self)
    let scale = Double(width) / 1920
    for j in 0..<height {
        let y = Double(j) / scale
        for i in 0..<width {
            let x = Double(i) / scale
            let k = 4 * (j * width + i)
            let grain = hash(i, j)
            let dx = x - 1590
            let dy = y - 1590
            let rad = 1370.0
            let d = hypot(dx, dy) - rad
            let limb = exp(-abs(d) / 4.5)
            let haze = exp(-abs(d) / 53)
            let sun = exp(-pow((x - 1280) / 310, 2))
            let mask = min(1, max(0, (x - 430) / 600)) * min(1, max(0, (640 - y) / 230))
            var r = 0.0
            var g = 0.0
            var bl = 0.0
            if d > 0 {
                let neb = pow(noise(x / 230, y / 135) + 0.35 * noise(x / 63, y / 41), 2)
                r = neb * 5 + haze * 14
                g = neb * 14 + haze * 64
                bl = neb * 35 + haze * 131
                if grain > 0.99932 {
                    let light = hash(i + 999, j) * 205
                    r += light
                    g += light
                    bl += light
                }
            } else {
                let z = sqrt(max(0, rad * rad - dx * dx - dy * dy))
                let u = dx * 0.008 + z * 0.002
                let v = z * 0.0075 + dx * 0.003
                let shape =
                    noise(u, v) + noise(u * 3, v * 3) * 0.35 + noise(u * 9, v * 9) * 0.19 + noise(u * 24, v * 24)
                    * 0.09
                let ridge = pow(abs(noise(u * 4, v * 4) - 0.5) * 2, 2)
                let clouds =
                    pow(max(0, noise(u * 2 + shape, v * 2) + 0.42 * noise(u * 9, v * 8) + ridge * 0.23 - 0.5), 3)
                    * 0.48
                let texture = clouds + 0.1 * noise(u * 44, v * 45)
                let glow = exp(d / 150)
                r = 6 * glow + texture * 100
                g = 35 * glow + texture * 150
                bl = 82 * glow + texture * 161
                if shape > 0.84 {
                    let density = pow(max(0, noise(u * 7, v * 6) + noise(u * 3, v * 4) + 0.3 * grain - 1.42), 2)
                    let towns = pow(grain, 7) * density * 1250
                    r += towns
                    g += towns * 0.79
                    bl += towns * 0.52
                }
                r += haze * 10
                g += haze * 52
                bl += haze * 89
            }
            let sparkle = sun * (exp(-abs(d) / 10) * 105 + haze * 54)
            let n = (grain - 0.5) * 3
            b[k] = byte(5 + (r + limb * 99 + sparkle + n) * mask)
            b[k + 1] = byte(10 + (g + limb * 171 + sparkle + n) * mask)
            b[k + 2] = byte(20 + (bl + limb * 202 + sparkle + n) * mask)
            b[k + 3] = 255
        }
    }
}
// Use the same locally bundled Starlink wordmark as the live header.
let logoURL = root.appendingPathComponent("StarlinkLogo.imageset/logo_white.png")
guard let source = CGImageSourceCreateWithURL(logoURL as CFURL, nil),
      let logo = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fatalError("Missing Starlink wordmark")
}
func mark(_ c: CGContext, width: Double, height: Double) {
    let w = min(width * 0.76, height * 1.38)
    let h = w * Double(logo.height) / Double(logo.width)
    c.saveGState()
    c.translateBy(x: width / 2, y: height / 2)
    c.scaleBy(x: 1, y: -1)
    c.interpolationQuality = .high
    c.draw(logo, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
    c.restoreGState()
}
try json(root, [:])
let art = root.appendingPathComponent("Horizon.imageset")
try json(art, ["images": [["idiom": "universal", "filename": "Earth.png", "scale": "1x"]]])
paint(art.appendingPathComponent("Earth.png"), 2880, 960) { orbit($0, 2880, 960) }
var assets = [[String: String]]()
for (label, role, size, w, h) in [
    ("App Icon", "primary-app-icon", "400x240", 400, 240),
    ("App Icon Large", "primary-app-icon", "1280x768", 1280, 768),
    ("Top Shelf Image", "top-shelf-image", "1920x720", 1920, 720),
    ("Top Shelf Image Wide", "top-shelf-image-wide", "2320x720", 2320, 720),
] {
    let icon = label.contains("Icon")
    let folder = label + (icon ? ".imagestack" : ".imageset")
    assets.append(["filename": folder, "idiom": "tv", "role": role, "size": size])
    let url = brand.appendingPathComponent(folder)
    if icon {
        try json(url, ["layers": [["filename": "Mark.imagestacklayer"], ["filename": "Sky.imagestacklayer"]]])
    }
    for layer in icon ? ["Mark", "Sky"] : ["Shelf"] {
        let loc = url.appendingPathComponent(layer + ".imagestacklayer")
        if icon { try json(loc, [:]) }
        let content = icon ? loc.appendingPathComponent("Content.imageset") : url
        var images = [[String: String]]()
        for scale in w == 1280 ? [1] : [1, 2] {
            let file = "layer-\(scale).png"
            images.append(["filename": file, "idiom": "tv", "scale": "\(scale)x"])
            try json(content, ["images": images])
            paint(content.appendingPathComponent(file), w * scale, h * scale, opaque: layer != "Mark") { c in
                c.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
                if layer != "Mark" {
                    let gradient = CGGradient(
                        colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: [
                            CGColor(red: 0.01, green: 0.03, blue: 0.1, alpha: 1),
                            CGColor(red: 0.03, green: 0.23, blue: 0.46, alpha: 1),
                        ] as CFArray, locations: nil)!
                    c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: w, y: h), options: [])
                }
                if layer != "Sky" { mark(c, width: Double(w), height: Double(h)) }
            }
        }
    }
}
try json(brand, ["assets": assets])
