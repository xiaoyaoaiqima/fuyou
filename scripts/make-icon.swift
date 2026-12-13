import AppKit
import CoreGraphics
import ImageIO
import Foundation
import UniformTypeIdentifiers

// 生成蜉蝣应用图标：1024 画布，Big Sur squircle（824×824，圆角 185.4），
// 夜空渐变底 + 琥珀色圆体「FY」字标居中。
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
ctx.addPath(CGPath(roundedRect: body, cornerWidth: 185.4, cornerHeight: 185.4, transform: nil))
ctx.clip()

let colors = [CGColor(srgbRed: 0.09, green: 0.09, blue: 0.22, alpha: 1),
              CGColor(srgbRed: 0.17, green: 0.17, blue: 0.40, alpha: 1)] as CFArray
ctx.drawLinearGradient(CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1])!,
                       start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

// FY 字标：系统圆体加粗，按大写高度做光学居中
let base = NSFont.systemFont(ofSize: 380, weight: .bold)
let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: 380)!
let attr = NSAttributedString(string: "FY", attributes: [
    .font: font,
    .foregroundColor: NSColor(srgbRed: 0.99, green: 0.75, blue: 0.18, alpha: 1),
])
let size = attr.size()
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
// 底边框含下伸部：基线 = 512 - capHeight/2，y = 基线 + descender（负值），再微调 -6 找平视觉重心
attr.draw(at: NSPoint(x: 512 - size.width / 2, y: 512 - font.capHeight / 2 + font.descender - 6))
NSGraphicsContext.restoreGraphicsState()

let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL,
                                           UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
print("已生成 \(CommandLine.arguments[1])")
