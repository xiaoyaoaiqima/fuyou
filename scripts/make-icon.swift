import CoreGraphics
import ImageIO
import Foundation
import UniformTypeIdentifiers

// 生成蜉蝣应用图标：1024 画布，Big Sur squircle（824×824 居中，圆角 185.4），
// 夜空渐变底 + 琥珀色蜉蝣剪影（两片半透明翅、胶囊腹、两根尾丝、圆头）。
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

// 翅膀：蜉蝣翅膀向上立成 V 形，半透明白
for (cx, ang) in [(438.0, 1.04), (586.0, -1.04)] {
    ctx.saveGState()
    ctx.translateBy(x: cx, y: 688)
    ctx.rotate(by: ang)
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.28))
    ctx.fillEllipse(in: CGRect(x: -128, y: -46, width: 256, height: 92))
    ctx.restoreGState()
}

// 腹部（细长的胶囊）
let amber = CGColor(srgbRed: 0.99, green: 0.75, blue: 0.18, alpha: 1)
ctx.setStrokeColor(amber)
ctx.setLineWidth(40)
ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: 512, y: 338))
ctx.addLine(to: CGPoint(x: 512, y: 598))
ctx.strokePath()

// 尾丝 ×2（细长）
ctx.setLineWidth(13)
for tx in [434.0, 590.0] {
    ctx.move(to: CGPoint(x: 512, y: 326))
    ctx.addLine(to: CGPoint(x: tx, y: 152))
    ctx.strokePath()
}

// 头
ctx.setFillColor(amber)
ctx.fillEllipse(in: CGRect(x: 476, y: 594, width: 72, height: 72))

let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL,
                                           UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
print("已生成 \(CommandLine.arguments[1])")
