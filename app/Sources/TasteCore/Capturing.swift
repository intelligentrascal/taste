import Foundation
import CoreGraphics
import UniformTypeIdentifiers

/// The tallest whole-page picture Taste keeps, in CSS pixels. Taller pages are kept up to here and marked incomplete.
public let maxWholePageHeight = 16_000

public struct WholePageVerdict: Equatable, Sendable {
    public var state: CaptureState
    public var detail: String?
    public var height: Int
}

public enum Capturing {
    static let number: NumberFormatter = {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "en_US"); return f
    }()

    static func px(_ n: Int) -> String { number.string(from: NSNumber(value: n)) ?? String(n) }

    /// Decides what a stitched picture may claim. It is complete only when the slices reached the bottom of
    /// the page as measured after scrolling, because lazy pages grow as they are scrolled.
    public static func verdict(coveredBottom: Int, pageHeight: Int, missingSlices: Int = 0) -> WholePageVerdict {
        let kept = min(coveredBottom, maxWholePageHeight)
        if missingSlices > 0 {
            return WholePageVerdict(state: .incomplete, detail: "\(missingSlices) screen\(missingSlices == 1 ? "" : "s") could not be captured; gaps are left blank", height: kept)
        }
        if coveredBottom + 2 >= pageHeight && pageHeight <= maxWholePageHeight {
            return WholePageVerdict(state: .complete, detail: nil, height: kept)
        }
        let reason = pageHeight > maxWholePageHeight ? " (Taste keeps up to \(px(maxWholePageHeight)) px)" : ""
        return WholePageVerdict(state: .incomplete, detail: "Ended at \(px(kept)) of \(px(pageHeight)) px\(reason)", height: kept)
    }

    public struct SliceInput {
        public var data: Data
        public var y: Int
        public init(data: Data, y: Int) { self.data = data; self.y = y }
    }

    /// Stitches the slices of one save press into a whole-page capture and keeps each slice as a scroll still.
    @discardableResult
    public static func storeWholePage(library: Library, id: String, session: String, via: String, cssWidth: Int, pageHeight: Int,
                                      slices: [SliceInput], failedSlices: Int, now: Date = Date()) throws -> Capture {
        let images = slices.compactMap { s -> Imaging.Slice? in
            guard let img = Imaging.load(s.data) else { return nil }
            return Imaging.Slice(image: img, y: s.y)
        }.filter { $0.y < maxWholePageHeight }
        let undecodable = slices.count - slices.compactMap { Imaging.load($0.data) }.count
        guard !images.isEmpty, cssWidth > 0 else {
            return try library.addCapture(to: id, kind: .wholePage, data: nil, ext: "png", via: via, session: session, width: nil, height: nil,
                                          state: .failed, detail: "No screen of the page could be captured. The link is kept.", now: now)
        }
        let covered = images.map { s -> Int in
            let h = Int((Double(s.image.height) * Double(cssWidth) / Double(s.image.width)).rounded())
            return s.y + h
        }.max() ?? 0
        let v = verdict(coveredBottom: covered, pageHeight: max(pageHeight, covered), missingSlices: failedSlices + undecodable)
        guard let tall = Imaging.stitch(images, cssWidth: cssWidth, pageHeight: v.height),
              let data = Imaging.encode(tall, type: .png) else {
            return try library.addCapture(to: id, kind: .wholePage, data: nil, ext: "png", via: via, session: session, width: nil, height: nil,
                                          state: .failed, detail: "The screens could not be joined. The link is kept.", now: now)
        }
        for s in images {
            if let small = Imaging.scaled(s.image, toWidth: cssWidth), let jpg = Imaging.encode(small, type: .jpeg, quality: 0.82) {
                try library.addCapture(to: id, kind: .scrollStill, data: jpg, ext: "jpg", via: via, session: session, width: small.width,
                                       height: small.height, state: .complete, detail: nil, scrollY: s.y, now: now)
            }
        }
        return try library.addCapture(to: id, kind: .wholePage, data: data, ext: "png", via: via, session: session, width: tall.width,
                                      height: tall.height, state: v.state, detail: v.detail, now: now)
    }
}
