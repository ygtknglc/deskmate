import CoreGraphics
import ImageIO
import Foundation
let size = 1024
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
// The selected preview: charcoal squircle and a single blue open book.
ctx.translateBy(x: 74, y: 74)
ctx.scaleBy(x: 876.0 / 252.0, y: 876.0 / 252.0)
ctx.setFillColor(CGColor(srgbRed: 26.0/255, green: 29.0/255, blue: 33.0/255, alpha: 1))
ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 252, height: 252), cornerWidth: 55, cornerHeight: 55, transform: nil))
ctx.fillPath()
ctx.setStrokeColor(CGColor(srgbRed: 72.0/255, green: 131.0/255, blue: 247.0/255, alpha: 1))
ctx.setLineWidth(9); ctx.setLineJoin(.round); ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: 126, y: 65))
ctx.addCurve(to: CGPoint(x: 53, y: 79), control1: CGPoint(x: 97, y: 77), control2: CGPoint(x: 77, y: 83))
ctx.addLine(to: CGPoint(x: 53, y: 181))
ctx.addCurve(to: CGPoint(x: 126, y: 169), control1: CGPoint(x: 83, y: 185), control2: CGPoint(x: 104, y: 177))
ctx.addCurve(to: CGPoint(x: 199, y: 181), control1: CGPoint(x: 151, y: 180), control2: CGPoint(x: 174, y: 184))
ctx.addLine(to: CGPoint(x: 199, y: 79))
ctx.addCurve(to: CGPoint(x: 126, y: 65), control1: CGPoint(x: 173, y: 83), control2: CGPoint(x: 150, y: 77))
ctx.closePath(); ctx.strokePath()
ctx.move(to: CGPoint(x: 126, y: 68)); ctx.addLine(to: CGPoint(x: 126, y: 166)); ctx.strokePath()
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil); CGImageDestinationFinalize(dest)
