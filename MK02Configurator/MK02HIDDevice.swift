import Foundation
import IOKit.hid

enum MK02DeviceError: LocalizedError {
    case notConnected
    case writeFailed(IOReturn)

    var errorDescription: String? {
        switch self {
        case .notConnected:
            return "找不到 MK-02BK。請確認 USB 已連接。"
        case .writeFailed(let result):
            return "寫入鍵盤失敗（IOKit \(String(format: "0x%08X", result))）。"
        }
    }
}

final class MK02HIDDevice {
    var onConnectionChange: ((Bool, String) -> Void)?
    var onReport: (([UInt8]) -> Void)?

    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private let inputBuffer: UnsafeMutablePointer<UInt8>

    var isConnected: Bool { device != nil }

    init() {
        inputBuffer = .allocate(capacity: MK02Protocol.reportLength)
        inputBuffer.initialize(repeating: 0, count: MK02Protocol.reportLength)
    }

    deinit {
        stop()
        inputBuffer.deinitialize(count: MK02Protocol.reportLength)
        inputBuffer.deallocate()
    }

    func start() {
        guard manager == nil else {
            discoverConnectedDevice()
            return
        }

        let hidManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = hidManager

        let matching: [String: Any] = [
            kIOHIDVendorIDKey as String: MK02Protocol.vendorID,
            kIOHIDProductIDKey as String: MK02Protocol.productID,
            kIOHIDPrimaryUsagePageKey as String: MK02Protocol.usagePage,
            kIOHIDPrimaryUsageKey as String: MK02Protocol.usage
        ]
        IOHIDManagerSetDeviceMatching(hidManager, matching as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(hidManager, deviceMatchedCallback, context)
        IOHIDManagerRegisterDeviceRemovalCallback(hidManager, deviceRemovedCallback, context)
        IOHIDManagerScheduleWithRunLoop(
            hidManager,
            CFRunLoopGetMain(),
            CFRunLoopMode.commonModes.rawValue
        )
        IOHIDManagerOpen(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))
        discoverConnectedDevice()
    }

    func stop() {
        if let device {
            IOHIDDeviceUnscheduleFromRunLoop(
                device,
                CFRunLoopGetMain(),
                CFRunLoopMode.commonModes.rawValue
            )
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        device = nil

        if let manager {
            IOHIDManagerUnscheduleFromRunLoop(
                manager,
                CFRunLoopGetMain(),
                CFRunLoopMode.commonModes.rawValue
            )
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        manager = nil
    }

    func refreshConnection() {
        discoverConnectedDevice()
        if isConnected {
            requestConfiguration()
        }
    }

    func requestConfiguration() {
        do {
            try sendRepeated([0x55])
        } catch {
            onConnectionChange?(false, error.localizedDescription)
        }
    }

    func apply(_ configuration: DeviceConfiguration) throws {
        try sendRepeated(MK02Protocol.keyPayload(index: 1, setting: configuration.left))
        try sendRepeated(MK02Protocol.keyPayload(index: 2, setting: configuration.right))
        try sendRepeated(MK02Protocol.lightingPayload(mode: configuration.lighting))
        if configuration.lighting == .custom {
            try sendRepeated(MK02Protocol.colorPayload(configuration.color))
        }
        try sendRepeated(
            MK02Protocol.delayPayload(index: 1, milliseconds: configuration.left.delayMilliseconds)
        )
        try sendRepeated(
            MK02Protocol.delayPayload(index: 2, milliseconds: configuration.right.delayMilliseconds)
        )
    }

    func sendRepeated(_ payload: [UInt8], repetitions: Int = 2) throws {
        for iteration in 0..<repetitions {
            try send(payload)
            if iteration + 1 < repetitions {
                Thread.sleep(forTimeInterval: 0.020)
            }
        }
    }

    private func send(_ payload: [UInt8]) throws {
        guard let device else { throw MK02DeviceError.notConnected }
        var report = MK02Protocol.wrappedReport(payload: payload)
        let reportLength = report.count
        let result = report.withUnsafeMutableBytes { rawBuffer -> IOReturn in
            guard let address = rawBuffer.bindMemory(to: UInt8.self).baseAddress else {
                return kIOReturnBadArgument
            }
            return IOHIDDeviceSetReport(
                device,
                kIOHIDReportTypeOutput,
                CFIndex(0),
                address,
                reportLength
            )
        }
        guard result == kIOReturnSuccess else {
            throw MK02DeviceError.writeFailed(result)
        }
    }

    private func discoverConnectedDevice() {
        guard device == nil, let manager,
              let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>,
              let found = devices.first
        else {
            if device == nil {
                onConnectionChange?(false, "尚未連接")
            }
            return
        }
        attach(found)
    }

    fileprivate func attach(_ candidate: IOHIDDevice) {
        guard device == nil else { return }
        let result = IOHIDDeviceOpen(candidate, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            onConnectionChange?(false, "裝置存在，但無法開啟")
            return
        }

        device = candidate
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(
            candidate,
            inputBuffer,
            MK02Protocol.reportLength,
            inputReportCallback,
            context
        )
        IOHIDDeviceScheduleWithRunLoop(
            candidate,
            CFRunLoopGetMain(),
            CFRunLoopMode.commonModes.rawValue
        )
        onConnectionChange?(true, "已連接")
        requestConfiguration()
    }

    fileprivate func detach(_ removed: IOHIDDevice) {
        guard let device, device === removed else { return }
        IOHIDDeviceUnscheduleFromRunLoop(
            device,
            CFRunLoopGetMain(),
            CFRunLoopMode.commonModes.rawValue
        )
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        self.device = nil
        onConnectionChange?(false, "USB 已中斷")
    }

    fileprivate func receive(report: UnsafeMutablePointer<UInt8>, length: CFIndex) {
        guard length > 0 else { return }
        let count = min(Int(length), MK02Protocol.reportLength)
        onReport?(Array(UnsafeBufferPointer(start: report, count: count)))
    }
}

private let deviceMatchedCallback: IOHIDDeviceCallback = {
    context, _, _, device in
    guard let context else { return }
    Unmanaged<MK02HIDDevice>
        .fromOpaque(context)
        .takeUnretainedValue()
        .attach(device)
}

private let deviceRemovedCallback: IOHIDDeviceCallback = {
    context, _, _, device in
    guard let context else { return }
    Unmanaged<MK02HIDDevice>
        .fromOpaque(context)
        .takeUnretainedValue()
        .detach(device)
}

private let inputReportCallback: IOHIDReportCallback = {
    context, _, _, _, _, report, reportLength in
    guard let context else { return }
    Unmanaged<MK02HIDDevice>
        .fromOpaque(context)
        .takeUnretainedValue()
        .receive(report: report, length: reportLength)
}
