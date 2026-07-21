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
        if let cached = cache.read() { return cached }
        let devices = discoverInputDevices()
        cache.write(devices)
        return devices
    }

    static func refreshInputDevices() -> [AudioInputDevice] {
        let devices = discoverInputDevices()
        cache.write(devices)
        return devices
    }

    private static func discoverInputDevices() -> [AudioInputDevice] {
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
        guard let preferred = preferredInputDevice(selectedID: selectedID) else {
            return AVCaptureDevice.default(for: .audio)
        }
        if let device = AVCaptureDevice(uniqueID: preferred.id) { return device }

        let refreshed = refreshInputDevices()
        guard let fallback = preferredInputDevice(selectedID: nil, devices: refreshed) else {
            return AVCaptureDevice.default(for: .audio)
        }
        return AVCaptureDevice(uniqueID: fallback.id) ?? AVCaptureDevice.default(for: .audio)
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

    private static let cache = AudioDeviceCache()
}

private final class AudioDeviceCache: @unchecked Sendable {
    private let lock = NSLock()
    private var devices: [AudioInputDevice]?

    func read() -> [AudioInputDevice]? {
        lock.lock()
        defer { lock.unlock() }
        return devices
    }

    func write(_ devices: [AudioInputDevice]) {
        lock.lock()
        self.devices = devices
        lock.unlock()
    }
}
