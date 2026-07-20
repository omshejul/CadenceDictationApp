import Foundation

enum RecordingLogStore {
    private static let key = "recordingLog"
    private static let limit = 250

    static func load(defaults: UserDefaults = .standard) -> [RecordingLogEntry] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([RecordingLogEntry].self, from: data)) ?? []
    }

    static func save(_ entries: [RecordingLogEntry], defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(Array(entries.prefix(limit))) else { return }
        defaults.set(data, forKey: key)
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}
