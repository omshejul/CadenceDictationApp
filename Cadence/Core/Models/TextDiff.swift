import Foundation

enum DiffLineKind: String, Equatable, Sendable {
    case unchanged
    case removed
    case added
}

struct DiffLine: Equatable, Sendable {
    let kind: DiffLineKind
    let text: String
}

enum TextDiff {
    static func lines(from original: String, to revised: String) -> [DiffLine] {
        let old = original.components(separatedBy: "\n")
        let new = revised.components(separatedBy: "\n")
        guard old.count <= 500, new.count <= 500 else {
            return old.map { DiffLine(kind: .removed, text: $0) }
                + new.map { DiffLine(kind: .added, text: $0) }
        }
        var lengths = Array(
            repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
        if !old.isEmpty, !new.isEmpty {
            for oldIndex in stride(from: old.count - 1, through: 0, by: -1) {
                for newIndex in stride(from: new.count - 1, through: 0, by: -1) {
                    lengths[oldIndex][newIndex] =
                        old[oldIndex] == new[newIndex]
                        ? lengths[oldIndex + 1][newIndex + 1] + 1
                        : max(lengths[oldIndex + 1][newIndex], lengths[oldIndex][newIndex + 1])
                }
            }
        }
        var result: [DiffLine] = []
        var oldIndex = 0
        var newIndex = 0
        while oldIndex < old.count || newIndex < new.count {
            if oldIndex < old.count, newIndex < new.count, old[oldIndex] == new[newIndex] {
                result.append(DiffLine(kind: .unchanged, text: old[oldIndex]))
                oldIndex += 1
                newIndex += 1
            } else if newIndex < new.count,
                oldIndex == old.count || lengths[oldIndex][newIndex + 1] >= lengths[oldIndex + 1][newIndex]
            {
                result.append(DiffLine(kind: .added, text: new[newIndex]))
                newIndex += 1
            } else {
                result.append(DiffLine(kind: .removed, text: old[oldIndex]))
                oldIndex += 1
            }
        }
        return result
    }
}
