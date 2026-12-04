import AppKit

// 将原生绘制的终端图案导出为安装脚本所需的原始图像。
func writeIcon(to output: URL) throws {
    let size = 1024
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        throw CocoaError(.fileWriteUnknown)
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    defer { NSGraphicsContext.restoreGraphicsState() }

    let outline = NSBezierPath(roundedRect: NSRect(x: 52, y: 52, width: 920, height: 920),
                               xRadius: 225, yRadius: 225)
    NSColor(srgbRed: 0.66, green: 0.74, blue: 0.76, alpha: 1).setFill()
    outline.fill()

    let screen = NSBezierPath(roundedRect: NSRect(x: 80, y: 80, width: 864, height: 864),
                              xRadius: 196, yRadius: 196)
    NSColor(srgbRed: 0.06, green: 0.09, blue: 0.11, alpha: 1).setFill()
    screen.fill()

    let prompt = NSBezierPath()
    prompt.move(to: NSPoint(x: 235, y: 660))
    prompt.line(to: NSPoint(x: 405, y: 512))
    prompt.line(to: NSPoint(x: 235, y: 364))
    prompt.lineWidth = 72
    prompt.lineCapStyle = .round
    prompt.lineJoinStyle = .round
    NSColor(srgbRed: 0.30, green: 0.93, blue: 0.57, alpha: 1).setStroke()
    prompt.stroke()

    let cursor = NSBezierPath(roundedRect: NSRect(x: 512, y: 351, width: 266, height: 67),
                              xRadius: 33, yRadius: 33)
    NSColor(srgbRed: 0.30, green: 0.93, blue: 0.57, alpha: 1).setFill()
    cursor.fill()

    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try png.write(to: output, options: .withoutOverwriting)
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("用法：BuildIcon <输出图像路径>\n".utf8))
    exit(2)
}
try writeIcon(to: URL(fileURLWithPath: CommandLine.arguments[1]))
