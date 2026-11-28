import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum Imaging {
    public static func load(_ data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    public static func load(url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    public static func encode(_ image: CGImage, type: UTType = .png, quality: Double = 0.85) -> Data? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, type.identifier as CFString, 1, nil) else { return nil }
        let props: [CFString: Any] = type == .jpeg ? [kCGImageDestinationLossyCompressionQuality: quality] : [:]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    static func context(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    public static func scaled(_ image: CGImage, toWidth width: Int) -> CGImage? {
        guard image.width != width, width > 0 else { return image }
        let height = max(1, Int((Double(image.height) * Double(width) / Double(image.width)).rounded()))
        guard let ctx = context(width: width, height: height) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    /// Crops by fractions of the picture, with y measured from the top as people mark it.
    public static func crop(_ image: CGImage, x: Double, y: Double, width: Double, height: Double) -> CGImage? {
        let w = Double(image.width), h = Double(image.height)
        let rect = CGRect(x: (x * w).rounded(), y: (y * h).rounded(), width: (width * w).rounded(), height: (height * h).rounded())
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard rect.width >= 1, rect.height >= 1 else { return nil }
        return image.cropping(to: rect)
    }

    /// The whole picture with the marked part outlined, for a share that should show the part in context.
    public static func outlined(_ image: CGImage, x: Double, y: Double, width: Double, height: Double) -> CGImage? {
        guard let ctx = context(width: image.width, height: image.height) else { return nil }
        let w = Double(image.width), h = Double(image.height)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let line = max(3, w / 320)
        // CoreGraphics counts y from the bottom.
        let rect = CGRect(x: x * w, y: h - (y + height) * h, width: width * w, height: height * h).insetBy(dx: line / 2, dy: line / 2)
        ctx.setStrokeColor(CGColor(srgbRed: 0.549, green: 0.224, blue: 0.118, alpha: 1))
        ctx.setLineWidth(line)
        ctx.stroke(rect)
        return ctx.makeImage()
    }

    public struct Slice {
        public var image: CGImage
        /// Top of the slice on the page, in CSS pixels.
        public var y: Int
        public init(image: CGImage, y: Int) { self.image = image; self.y = y }
    }

    /// Joins screenshots taken while scrolling into one tall picture at `cssWidth` pixels wide.
    /// Later slices are drawn over earlier ones, so the clamped last screen of a page lands where it really is.
    public static func stitch(_ slices: [Slice], cssWidth: Int, pageHeight: Int) -> CGImage? {
        guard cssWidth > 0, pageHeight > 0, !slices.isEmpty else { return nil }
        guard let ctx = context(width: cssWidth, height: pageHeight) else { return nil }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: cssWidth, height: pageHeight))
        ctx.interpolationQuality = .high
        for slice in slices.sorted(by: { $0.y < $1.y }) {
            let scale = Double(cssWidth) / Double(slice.image.width)
            let drawnHeight = Double(slice.image.height) * scale
            let top = Double(slice.y)
            ctx.draw(slice.image, in: CGRect(x: 0, y: Double(pageHeight) - top - drawnHeight, width: Double(cssWidth), height: drawnHeight))
        }
        return ctx.makeImage()
    }

    public static func size(of data: Data) -> (Int, Int)? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }
}
