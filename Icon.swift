import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1])

func draw(_ side: Int) -> Data {
  let image = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  let context = NSGraphicsContext(bitmapImageRep: image)!
  NSGraphicsContext.current = context
  let scale = CGFloat(side) / 1024
  context.cgContext.scaleBy(x: scale, y: scale)

  let surface = NSBezierPath(
    roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 192, yRadius: 192)
  let top = NSColor(srgbRed: 0.13, green: 0.76, blue: 0.89, alpha: 1)
  let bottom = NSColor(srgbRed: 0.05, green: 0.18, blue: 0.60, alpha: 1)
  NSGradient(starting: top, ending: bottom)?.draw(in: surface, angle: -76)

  NSColor.white.setFill()
  NSBezierPath(
    roundedRect: NSRect(x: 202, y: 550, width: 620, height: 188), xRadius: 74, yRadius: 74
  ).fill()
  for i in 0..<3 {
    bottom.withAlphaComponent(1 - CGFloat(i) * 0.36).setFill()
    NSBezierPath(ovalIn: NSRect(x: 266 + i * 120, y: 603, width: 82, height: 82)).fill()
  }

  let arrow = NSBezierPath()
  arrow.move(to: NSPoint(x: 392, y: 436))
  arrow.line(to: NSPoint(x: 512, y: 322))
  arrow.line(to: NSPoint(x: 632, y: 436))
  arrow.lineWidth = 72
  arrow.lineJoinStyle = .round
  arrow.lineCapStyle = .round
  NSColor.white.setStroke()
  arrow.stroke()

  return image.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
  for multiplier in [1, 2] {
    let suffix = multiplier == 2 ? "@2x" : ""
    let url = directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")

    try draw(size * multiplier).write(to: url)
  }
}
