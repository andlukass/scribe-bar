// Run from mac/ with swift ../packaging/make-icon.swift, then iconutil -c icns AppIcon.iconset.
import AppKit

// Regenerate the panel mark and Finder icon from the same six bars.
func drawMark(_ context: CGContext, in rect: CGRect, shadow: Bool) {
    context.saveGState()
    context.translateBy(x: rect.minX, y: rect.minY)
    let scale = rect.width / 106
    context.scaleBy(x: scale, y: scale)
    let face = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 106, height: 106),
                      cornerWidth: 27, cornerHeight: 27, transform: nil)
    if shadow {
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -2 * scale), blur: 3 * scale,
                          color: CGColor(gray: 0, alpha: 0.26))
        context.addPath(face)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fillPath()
        context.restoreGState()
    }
    context.addPath(face)
    context.clip()
    let gradient = CGGradient(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        colorComponents: [0.18, 0.62, 1, 1, 0, 0.42, 0.95, 1], locations: [0, 1], count: 2)!
    context.drawLinearGradient(gradient, start: CGPoint(x: 53, y: 106), end: CGPoint(x: 53, y: 0), options: [])
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    for (index, height) in [18, 44, 68, 36, 54, 24].enumerated() {
        let bar = CGRect(x: 23 + index * 11, y: 51 - height / 2, width: 6, height: height)
        context.addPath(CGPath(roundedRect: bar, cornerWidth: 3, cornerHeight: 3, transform: nil))
    }
    context.fillPath()
    context.restoreGState()
}

func render(_ pixels: Int, appIcon: Bool) throws -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
    let inset = appIcon ? CGFloat(pixels) * 0.1 : 0
    let bounds = CGRect(x: 0, y: 0, width: pixels, height: pixels)
    context.clear(bounds)
    drawMark(context, in: bounds.insetBy(dx: inset, dy: inset), shadow: appIcon)
    return bitmap.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(atPath: "AppIcon.iconset", withIntermediateDirectories: true)
try render(256, appIcon: false).write(to: URL(fileURLWithPath: "ScribeMark.png"))
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        let path = "AppIcon.iconset/icon_\(size)x\(size)\(suffix).png"
        try render(size * scale, appIcon: true).write(to: URL(fileURLWithPath: path))
    }
}
