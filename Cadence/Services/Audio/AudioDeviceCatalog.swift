@preconcurrency import AVFoundation
import CoreAudio
import Foundation

struct AudioInputDevice: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let isBuiltIn: Bool
}

enum AudioDeviceCatalog {
    static func inputDevices() -> [AudioInputDevice] {
        captureDevices().map(device(from:)).sorted {
            if $0.isBuiltIn != $1.isBuiltIn { return $0.isBuiltIn }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    static func preferredInputDevice(selectedID: String?) -> AudioInputDevice? {
        preferredInputDevice(selectedID: selectedID, devices: inputDevices())
    }

    static func preferredInputDevice(
        selectedID: String?, devices: [AudioInputDevice]
    ) -> AudioInputDevice? {
        if let selectedID, let selected = devices.first(where: { $0.id == selectedID }) {
            return selected
        }
        return devices.first(where: \.isBuiltIn) ?? devices.first
    }

    static func captureDevice(selectedID: String?) -> AVCaptureDevice? {
        let devices = captureDevices()
        let inputs = devices.map(device(from:))
        guard let preferred = preferredInputDevice(selectedID: selectedID, devices: inputs) else {
            return AVCaptureDevice.default(for: .audio)
        }
        return devices.first(where: { $0.uniqueID == preferred.id })
    }

    private static func captureDevices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone], mediaType: .audio, position: .unspecified
        ).devices
    }

    private static func device(from captureDevice: AVCaptureDevice) -> AudioInputDevice {
        AudioInputDevice(
            id: captureDevice.uniqueID,
            name: captureDevice.localizedName,
            isBuiltIn: captureDevice.transportType == kAudioDeviceTransportTypeBuiltIn)
    }
}
