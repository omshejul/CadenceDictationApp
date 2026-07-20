import Foundation

enum HandsFreeSessionPolicy {
    static let warningSecond = 19 * 60
    static let maximumSecond = 20 * 60

    static func selectedDeviceIsAvailable(
        _ selectedDeviceID: String?,
        devices: [AudioInputDevice]
    ) -> Bool {
        guard let selectedDeviceID else { return true }
        return devices.contains { $0.id == selectedDeviceID }
    }
}
