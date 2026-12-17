import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let W = 1024
let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: W, height: W, bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.translateBy(x: 0, y: 1024); ctx.scaleBy(x: 1, y: -1)

func col(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    return CGColor(red: CGFloat((hex >> 16) & 0xff) / 255.0,
                   green: CGFloat((hex >> 8) & 0xff) / 255.0,
                   blue: CGFloat(hex & 0xff) / 255.0, alpha: a)
}
func mix(_ a: CGColor, _ b: CGColor, _ t: CGFloat) -> CGColor {
    let ca = a.components!, cb = b.components!
    return CGColor(red: ca[0] + (cb[0]-ca[0])*t, green: ca[1] + (cb[1]-ca[1])*t,
                   blue: ca[2] + (cb[2]-ca[2])*t, alpha: 1)
}

// Main rounded-square tile
let tile = CGRect(x: 54, y: 54, width: 916, height: 916)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 210, cornerHeight: 210, transform: nil)
ctx.addPath(tilePath); ctx.clip()

// Deep teal-to-midnight background
let bg = CGGradient(colorsSpace: cs, colors: [col(0x0B3A44), col(0x082E3E), col(0x06182D)] as CFArray,
                    locations: [0, 0.55, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 130, y: 20), end: CGPoint(x: 870, y: 1050), options: [])

// Soft cyan halo behind the meter
let halo = CGGradient(colorsSpace: cs, colors: [col(0x32F5DA, 0.27), col(0x1AA9E6, 0.10), col(0x071830, 0)] as CFArray,
                      locations: [0, 0.55, 1])!
ctx.drawRadialGradient(halo, startCenter: CGPoint(x: 512, y: 470), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 470), endRadius: 470, options: [])

// Faint outer highlight
ctx.setLineWidth(3.5)
ctx.setStrokeColor(col(0xFFFFFF, 0.13))
ctx.addPath(CGPath(roundedRect: tile.insetBy(dx: 7, dy: 7), cornerWidth: 205, cornerHeight: 205, transform: nil))
ctx.strokePath()

let center = CGPoint(x: 512, y: 492)
let ringR: CGFloat = 326
let ringW: CGFloat = 62

// Ring track
ctx.setLineCap(.round)
ctx.setLineWidth(ringW)
ctx.setStrokeColor(col(0xFFFFFF, 0.135))
ctx.addArc(center: center, radius: ringR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

// Progress arc (72%, from top around the right side)
let startA = -CGFloat.pi / 2
let sweep = CGFloat.pi * 2 * 0.72
let n = 120
for i in 0..<n {
    let t0 = CGFloat(i) / CGFloat(n)
    let t1 = CGFloat(i + 1) / CGFloat(n)
    let c = mix(col(0x69FFE0), col(0x47B9FF), t0)
    ctx.setStrokeColor(c)
    ctx.setLineWidth(ringW)
    ctx.addArc(center: center, radius: ringR,
               startAngle: startA + sweep * t0,
               endAngle: startA + sweep * t1 + 0.006, clockwise: false)
    ctx.strokePath()
}
// Gold dot at the end of the arc
let endA = startA + sweep
let dotP = CGPoint(x: center.x + ringR * cos(endA), y: center.y + ringR * sin(endA))
ctx.setFillColor(col(0xFFD35E)); ctx.fillEllipse(in: CGRect(x: dotP.x - 34, y: dotP.y - 34, width: 68, height: 68))
ctx.setFillColor(col(0xFFF6C7)); ctx.fillEllipse(in: CGRect(x: dotP.x - 15, y: dotP.y - 15, width: 30, height: 30))

// Small scale ticks around the ring (subtle)
for k in 0..<40 {
    let a = startA + sweep * CGFloat(k) / 39
    let r0 = ringR - 51
    let r1 = ringR - 40
    ctx.setLineWidth(4)
    ctx.setStrokeColor(col(0xFFFFFF, k % 5 == 0 ? 0.36 : 0.17))
    ctx.move(to: CGPoint(x: center.x + r0 * cos(a), y: center.y + r0 * sin(a)))
    ctx.addLine(to: CGPoint(x: center.x + r1 * cos(a), y: center.y + r1 * sin(a)))
    ctx.strokePath()
}

// Three rounded usage bars
let barW: CGFloat = 76
let gap: CGFloat = 32
let baseY: CGFloat = 637
let heights: [CGFloat] = [153, 275, 397]
let left = center.x - (3 * barW + 2 * gap) / 2
for i in 0..<3 {
    let x = left + CGFloat(i) * (barW + gap)
    let h = heights[i]
    let r = CGRect(x: x, y: baseY - h, width: barW, height: h)
    let p = CGPath(roundedRect: r, cornerWidth: 28, cornerHeight: 28, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 45, color: col(0x000000, 0.45))
    ctx.addPath(p); ctx.clip()
    let top = i == 2 ? col(0xFFE27A) : col(0x7BFFE6)
    let bot = i == 2 ? col(0xF5A72D) : col(0x2CB4E8)
    let g = CGGradient(colorsSpace: cs, colors: [top, bot] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: x, y: baseY - h), end: CGPoint(x: x + barW, y: baseY), options: [])
    ctx.restoreGState()

    // top highlight pill
    let hl = CGRect(x: x + 20, y: baseY - h + 16, width: barW - 40, height: 15)
    ctx.setFillColor(col(0xFFFFFF, 0.34))
    ctx.addPath(CGPath(roundedRect: hl, cornerWidth: 7.5, cornerHeight: 7.5, transform: nil)); ctx.fillPath()
}

// Baseline
ctx.setLineWidth(9); ctx.setLineCap(.round); ctx.setStrokeColor(col(0xFFFFFF, 0.30))
ctx.move(to: CGPoint(x: left - 22, y: baseY + 24)); ctx.addLine(to: CGPoint(x: left + 3 * barW + 2 * gap + 22, y: baseY + 24))
ctx.strokePath()

// Small up arrow top-left inside ring to hint upload/download
ctx.setStrokeColor(col(0x8AF3FF, 0.9)); ctx.setLineWidth(13); ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: 512, y: 200)); ctx.addLine(to: CGPoint(x: 512, y: 132))
ctx.move(to: CGPoint(x: 478, y: 166)); ctx.addLine(to: CGPoint(x: 512, y: 132))
ctx.move(to: CGPoint(x: 546, y: 166)); ctx.addLine(to: CGPoint(x: 512, y: 132))
ctx.strokePath()

// Save PNG
let image = ctx.makeImage()!
let defaultURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("AppIcon.png")
let url = CommandLine.arguments.count > 1 ? URL(fileURLWithPath: CommandLine.arguments[1]) : defaultURL
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("wrote", url.path)
