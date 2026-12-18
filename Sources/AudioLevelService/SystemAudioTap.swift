import CoreAudio
import Foundation
import Synchronization

/// The newest mono samples the tap has delivered (2026-12-16). One writer (the
/// tap's IO block) and one reader (the meter's timer). The write count is
/// atomic and the samples are plain memory, so a read that overlaps a write
/// can see a few torn samples; for bar heights that is harmless, and it keeps
/// locks and allocation out of the audio callback.
final class SampleRing: @unchecked Sendable {
    static let capacity = 8192

    private let storage = UnsafeMutablePointer<Float>.allocate(capacity: SampleRing.capacity)
    private let written = Atomic<Int>(0)

    init() { storage.initialize(repeating: 0, count: Self.capacity) }
    deinit { storage.deallocate() }

    func append(_ sample: Float) {
        let count = written.load(ordering: .relaxed)
        storage[count & (Self.capacity - 1)] = sample
        written.store(count + 1, ordering: .releasing)
    }

    /// The last `count` samples, oldest first; empty until that many have arrived.
    func latest(_ count: Int) -> [Float] {
        let end = written.load(ordering: .acquiring)
        guard count > 0, count <= Self.capacity, end >= count else { return [] }
        return (end - count..<end).map { storage[$0 & (Self.capacity - 1)] }
    }
}

/// A global stereo tap of the system's output, without Ledge's own audio,
/// wrapped in a private aggregate device that carries it to an IO block
/// (2026-12-16). Needs the "System Audio Recording" permission; when macOS
/// has not allowed it the block still runs but is handed zeros, which
/// `SilenceDetector` is there to notice.
final class SystemAudioTap {
    struct Failure: Error, CustomStringConvertible {
        let step: String
        let status: OSStatus
        var description: String { "\(step) failed (\(status))" }
    }

    let ring = SampleRing()
    private(set) var sampleRate: Double = 48_000

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "ledge.audio-levels.io", qos: .utility)

    func start() throws {
        guard tapID == kAudioObjectUnknown else { return }
        do {
            let description = CATapDescription(stereoGlobalTapButExcludeProcesses: Self.ownProcessObjects())
            description.uuid = UUID()
            description.isPrivate = true
            description.muteBehavior = .unmuted
            var status = AudioHardwareCreateProcessTap(description, &tapID)
            guard status == noErr else { throw Failure(step: "creating the tap", status: status) }

            let format = try Self.tapFormat(of: tapID)
            sampleRate = format.mSampleRate
            let outputUID = try Self.defaultOutputUID()
            let aggregate: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Ledge level meter",
                kAudioAggregateDeviceUIDKey: UUID().uuidString,
                kAudioAggregateDeviceMainSubDeviceKey: outputUID,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceTapAutoStartKey: true,
                kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
                kAudioAggregateDeviceTapListKey: [[
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: description.uuid.uuidString,
                ]],
            ]
            status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID)
            guard status == noErr else { throw Failure(step: "creating the aggregate device", status: status) }

            let ring = self.ring
            let interleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
            status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { _, input, _, _, _ in
                Self.mixDown(input, interleaved: interleaved, into: ring)
            }
            guard status == noErr else { throw Failure(step: "installing the IO block", status: status) }
            status = AudioDeviceStart(aggregateID, procID)
            guard status == noErr else { throw Failure(step: "starting the device", status: status) }
        } catch {
            stop()
            throw error
        }
    }

    /// Safe to call twice, and after a failed `start()`.
    func stop() {
        if aggregateID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(aggregateID, procID)
                AudioDeviceDestroyIOProcID(aggregateID, procID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        procID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    deinit { stop() }

    // MARK: - Core Audio plumbing

    /// Ledge's own process as the audio system knows it, or nothing while
    /// Ledge has made no sound (it is not registered then, and there is
    /// nothing of its own to leave out).
    private static func ownProcessObjects() -> [AudioObjectID] {
        var pid = ProcessInfo.processInfo.processIdentifier
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object)
        return status == noErr && object != kAudioObjectUnknown ? [object] : []
    }

    private static func tapFormat(of tap: AudioObjectID) throws -> AudioStreamBasicDescription {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let status = AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format)
        guard status == noErr, format.mSampleRate > 0 else { throw Failure(step: "reading the tap's format", status: status) }
        return format
    }

    private static func defaultOutputUID() throws -> String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        guard status == noErr, device != kAudioObjectUnknown else { throw Failure(step: "finding the output device", status: status) }

        address.mSelector = kAudioDevicePropertyDeviceUID
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid)
        guard status == noErr, let uid else { throw Failure(step: "reading the output device's id", status: status) }
        return uid.takeRetainedValue() as String
    }

    /// Averages every channel into one sample per frame. Runs on the IO queue.
    private static func mixDown(_ input: UnsafePointer<AudioBufferList>, interleaved: Bool, into ring: SampleRing) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let first = buffers.first else { return }
        if interleaved {
            let channels = max(Int(first.mNumberChannels), 1)
            for buffer in buffers {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels)
                for frame in 0..<frames {
                    var sum: Float = 0
                    for channel in 0..<channels { sum += data[frame * channels + channel] }
                    ring.append(sum / Float(channels))
                }
            }
        } else {
            let frames = Int(first.mDataByteSize) / MemoryLayout<Float>.size
            for frame in 0..<frames {
                var sum: Float = 0
                var channels: Float = 0
                for buffer in buffers {
                    guard let data = buffer.mData?.assumingMemoryBound(to: Float.self), frame < Int(buffer.mDataByteSize) / MemoryLayout<Float>.size else { continue }
                    sum += data[frame]
                    channels += 1
                }
                ring.append(channels > 0 ? sum / channels : 0)
            }
        }
    }
}
