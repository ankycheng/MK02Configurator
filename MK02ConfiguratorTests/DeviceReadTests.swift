import XCTest
@testable import MK02Configurator

final class DeviceReadTests: XCTestCase {
    func testConnectedDeviceReturnsConfigurationWithoutChangingIt() throws {
        let device = MK02HIDDevice()
        let configurationRead = expectation(description: "MK-02 configuration reports")
        var keyIndexes = Set<UInt8>()
        var receivedLighting = false
        var didFulfill = false

        device.onConnectionChange = { connected, _ in
            if connected {
                device.requestConfiguration()
            }
        }
        device.onReport = { report in
            guard !report.isEmpty else { return }
            if report.count >= 2, report[0] == 0x35 {
                keyIndexes.insert(report[1])
            }
            if report.count >= 2, report[0] == 2, report[1] == 8 {
                receivedLighting = true
            }
            if keyIndexes == [1, 2], receivedLighting, !didFulfill {
                didFulfill = true
                configurationRead.fulfill()
            }
        }

        device.start()
        wait(for: [configurationRead], timeout: 4)
        XCTAssertEqual(keyIndexes, [1, 2])
        XCTAssertTrue(receivedLighting)
    }
}
