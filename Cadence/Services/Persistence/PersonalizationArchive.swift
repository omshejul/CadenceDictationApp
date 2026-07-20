import Foundation

struct PersonalizationArchive: Codable, Sendable {
    let schemaVersion: Int
    let dictionary: [DictionaryEntry]
    let snippets: [Snippet]
}

enum PersonalizationArchiveService {
    static func encode(_ snapshot: PersonalizationSnapshot) throws -> Data {
        let archive = PersonalizationArchive(
            schemaVersion: 1, dictionary: snapshot.dictionary, snippets: snapshot.snippets)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(archive)
    }

    static func decode(_ data: Data) throws -> PersonalizationArchive {
        let archive = try JSONDecoder().decode(PersonalizationArchive.self, from: data)
        guard archive.schemaVersion == 1, archive.dictionary.count <= 10_000,
            archive.snippets.count <= 10_000,
            archive.dictionary.allSatisfy({ !$0.spokenForm.trimmed.isEmpty && !$0.output.trimmed.isEmpty }),
            archive.snippets.allSatisfy({ !$0.trigger.trimmed.isEmpty && $0.expansion.count <= 4_000 })
        else { throw CadenceError.persistenceFailed(code: "IMPORT-SCHEMA") }
        return archive
    }

    static func merging(_ archive: PersonalizationArchive, into snapshot: PersonalizationSnapshot)
        -> PersonalizationSnapshot
    {
        var result = snapshot
        var usedPhrases = Set(result.dictionary.map { $0.spokenForm.trimmed.lowercased() })
        usedPhrases.formUnion(result.snippets.map { $0.trigger.trimmed.lowercased() })
        for entry in archive.dictionary {
            let key = entry.spokenForm.trimmed.lowercased()
            if usedPhrases.insert(key).inserted { result.dictionary.append(entry) }
        }
        for snippet in archive.snippets {
            let key = snippet.trigger.trimmed.lowercased()
            if usedPhrases.insert(key).inserted { result.snippets.append(snippet) }
        }
        return result
    }
}
