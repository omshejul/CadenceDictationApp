import Foundation

enum CapsuleEdge: String, Codable, Sendable {
    case bottom, top, left, right
}

struct CapsulePlacement: Codable, Equatable, Sendable {
    let edge: CapsuleEdge
    let fraction: Double

    static func capture(panelFrame: CGRect, screenFrame: CGRect) -> CapsulePlacement {
        let distances: [(CapsuleEdge, Double)] = [
            (.bottom, panelFrame.minY - screenFrame.minY),
            (.top, screenFrame.maxY - panelFrame.maxY),
            (.left, panelFrame.minX - screenFrame.minX),
            (.right, screenFrame.maxX - panelFrame.maxX),
        ]
        let edge = distances.min(by: { abs($0.1) < abs($1.1) })?.0 ?? .bottom
        let fraction: Double
        switch edge {
        case .bottom, .top:
            let travel = max(screenFrame.width - panelFrame.width, 1)
            fraction = (panelFrame.minX - screenFrame.minX) / travel
        case .left, .right:
            let travel = max(screenFrame.height - panelFrame.height, 1)
            fraction = (panelFrame.minY - screenFrame.minY) / travel
        }
        return CapsulePlacement(edge: edge, fraction: min(max(fraction, 0), 1))
    }

    func origin(panelSize: CGSize, screenFrame: CGRect, inset: Double = 24) -> CGPoint {
        let horizontalTravel = max(screenFrame.width - panelSize.width, 0)
        let verticalTravel = max(screenFrame.height - panelSize.height, 0)
        switch edge {
        case .bottom:
            return CGPoint(
                x: screenFrame.minX + horizontalTravel * fraction,
                y: screenFrame.minY + inset)
        case .top:
            return CGPoint(
                x: screenFrame.minX + horizontalTravel * fraction,
                y: screenFrame.maxY - panelSize.height - inset)
        case .left:
            return CGPoint(
                x: screenFrame.minX + inset,
                y: screenFrame.minY + verticalTravel * fraction)
        case .right:
            return CGPoint(
                x: screenFrame.maxX - panelSize.width - inset,
                y: screenFrame.minY + verticalTravel * fraction)
        }
    }
}

enum CapsulePlacementStore {
    static func load(arrangementKey: String, defaults: UserDefaults = .standard) -> CapsulePlacement? {
        guard let data = defaults.data(forKey: storageKey(arrangementKey)) else { return nil }
        return try? JSONDecoder().decode(CapsulePlacement.self, from: data)
    }

    static func save(
        _ placement: CapsulePlacement,
        arrangementKey: String,
        defaults: UserDefaults = .standard
    ) {
        if let data = try? JSONEncoder().encode(placement) {
            defaults.set(data, forKey: storageKey(arrangementKey))
        }
    }

    private static func storageKey(_ arrangementKey: String) -> String {
        let encoded = Data(arrangementKey.utf8).base64EncodedString()
        return "capsulePlacement.\(encoded)"
    }
}
