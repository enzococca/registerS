import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let out = CommandLine.arguments[1]
let size = 1024
let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let s = CGFloat(size)
// background gradient
let colors = [CGColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1), CGColor(red: 0.18, green: 0.18, blue: 0.20, alpha: 1)] as CFArray
let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
// white ring
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
ctx.setLineWidth(s * 0.055)
ctx.strokeEllipse(in: CGRect(x: s * 0.17, y: s * 0.17, width: s * 0.66, height: s * 0.66))
// red circle
ctx.setFillColor(CGColor(red: 0.90, green: 0.22, blue: 0.21, alpha: 1))
ctx.fillEllipse(in: CGRect(x: s * 0.27, y: s * 0.27, width: s * 0.46, height: s * 0.46))
let img = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, img, nil)
CGImageDestinationFinalize(dest)
print("wrote \(out)")
