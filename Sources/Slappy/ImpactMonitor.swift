import Foundation
import IOKit
import IOKit.hid

/// Detects physical slaps on the MacBook using the built-in accelerometer (BMI286 IMU)
/// via the IOKit HID interface to the Sensor Processing Unit (SPU).
/// Requires Apple Silicon (M1+). No microphone needed.

final class ImpactMonitor {

    enum Status: String {
        case idle        = "Idle"
        case listening   = "Listening"
        case unavailable = "No Sensor"
    }

    enum Sensitivity: String, CaseIterable {
        case relaxed  = "Relaxed"
        case balanced = "Balanced"
        case spicy    = "Spicy"

        /// Minimum filtered acceleration (g) to trigger an impact
        var threshold: Double {
            switch self {
            case .relaxed:  return 0.50
            case .balanced: return 0.35
            case .spicy:    return 0.12
            }
        }
    }

    var onImpact:       ((Float) -> Void)?
    var onStatusChange: ((Status) -> Void)?
    var onLog:          ((String) -> Void)?
    var onLevelChange:  ((Float, String) -> Void)?
    var sensitivity:    Sensitivity = .balanced

    // IOKit state
    private var hidDevice:     IOHIDDevice?
    private var reportBuffer:  UnsafeMutablePointer<UInt8>?
    private let reportBufSize  = 4096
    private var isListening    = false

    // High-pass filter (removes gravity from raw acceleration)
    private var prevRawX: Double = 0, prevRawY: Double = 0, prevRawZ: Double = 0
    private var filtX: Double = 0, filtY: Double = 0, filtZ: Double = 0
    private let alpha: Double = 0.95     // ≈6 Hz cutoff at 800 Hz sample rate

    // Detection
    private var lastTrigger = Date.distantPast
    private let cooldown: TimeInterval = 0.30
    private var sampleCount = 0
    private let meterEvery  = 40         // ~20 Hz meter updates at 800 Hz
    private var warmupCount = 0
    private let warmupSamples = 200      // ~250ms at 800 Hz — lets the HP filter settle

    // IMU report format (Bosch BMI286 via SPU)
    private let kReportLen    = 22
    private let kDataOffset   = 6
    private let kScaleFactor  = 65536.0
    private let kVendorPage   = 0xFF00
    private let kAccelUsage   = 3

    // MARK: - Public

    func start() {
        guard !isListening else { return }

        wakeSPUDrivers()

        guard let device = findAccelerometer() else {
            onLog?("Accelerometer not found — requires Apple Silicon MacBook (M1+)")
            onStatusChange?(.unavailable)
            return
        }

        let openResult = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openResult == kIOReturnSuccess else {
            onLog?(String(format: "Failed to open accelerometer (0x%x) — try running with sudo", openResult))
            onStatusChange?(.unavailable)
            return
        }

        hidDevice = device
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: reportBufSize)
        buf.initialize(repeating: 0, count: reportBufSize)
        reportBuffer = buf

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let callback: IOHIDReportWithTimeStampCallback = { ctx, _, _, _, _, report, length, _ in
            guard let ctx else { return }
            let monitor = Unmanaged<ImpactMonitor>.fromOpaque(ctx).takeUnretainedValue()
            monitor.processReport(report, length: Int(length))
        }

        IOHIDDeviceRegisterInputReportWithTimeStampCallback(
            device, buf, reportBufSize, callback, selfPtr
        )
        IOHIDDeviceScheduleWithRunLoop(
            device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue
        )

        isListening = true
        warmupCount = 0
        onLog?("Accelerometer started (~800 Hz) — slap the laptop!")
        onStatusChange?(.listening)
    }

    func stop() {
        guard isListening else { return }
        if let dev = hidDevice {
            IOHIDDeviceUnscheduleFromRunLoop(
                dev, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue
            )
            IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        hidDevice = nil
        reportBuffer?.deallocate()
        reportBuffer = nil
        isListening = false
        onLog?("Accelerometer stopped")
        onStatusChange?(.idle)
    }

    func toggle() { isListening ? stop() : start() }

    // MARK: - Report processing (runs on main thread via CFRunLoop)

    func processReport(_ report: UnsafeMutablePointer<UInt8>, length: Int) {
        guard length == kReportLen else { return }

        // Parse signed int32 LE from bytes 6-17
        let ax = Double(readInt32LE(report, kDataOffset))     / kScaleFactor
        let ay = Double(readInt32LE(report, kDataOffset + 4)) / kScaleFactor
        let az = Double(readInt32LE(report, kDataOffset + 8)) / kScaleFactor

        // High-pass filter — removes DC (gravity) and slow drift
        filtX = alpha * (filtX + ax - prevRawX)
        filtY = alpha * (filtY + ay - prevRawY)
        filtZ = alpha * (filtZ + az - prevRawZ)
        prevRawX = ax; prevRawY = ay; prevRawZ = az

        let magnitude = (filtX * filtX + filtY * filtY + filtZ * filtZ).squareRoot()

        // Meter update (~20 Hz)
        sampleCount += 1
        if sampleCount >= meterEvery {
            sampleCount = 0
            let level = Float(min(magnitude * 2.0, 1.0))
            let detail = String(format: "x:%.3f  y:%.3f  z:%.3f  Δ%.3fg", filtX, filtY, filtZ, magnitude)
            onLevelChange?(level, detail)
        }

        // Warm-up: skip impact detection until the HP filter has settled
        if warmupCount < warmupSamples { warmupCount += 1; return }

        // Impact gate
        guard magnitude >= sensitivity.threshold else { return }
        let now = Date()
        guard now.timeIntervalSince(lastTrigger) >= cooldown else { return }

        lastTrigger = now
        let raw = (magnitude - sensitivity.threshold) / max(0.01, 2.5 - sensitivity.threshold)
        let intensity = Float(min(max(raw, 0.15), 1.0))
        onLog?(String(format: "Impact: Δ%.3fg → %.0f%%", magnitude, intensity * 100))
        onImpact?(intensity)
    }

    // MARK: - IOKit helpers

    /// Wake the SPU sensor drivers so they start reporting data.
    /// Without this, the accelerometer is asleep and sends no HID reports.
    private func wakeSPUDrivers() {
        guard let matching = IOServiceMatching("AppleSPUHIDDriver") else { return }

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }

        var service = IOIteratorNext(iterator)
        var count = 0
        while service != 0 {
            let props: [(String, Int32)] = [
                ("SensorPropertyReportingState", 1),
                ("SensorPropertyPowerState", 1),
                ("ReportInterval", 1000),       // microseconds
            ]
            for (key, value) in props {
                var v = value
                if let num = CFNumberCreate(kCFAllocatorDefault, .sInt32Type, &v) {
                    IORegistryEntrySetCFProperty(service, key as CFString, num)
                }
            }
            count += 1
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        if count > 0 {
            onLog?("Woke \(count) SPU driver(s)")
        }
    }

    private func findAccelerometer() -> IOHIDDevice? {
        guard let matching = IOServiceMatching("AppleSPUHIDDevice") as? [String: Any] else {
            return nil
        }

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching as CFDictionary, &iterator)
        guard kr == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }

        var service = IOIteratorNext(iterator)
        while service != 0 {
            let page  = getIntProp(service, "PrimaryUsagePage") ?? -1
            let usage = getIntProp(service, "PrimaryUsage") ?? -1

            if page == kVendorPage && usage == kAccelUsage {
                let dev = IOHIDDeviceCreate(kCFAllocatorDefault, service)
                IOObjectRelease(service)
                return dev
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return nil
    }

    private func getIntProp(_ service: io_service_t, _ key: String) -> Int? {
        guard let cf = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0) else {
            return nil
        }
        let val = cf.takeRetainedValue()
        guard CFGetTypeID(val) == CFNumberGetTypeID() else { return nil }
        var result: Int = 0
        CFNumberGetValue((val as! CFNumber), .longType, &result)
        return result
    }

    private func readInt32LE(_ ptr: UnsafeMutablePointer<UInt8>, _ offset: Int) -> Int32 {
        Int32(ptr[offset])
            | (Int32(ptr[offset + 1]) << 8)
            | (Int32(ptr[offset + 2]) << 16)
            | (Int32(ptr[offset + 3]) << 24)
    }
}
