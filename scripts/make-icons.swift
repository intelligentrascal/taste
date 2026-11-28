// Draws the Workshop mark as the add-on icon and the app icon. Run: swift scripts/make-icons.swift
import AppKit
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
func icon(_ size: Int) -> Data {
    let svg = """
    <svg xmlns="http://www.w3.org/2000/svg" width="\(size)" height="\(size)" viewBox="0 0 128 128">
    <rect x="4" y="4" width="120" height="120" rx="28" fill="#fff7e8" stroke="#bdab91" stroke-width="2"/>
    <g transform="translate(14 38) scale(0.6)" color="#8c391e"><path d="M13 24c30-37 72-21 84 13 11 37 47 40 61 11M11 43c18 33 51 37 76 12 20-21 47-26 66-4M9 62c38-20 51 1 75 11 23 11 53 2 72-13" fill="none" stroke="#8c391e" stroke-width="5"/><circle cx="63" cy="36" r="9" fill="#8c391e"/></g>
    </svg>
    """
    let img = NSImage(data: Data(svg.utf8))!
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
try icon(128).write(to: root.appendingPathComponent("extension/icon-128.png"))
let set = root.appendingPathComponent("build/Taste.iconset")
try? FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try icon(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try icon(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
