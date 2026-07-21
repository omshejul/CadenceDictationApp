import Foundation

actor APICostLedger: APICostRecording {
    private static let key = "apiCostSummary"

    private let defaults: UserDefaults
    private var state: APICostSummary

    init(suiteName: String? = nil) {
        let defaults = suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
            let saved = try? JSONDecoder().decode(APICostSummary.self, from: data)
        {
            state = saved
        } else {
            state = .zero
        }
    }

    func record(_ record: APICostRecord) {
        guard record.costPicodollars >= 0 else { return }
        state.totalPicodollars += record.costPicodollars
        state.callCount += 1
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: Self.key)
        }
    }

    func summary() -> APICostSummary { state }

    func reset() {
        state = .zero
        defaults.removeObject(forKey: Self.key)
    }
}

actor NullAPICostRecorder: APICostRecording {
    func record(_: APICostRecord) {}
    func summary() -> APICostSummary { .zero }
    func reset() {}
}
