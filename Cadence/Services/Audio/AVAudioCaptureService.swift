@preconcurrency import AVFoundation
import AudioToolbox
import Foundation

final class AVAudioCaptureService: NSObject, @unchecked Sendable, AudioCapturing,
    AVCaptureAudioDataOutputSampleBufferDelegate
{
    let levels: AsyncStream<AudioLevel>
    let chunks: AsyncThrowingStream<AudioChunk, Error>
    let activeInputs: AsyncStream<AudioInputDevice>
    private let levelContinuation: AsyncStream<AudioLevel>.Continuation
    private let chunkContinuation: AsyncThrowingStream<AudioChunk, Error>.Continuation
    private let activeInputContinuation: AsyncStream<AudioInputDevice>.Continuation
    private let captureQueue = DispatchQueue(
        label: "com.omshejul.cadence.audio-capture", qos: .userInteractive)
    private let lock = NSLock()
    private var captureSession: AVCaptureSession?
    private var audioOutput: AVCaptureAudioDataOutput?
    private var activeSessionID: SessionID?
    private var sequence = 0
    private var lastLevelTime = ContinuousClock.now

    override init() {
        let level = AsyncStream<AudioLevel>.makeStream(bufferingPolicy: .bufferingNewest(3))
        let chunk = AsyncThrowingStream<AudioChunk, Error>.makeStream(bufferingPolicy: .unbounded)
        let input = AsyncStream<AudioInputDevice>.makeStream(bufferingPolicy: .bufferingNewest(1))
        levels = level.stream
        chunks = chunk.stream
        activeInputs = input.stream
        levelContinuation = level.continuation
        chunkContinuation = chunk.continuation
        activeInputContinuation = input.continuation
        super.init()
    }

    func start(sessionID: SessionID, deviceID: String?) async throws {
        guard await requestMicrophoneAccess() else { throw CadenceError.microphoneDenied }
        _ = await stop()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            captureQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: CadenceError.microphoneUnavailable)
                    return
                }
                do {
                    try self.configureAndStart(sessionID: sessionID, deviceID: deviceID)
                    continuation.resume()
                } catch {
                    self.tearDownCapture()
                    continuation.resume(throwing: CadenceError.microphoneUnavailable)
                }
            }
        }
    }

    func stop() async -> AudioCaptureCheckpoint? {
        await withCheckedContinuation { continuation in
            captureQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }
                self.tearDownCapture()
                let checkpoint = self.lock.withLock {
                    defer { self.activeSessionID = nil }
                    guard let sessionID = self.activeSessionID else {
                        return nil as AudioCaptureCheckpoint?
                    }
                    return AudioCaptureCheckpoint(
                        sessionID: sessionID, finalSequence: self.sequence)
                }
                continuation.resume(returning: checkpoint)
            }
        }
    }

    private func configureAndStart(sessionID: SessionID, deviceID: String?) throws {
        guard let device = AudioDeviceCatalog.captureDevice(selectedID: deviceID) else {
            throw CadenceError.microphoneUnavailable
        }
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 24_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        output.setSampleBufferDelegate(self, queue: captureQueue)

        let session = AVCaptureSession()
        session.beginConfiguration()
        guard session.canAddInput(input), session.canAddOutput(output) else {
            session.commitConfiguration()
            throw CadenceError.microphoneUnavailable
        }
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()

        lock.withLock {
            activeSessionID = sessionID
            sequence = 0
        }
        captureSession = session
        audioOutput = output
        session.startRunning()
        guard session.isRunning else { throw CadenceError.microphoneUnavailable }
        activeInputContinuation.yield(
            AudioInputDevice(
                id: device.uniqueID,
                name: device.localizedName,
                isBuiltIn: device.transportType == kAudioDeviceTransportTypeBuiltIn))
    }

    private func tearDownCapture() {
        audioOutput?.setSampleBufferDelegate(nil, queue: nil)
        if captureSession?.isRunning == true { captureSession?.stopRunning() }
        audioOutput = nil
        captureSession = nil
    }

    private func requestMicrophoneAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }

    func captureOutput(
        _: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from _: AVCaptureConnection
    ) {
        guard let sessionID = lock.withLock({ activeSessionID }),
            let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer)
        else { return }
        let byteCount = CMBlockBufferGetDataLength(blockBuffer)
        guard byteCount > 0 else { return }
        var data = Data(count: byteCount)
        let status = data.withUnsafeMutableBytes { bytes in
            guard let destination = bytes.baseAddress else { return kCMBlockBufferBadCustomBlockSourceErr }
            return CMBlockBufferCopyDataBytes(
                blockBuffer, atOffset: 0, dataLength: byteCount, destination: destination)
        }
        guard status == kCMBlockBufferNoErr else { return }

        let currentSequence = lock.withLock {
            guard activeSessionID == sessionID else { return nil as Int? }
            sequence += 1
            return sequence
        }
        guard let currentSequence else { return }
        chunkContinuation.yield(
            AudioChunk(sessionID: sessionID, sequence: currentSequence, pcm16: data))
        publishLevel(data)
    }

    private func publishLevel(_ pcm16: Data) {
        let now = ContinuousClock.now
        guard now - lastLevelTime >= .milliseconds(33) else { return }
        lastLevelTime = now
        let sampleCount = pcm16.count / MemoryLayout<Int16>.size
        guard sampleCount > 0 else { return }
        let sum = pcm16.withUnsafeBytes { bytes -> Float in
            let samples = bytes.bindMemory(to: Int16.self)
            return samples.reduce(into: Float.zero) { total, sample in
                let value = Float(Int16(littleEndian: sample)) / Float(Int16.max)
                total += value * value
            }
        }
        levelContinuation.yield(AudioLevel(rms: sqrt(sum / Float(sampleCount))))
    }
}

extension NSLock {
    fileprivate func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}
