import AudioToolbox
import CoreAudio
import Foundation

struct CoreAudioError: LocalizedError {
    let what: String
    let status: OSStatus

    var errorDescription: String? {
        let code = UInt32(bitPattern: status)
        let bytes = [24, 16, 8, 0].map { UInt8((code >> UInt32($0)) & 0xFF) }
        let fourCC = bytes.allSatisfy { $0 >= 32 && $0 < 127 } ? " '\(String(decoding: bytes, as: UTF8.self))'" : ""
        return "\(what) (\(status)\(fourCC))"
    }
}

@inline(__always)
func check(_ status: OSStatus, _ what: @autoclosure () -> String) throws {
    if status != noErr { throw CoreAudioError(what: what(), status: status) }
}

extension AudioObjectID {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static let unknown = AudioObjectID(kAudioObjectUnknown)

    func address(_ selector: AudioObjectPropertySelector,
                 scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                 element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    func has(_ selector: AudioObjectPropertySelector,
             scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> Bool {
        var a = address(selector, scope: scope)
        return AudioObjectHasProperty(self, &a)
    }

    /// Reads a fixed-size property.
    func read<T>(_ selector: AudioObjectPropertySelector,
                 scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                 default value: T) throws -> T {
        var a = address(selector, scope: scope)
        var result = value
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &result) { AudioObjectGetPropertyData(self, &a, 0, nil, &size, $0) }
        try check(status, "read property \(selector)")
        return result
    }

    /// Reads a fixed-size property with a qualifier.
    func read<T, Q>(_ selector: AudioObjectPropertySelector, qualifier: Q, default value: T) throws -> T {
        var a = address(selector)
        var result = value
        var size = UInt32(MemoryLayout<T>.size)
        var q = qualifier
        let status = withUnsafeMutablePointer(to: &q) { qp in
            withUnsafeMutablePointer(to: &result) { rp in
                AudioObjectGetPropertyData(self, &a, UInt32(MemoryLayout<Q>.size), qp, &size, rp)
            }
        }
        try check(status, "read property \(selector)")
        return result
    }

    /// Reads an array property.
    func readArray<T>(_ selector: AudioObjectPropertySelector,
                      scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                      element: T) throws -> [T] {
        var a = address(selector, scope: scope)
        var size: UInt32 = 0
        try check(AudioObjectGetPropertyDataSize(self, &a, 0, nil, &size), "size of property \(selector)")
        let count = Int(size) / MemoryLayout<T>.stride
        if count == 0 { return [] }
        var items = [T](repeating: element, count: count)
        let status = items.withUnsafeMutableBufferPointer { buffer in
            AudioObjectGetPropertyData(self, &a, 0, nil, &size, buffer.baseAddress!)
        }
        try check(status, "read property \(selector)")
        return Array(items.prefix(Int(size) / MemoryLayout<T>.stride))
    }

    /// Reads a CFString property.
    func readString(_ selector: AudioObjectPropertySelector) throws -> String {
        var a = address(selector)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: Unmanaged<CFString>?
        try check(AudioObjectGetPropertyData(self, &a, 0, nil, &size, &value), "read string \(selector)")
        guard let value else { return "" }
        return value.takeRetainedValue() as String
    }

    // MARK: Devices

    var deviceUID: String { (try? readString(kAudioDevicePropertyDeviceUID)) ?? "" }
    var name: String { (try? readString(kAudioObjectPropertyName)) ?? "" }
}

/// Listens to a Core Audio property; the block runs on the main queue.
final class PropertyListener {
    private let object: AudioObjectID
    private var address: AudioObjectPropertyAddress
    private let block: AudioObjectPropertyListenerBlock

    init?(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
          scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
          _ handler: @escaping () -> Void) {
        self.object = object
        address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        block = { _, _ in handler() }
        guard AudioObjectAddPropertyListenerBlock(object, &address, DispatchQueue.main, block) == noErr else { return nil }
    }

    deinit {
        AudioObjectRemovePropertyListenerBlock(object, &address, DispatchQueue.main, block)
    }
}
