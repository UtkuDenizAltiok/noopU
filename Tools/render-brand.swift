// swift Tools/render-brand.swift
// Original noopU artwork. Draw each platform size from the path so the small icons
// keep clean edges. No fonts, image inputs, external downloads or design software.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int) -> CGColor {
    let values = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255.0 }
    return CGColor(colorSpace: rgb, components: values + [1])!
}
func gradient(_ colors: [Int]) -> CGGradient {
    CGGradient(colorsSpace: rgb, colors: colors.map(color) as CFArray, locations: nil)!
}
let mintTile = [0x174741, 0x0C2327, 0x08141C]
let navyTile = [0x283F71, 0x122545, 0x0D1328]
let ink = [0x83F9CE, 0x44EDB5, 0x13C9AA]
let ice = [0xB2E7FF, 0x78CAFF, 0x6494FF]
let tileSize: CGFloat = 1000
func icon(_ file: String, size: Int, navy: Bool = false, mac: Bool = false) {
    let alpha: CGImageAlphaInfo = mac ? .premultipliedLast : .noneSkipLast
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: 0, space: rgb, bitmapInfo: alpha.rawValue)!
    context.translateBy(x: 0, y: CGFloat(size))
    context.scaleBy(x: CGFloat(size) / tileSize, y: -CGFloat(size) / tileSize)
    if mac {
        let inset: CGFloat = size <= 32 ? 55 : 88
        context.translateBy(x: inset, y: inset)
        context.scaleBy(x: 1 - 2 * inset / tileSize, y: 1 - 2 * inset / tileSize)
        let box = CGRect(x: 0, y: 0, width: tileSize, height: tileSize)
        context.addPath(CGPath(roundedRect: box, cornerWidth: 222, cornerHeight: 222, transform: nil))
        context.clip()
    }
    let extend: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    context.drawLinearGradient(gradient(navy ? navyTile : mintTile), start: CGPoint(x: 90, y: 0),
                               end: CGPoint(x: 825, y: 940), options: extend)
    context.saveGState()
    context.setLineWidth(156)
    context.setLineCap(.round)
    context.move(to: CGPoint(x: 252, y: 222))
    context.addLine(to: CGPoint(x: 252, y: 527))
    context.addCurve(to: CGPoint(x: 500, y: 775), control1: CGPoint(x: 252, y: 664),
                     control2: CGPoint(x: 363, y: 775))
    context.addCurve(to: CGPoint(x: 748, y: 527), control1: CGPoint(x: 637, y: 775),
                     control2: CGPoint(x: 748, y: 664))
    context.addLine(to: CGPoint(x: 748, y: 436))
    context.replacePathWithStrokedPath()
    context.clip()
    context.drawLinearGradient(gradient(navy ? ice : ink), start: CGPoint(x: 205, y: 149),
                               end: CGPoint(x: 802, y: 777), options: extend)
    context.restoreGState()
    context.setFillColor(color(0xF6FFFD))
    context.fillEllipse(in: CGRect(x: 670, y: 144, width: 156, height: 156))
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: file) as CFURL,
                                              UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest), "Could not write \(file)")
}
let ios = "StrandiOS/Resources/Assets.xcassets"
icon("\(ios)/AppIcon.appiconset/icon_1024.png", size: 1024)
icon("\(ios)/AppIcon-Navy.appiconset/icon_1024.png", size: 1024, navy: true)
icon("NOOPWatch/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png", size: 1024)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let name = "icon_\(points)x\(points)\(suffix).png"
        icon("Strand/Resources/Assets.xcassets/AppIcon.appiconset/\(name)", size: points * scale, mac: true)
    }
}
