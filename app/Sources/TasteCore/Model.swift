import Foundation

/// What a reference is. A kind decides how the reference is shown, never whether it can be saved.
public enum ReferenceKind: String, Codable, CaseIterable, Sendable {
    case website, image, video, videoLink, font, html, code, text, repository, skill, name, file, asset

    public var label: String {
        switch self {
        case .website: return "Website"
        case .image: return "Image"
        case .video: return "Local clip"
        case .videoLink: return "Video link"
        case .font: return "Font"
        case .html: return "HTML page"
        case .code: return "Code"
        case .text: return "Text"
        case .repository: return "GitHub repository"
        case .skill: return "Skill"
        case .name: return "Name only"
        case .file: return "File"
        case .asset: return "Page asset"
        }
    }
}

/// The kinds of evidence a site capture can hold. They are kept apart because each proves something different:
/// a visible screen shows what was in front of the person, a whole page shows content past the first screen,
/// scroll stills show states reached while scrolling, and only a recording shows timing.
public enum CaptureKind: String, Codable, Sendable {
    case visible, wholePage, scrollStill, motion
}

public enum CaptureState: String, Codable, Sendable {
    case pending, complete, incomplete, failed
}

public struct Capture: Codable, Equatable, Sendable {
    public var id: String
    public var kind: CaptureKind
    public var file: String?
    public var takenAt: Date
    public var width: Int?
    public var height: Int?
    public var state: CaptureState
    /// Plain words saying what is missing or why it failed, such as "Ended at 8,000 of 12,400 px".
    public var detail: String?
    /// Which browser or path made it: "arc", "chrome", "brave", "firefox" or "taste".
    public var via: String
    /// Groups the captures made by one save press, so a later capture never merges into an earlier one.
    public var session: String
    /// Page position in CSS pixels for a scroll still.
    public var scrollY: Int?

    public init(id: String, kind: CaptureKind, file: String?, takenAt: Date, width: Int?, height: Int?, state: CaptureState, detail: String?, via: String, session: String, scrollY: Int? = nil) {
        self.id = id; self.kind = kind; self.file = file; self.takenAt = takenAt; self.width = width; self.height = height
        self.state = state; self.detail = detail; self.via = via; self.session = session; self.scrollY = scrollY
    }
}

public struct StoredFile: Codable, Equatable, Sendable {
    public var file: String
    public var name: String
    public var bytes: Int
    public var sha256: String
    public var contentType: String
}

public struct Label: Codable, Equatable, Sendable {
    public init(word: String, area: String?, source: String) { self.word = word; self.area = area; self.source = source }
    public var word: String
    public var area: String?
    /// Where the label came from, such as "claude". Labels are never the captain's preferences.
    public var source: String
}

public struct CrewFind: Codable, Equatable, Sendable {
    public init(from: String) { self.from = from }
    public var from: String
}

public struct RepositoryInfo: Codable, Equatable, Sendable {
    public init(owner: String, name: String, description: String?, defaultBranch: String?) {
        self.owner = owner; self.name = name; self.description = description; self.defaultBranch = defaultBranch
    }
    public var owner: String
    public var name: String
    public var description: String?
    public var defaultBranch: String?
}

public struct SkillInfo: Codable, Equatable, Sendable {
    public init(source: String, path: String, ref: String, commit: String?, pinnedURL: String?) {
        self.source = source; self.path = path; self.ref = ref; self.commit = commit; self.pinnedURL = pinnedURL
    }
    /// owner/repo on GitHub.
    public var source: String
    public var path: String
    /// The branch, tag or commit the captain pasted.
    public var ref: String
    /// The full commit the ref pointed at when saved; nil when it could not be resolved.
    public var commit: String?
    public var pinnedURL: String?
}

public struct FontInfo: Codable, Equatable, Sendable {
    public init(family: String, style: String?) { self.family = family; self.style = style }
    public var family: String
    public var style: String?
}

public struct AssetCandidate: Codable, Equatable, Sendable {
    public init(id: String, url: String, kind: String, format: String, title: String, width: Int?, height: Int?, box: PageBox? = nil) {
        self.id = id; self.url = url; self.kind = kind; self.format = format; self.title = title; self.width = width; self.height = height; self.box = box
    }
    public var id: String
    public var url: String
    public var kind: String
    public var format: String
    public var title: String
    public var width: Int?
    public var height: Int?
    /// Where the asset was drawn on the page when it was captured, for a preview cut from the page capture.
    public var box: PageBox?
}

/// A rectangle in page pixels (CSS pixels from the top left of the whole page).
public struct PageBox: Codable, Equatable, Sendable {
    public init(x: Int, y: Int, w: Int, h: Int) { self.x = x; self.y = y; self.w = w; self.h = h }
    public var x: Int
    public var y: Int
    public var w: Int
    public var h: Int
}

public enum AssetDiscovery: String, Codable, Sendable {
    case notChecked, found, none, blocked
}

public struct PageAssets: Codable, Equatable, Sendable {
    public init(state: AssetDiscovery, detail: String?, candidates: [AssetCandidate]) { self.state = state; self.detail = detail; self.candidates = candidates }
    public var state: AssetDiscovery
    public var detail: String?
    public var candidates: [AssetCandidate]
}

public struct AssetOrigin: Codable, Equatable, Sendable {
    public init(sourceURL: String, format: String, assetKind: String) { self.sourceURL = sourceURL; self.format = format; self.assetKind = assetKind }
    public var sourceURL: String
    public var format: String
    public var assetKind: String
}

/// A marked part of a capture, in fractions of the picture's width and height.
public struct MarkedPart: Codable, Equatable, Sendable {
    public init(label: String, captureId: String, x: Double, y: Double, width: Double, height: Double) {
        self.label = label; self.captureId = captureId; self.x = x; self.y = y; self.width = width; self.height = height
    }
    public var label: String
    public var captureId: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
}

public struct Reference: Codable, Equatable, Sendable {
    public var id: String
    public var kind: ReferenceKind
    public var title: String
    public var url: String?
    public var savedAt: Date
    public var savedFrom: String
    public var description: String?
    public var note: String
    public var labels: [Label]
    public var removedLabels: [String]
    public var keepOffClaude: Bool
    public var labelState: String?
    public var crewFind: CrewFind?
    public var original: StoredFile?
    public var captures: [Capture]
    public var parent: String?
    public var asset: AssetOrigin?
    public var repository: RepositoryInfo?
    public var skill: SkillInfo?
    public var moment: String?
    public var font: FontInfo?
    public var pageAssets: PageAssets?
    public var part: MarkedPart?

    public init(id: String, kind: ReferenceKind, title: String, url: String? = nil, savedAt: Date, savedFrom: String) {
        self.id = id; self.kind = kind; self.title = title; self.url = url; self.savedAt = savedAt; self.savedFrom = savedFrom
        self.description = nil; self.note = ""; self.labels = []; self.removedLabels = []; self.keepOffClaude = false
        self.labelState = nil; self.crewFind = nil; self.original = nil; self.captures = []; self.parent = nil; self.asset = nil
        self.repository = nil; self.skill = nil; self.moment = nil; self.font = nil; self.pageAssets = nil; self.part = nil
    }

    /// The newest capture of a kind, so a later save press shows first while earlier ones stay kept.
    public func latest(_ kind: CaptureKind) -> Capture? {
        captures.filter { $0.kind == kind }.max { $0.takenAt < $1.takenAt }
    }

    public var thumbnailFile: String? {
        if let c = latest(.visible), c.file != nil { return c.file }
        if let c = latest(.wholePage), c.file != nil { return c.file }
        if let o = original, o.contentType.hasPrefix("image/") { return o.file }
        if let c = latest(.scrollStill), c.file != nil { return c.file }
        return nil
    }
}

