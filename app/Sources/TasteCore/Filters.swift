import Foundation

/// A detail a reference either has or lacks, offered as a filter pill beside its kind and craft labels.
public enum FilterTrait: String, CaseIterable, Codable, Sendable {
    case crewFind, note, markedPart, keptAssets

    public var label: String {
        switch self {
        case .crewFind: return "Crew find"
        case .note: return "With a note"
        case .markedPart: return "Marked part"
        case .keptAssets: return "Kept assets"
        }
    }
}

/// The Library's filter pills. Several can be on at once: kinds widen the list (a website or a font),
/// details and craft labels narrow it (with a note and labelled Negative space), so adding a kind never hides
/// what another kind already showed and adding a label never brings back what a detail ruled out.
public struct LibraryFilter: Equatable, Sendable {
    public var kinds: Set<ReferenceKind>
    public var traits: Set<FilterTrait>
    public var labels: Set<String>

    public init(kinds: Set<ReferenceKind> = [], traits: Set<FilterTrait> = [], labels: Set<String> = []) {
        self.kinds = kinds; self.traits = traits; self.labels = labels
    }

    public var isEmpty: Bool { kinds.isEmpty && traits.isEmpty && labels.isEmpty }

    /// - Parameter parentsWithChildren: ids of references that have kept assets; a child knows its parent, not the reverse.
    public func matches(_ r: Reference, parentsWithChildren: Set<String>) -> Bool {
        if !kinds.isEmpty && !kinds.contains(r.kind) { return false }
        for t in traits where !Self.has(t, r, parentsWithChildren) { return false }
        let words = Set(r.labels.map { $0.word.lowercased() })
        for l in labels where !words.contains(l.lowercased()) { return false }
        return true
    }

    static func has(_ t: FilterTrait, _ r: Reference, _ parents: Set<String>) -> Bool {
        switch t {
        case .crewFind: return r.crewFind != nil
        case .note: return !r.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .markedPart: return r.part != nil
        case .keptAssets: return parents.contains(r.id)
        }
    }

    public func apply(_ refs: [Reference]) -> [Reference] {
        guard !isEmpty else { return refs }
        let parents = Set(refs.compactMap { $0.parent })
        return refs.filter { matches($0, parentsWithChildren: parents) }
    }
}

public struct FilterPill: Equatable, Sendable {
    public var group: String
    public var value: String
    public var label: String
    /// How many references in the whole library carry it, so a pill never promises more than is there.
    public var count: Int
}

public enum Filters {
    /// The pills worth offering: only kinds, details and craft labels some reference in the library has.
    public static func pills(for refs: [Reference]) -> [FilterPill] {
        let parents = Set(refs.compactMap { $0.parent })
        var out: [FilterPill] = []
        var kindCount: [ReferenceKind: Int] = [:]
        for r in refs { kindCount[r.kind, default: 0] += 1 }
        for (k, n) in kindCount.sorted(by: { $0.key.label < $1.key.label }) {
            out.append(FilterPill(group: "kind", value: k.rawValue, label: k.label, count: n))
        }
        for t in FilterTrait.allCases {
            let n = refs.filter { LibraryFilter.has(t, $0, parents) }.count
            if n > 0 { out.append(FilterPill(group: "trait", value: t.rawValue, label: t.label, count: n)) }
        }
        var labelCount: [String: (String, Int)] = [:]
        for r in refs {
            for w in Set(r.labels.map { $0.word }) { labelCount[w.lowercased(), default: (w, 0)].1 += 1 }
        }
        for (_, (word, n)) in labelCount.sorted(by: { $0.value.1 != $1.value.1 ? $0.value.1 > $1.value.1 : $0.key < $1.key }) {
            out.append(FilterPill(group: "label", value: word, label: word, count: n))
        }
        return out
    }
}
