@preconcurrency import AVFoundation
import AudioToolbox
import Foundation

final class AVAudioCaptureService: @unchecked Sendable, AudioCapturing {
    static let usesSystemVoiceProcessing = true

    let levels: AsyncStream<AudioLevel>
    let chunks: AsyncThrowingStream<AudioChunk, Error>
    let activeInputs: AsyncStream<AudioInputDevice>
    private let levelContinuation: AsyncStream<AudioLevel>.Continuation
    private let chunkContinuation: AsyncThrowingStream<AudioChunk, Error>.Continuation
    private let activeInputContinuation: AsyncStream<AudioInputDevice>.Continuation
    private let engine = AVAudioEngine()
    private let conversionQueue = DispatchQueue(
        label: "com.omshejul.cadence.audio-conversion", qos: .userInteractive)
    private let lock = NSLock()
    private var activeSessionID: SessionID?
    private var sequence = 0
    private var lastLevelTime = ContinuousClock.now
    private var tapInstalled = false

    init() {
        let level = AsyncStream<AudioLevel>.makeStream(bufferingPolicy: .bufferingNewest(3))
        let chunk = AsyncThrowingStream<AudioChunk, Error>.makeStream(bufferingPolicy: .bufferingNewest(40))
        let input = AsyncStream<AudioInputDevice>.makeStream(bufferingPolicy: .bufferingNewest(1))
        levels = level.stream
        chunks = chunk.stream
        activeInputs = input.stream
        levelContinuation = level.continuation
        chunkContinuation = chunk.continuation
        activeInputContinuation = input.continuation
    }

    func start(sessionID: SessionID, deviceID: String?) async throws {
        let granted = await requestMicrophoneAccess()
        guard granted else { throw CadenceError.microphoneDenied }
        await stop()
        lock.withLock {
            activeSessionID = sessionID
            sequence = 0
        }
        let useVoiceProcessing = Self.shouldUseVoiceProcessing(
            outputTransportType: Self.defaultOutputTransportType())
        do {
            try configureAndStart(
                sessionID: sessionID, deviceID: deviceID, voiceProcessing: useVoiceProcessing)
        } catch {
            tearDownGraph()
            guard useVoiceProcessing else { throw CadenceError.microphoneUnavailable }
            do {
                try configureAndStart(sessionID: sessionID, deviceID: deviceID, voiceProcessing: false)
            } catch {
                tearDownGraph()
                throw CadenceError.microphoneUnavailable
            }
        }
    }

    func stop() async {
        tearDownGraph()
        lock.withLock { activeSessionID = nil }
    }

    private func configureAndStart(
        sessionID: SessionID, deviceID: String?, voiceProcessing: Bool
    ) throws {
        let input = engine.inputNode
        if input.isVoiceProcessingEnabled != voiceProcessing {
            try input.setVoiceProcessingEnabled(voiceProcessing)
        }
        if let requestedID = deviceID.flatMap(AudioDeviceID.init),
            AudioDeviceCatalog.inputDevice(id: requestedID) != nil,
            let audioUnit = input.audioUnit
        {
            var numericID = requestedID
            _ = AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &numericID,
                UInt32(MemoryLayout<AudioDeviceID>.size))
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw CadenceError.microphoneUnavailable
        }
        input.installTap(onBus: 0, bufferSize: 1_200, format: format) { [weak self] buffer, _ in
            self?.enqueue(buffer, sourceFormat: format, sessionID: sessionID)
        }
        tapInstalled = true
        engine.prepare()
        try engine.start()
        if let activeInput = Self.activeInputDevice(audioUnit: input.audioUnit)
            ?? AudioDeviceCatalog.defaultInputDevice()
        {
            activeInputContinuation.yield(activeInput)
        }
    }

    private static func activeInputDevice(audioUnit: AudioUnit?) -> AudioInputDevice? {
        guard let audioUnit else { return nil }
        var id = AudioDeviceID()
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard
            AudioUnitGetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &id,
                &size) == noErr
        else { return nil }
        return AudioDeviceCatalog.inputDevice(id: id)
    }

    private func tearDownGraph() {
        if engine.isRunning { engine.stop() }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if engine.inputNode.isVoiceProcessingEnabled {
            try? engine.inputNode.setVoiceProcessingEnabled(false)
        }
        engine.reset()
    }

    static func shouldUseVoiceProcessing(outputTransportType: UInt32?) -> Bool {
        outputTransportType != kAudioDeviceTransportTypeBluetooth
            && outputTransportType != kAudioDeviceTransportTypeBluetoothLE
    }

    private static func defaultOutputTransportType() -> UInt32? {
        var outputDevice = AudioDeviceID()
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        guard
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size,
                &outputDevice) == noErr
        else { return nil }

        var transportType: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        guard
            AudioObjectGetPropertyData(
                outputDevice, &address, 0, nil, &size, &transportType) == noErr
        else { return nil }
        return transportType
    }

    private func requestMicrophoneAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }

    private func enqueue(_ buffer: AVAudioPCMBuffer, sourceFormat: AVAudioFormat, sessionID: SessionID) {
        guard let clone = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: buffer.frameLength) else {
            return
        }
        clone.frameLength = buffer.frameLength
        if let source = buffer.floatChannelData, let destination = clone.floatChannelData {
            for channel in 0..<Int(sourceFormat.channelCount) {
                destination[channel].update(from: source[channel], count: Int(buffer.frameLength))
            }
        }
        let box = AudioBufferBox(clone)
        conversionQueue.async { [weak self] in self?.convert(box.buffer, sessionID: sessionID) }
    }

    private func convert(_ input: AVAudioPCMBuffer, sessionID: SessionID) {
        guard lock.withLock({ activeSessionID == sessionID }) else { return }
        guard let data = PCM24kConverter.convert(input) else { return }
        let currentSequence = lock.withLock {
            sequence += 1
            return sequence
        }
        chunkContinuation.yield(AudioChunk(sessionID: sessionID, sequence: currentSequence, pcm16: data))
        publishLevel(input)
    }

    private func publishLevel(_ buffer: AVAudioPCMBuffer) {
        let now = ContinuousClock.now
        guard now - lastLevelTime >= .milliseconds(33), let samples = buffer.floatChannelData?[0] else {
            return
        }
        lastLevelTime = now
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        var sum: Float = 0
        for index in 0..<count {
            let value = samples[index]
            sum += value * value
        }
        levelContinuation.yield(AudioLevel(rms: sqrt(sum / Float(count))))
    }
}

enum PCM24kConverter {
    static func convert(_ input: AVAudioPCMBuffer) -> Data? {
        guard
            let target = AVAudioFormat(
                commonFormat: .pcmFormatInt16,
                sampleRate: 24_000,
                channels: 1,
                interleaved: true
            ), let converter = AVAudioConverter(from: input.format, to: target)
        else { return nil }
        let ratio = 24_000 / input.format.sampleRate
        let convertedFrames = AVAudioFrameCount(ceil(Double(input.frameLength) * ratio))
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: max(convertedFrames, 1))
        else {
            return nil
        }
        converter.primeMethod = .none
        let inputBox = AudioConverterInputBox(input)
        var conversionError: NSError?
        let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
            inputBox.next(status: inputStatus)
        }
        guard conversionError == nil, status != .error else { return nil }
        guard output.frameLength > 0,
            let audioBuffer = output.audioBufferList.pointee.mBuffers.mData
        else { return nil }
        let byteCount = Int(output.frameLength) * MemoryLayout<Int16>.size
        return Data(bytes: audioBuffer, count: byteCount)
    }
}

private final class AudioConverterInputBox: @unchecked Sendable {
    private let buffer: AVAudioPCMBuffer
    private let lock = NSLock()
    private var wasSupplied = false

    init(_ buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }

    func next(status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        lock.withLock {
            guard !wasSupplied else {
                status.pointee = .endOfStream
                return nil
            }
            wasSupplied = true
            status.pointee = .haveData
            return buffer
        }
    }
}

private final class AudioBufferBox: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
    init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }
}

extension NSLock {
    fileprivate func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}
