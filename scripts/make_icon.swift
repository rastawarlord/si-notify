// Draws the app icon. Run: swift scripts/make_icon.swift <output.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { CGColor(colorSpace: space, components: [r, g, b, 1])! }

// Background: indigo to violet.
let gradient = CGGradient(colorsSpace: space, colors: [color(0.16, 0.13, 0.45), color(0.48, 0.24, 0.85)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: side, y: side), options: [])

// Bell (origin is bottom-left).
ctx.setFillColor(color(1, 1, 1))
let bell = CGMutablePath()
bell.move(to: CGPoint(x: 232, y: 336))
bell.addCurve(to: CGPoint(x: 312, y: 560), control1: CGPoint(x: 300, y: 390), control2: CGPoint(x: 312, y: 450))
bell.addCurve(to: CGPoint(x: 512, y: 770), control1: CGPoint(x: 312, y: 690), control2: CGPoint(x: 400, y: 770))
bell.addCurve(to: CGPoint(x: 712, y: 560), control1: CGPoint(x: 624, y: 770), control2: CGPoint(x: 712, y: 690))
bell.addCurve(to: CGPoint(x: 792, y: 336), control1: CGPoint(x: 712, y: 450), control2: CGPoint(x: 724, y: 390))
bell.closeSubpath()
ctx.addPath(bell)
ctx.fillPath()
ctx.fillEllipse(in: CGRect(x: 474, y: 742, width: 76, height: 76))
ctx.fillEllipse(in: CGRect(x: 442, y: 216, width: 140, height: 100))

// Orange alert dot with a ring in the background color.
ctx.setFillColor(color(0.36, 0.20, 0.70))
ctx.fillEllipse(in: CGRect(x: 614, y: 624, width: 220, height: 220))
ctx.setFillColor(color(1, 0.58, 0.16))
ctx.fillEllipse(in: CGRect(x: 640, y: 650, width: 168, height: 168))

let url = URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL
let out = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(out))
