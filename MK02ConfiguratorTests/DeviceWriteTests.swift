import XCTest
@testable import MK02Configurator

final class DeviceWriteTests: XCTestCase {
    func testRoundTripCurrentConfigurationWithoutChangingValues() throws {
        guard ProcessInfo.processInfo.environment["MK02_ALLOW_WRITE_TESTS"] == "1" else {
            throw XCTSkip("Set MK02_ALLOW_WRITE_TESTS=1 to run the explicit hardware write test.")
        }

        let device = MK02HIDDevice()
        let roundTripComplete = expectation(description: "write and re-read unchanged configuration")

        var phase = 0 // 0 = initial read, 1 = discard queued reports, 2 = verification read
        var current = DeviceConfiguration()
        var verified = DeviceConfiguration()
        var expected: DeviceConfiguration?
        var keyIndexes = Set<UInt8>()
        var delayIndexes = Set<UInt8>()
        var receivedLighting = false
        var receivedColor = false
        var operationError: Error?
        var didFulfill = false

        device.onReport = { report in
            guard phase != 1, !report.isEmpty else { return }

            func update(_ configuration: inout DeviceConfiguration) {
                if report.count >= 54, report[0] == 0x35,
                   let setting = KeySetting.fromReport(report)
                {
                    if report[1] == 1 {
                        var value = setting
                        value.delayMilliseconds = configuration.left.delayMilliseconds
                        configuration.left = value
                        keyIndexes.insert(1)
                    } else if report[1] == 2 {
                        var value = setting
                        value.delayMilliseconds = configuration.right.delayMilliseconds
                        configuration.right = value
                        keyIndexes.insert(2)
                    }
                } else if report.count >= 3, report[0] == 2, report[1] == 8 {
                    configuration.lighting = LightingMode(rawValue: report[2]) ?? .off
                    receivedLighting = true
                } else if report.count >= 5, report[0] == 4, report[1] == 100 {
                    configuration.color = RGBColor(
                        red: report[3],
                        green: report[2],
                        blue: report[4]
                    )
                    receivedColor = true
                } else if report.count >= 4, report[0] == 3, report[1] == 88 {
                    configuration.left.delayMilliseconds = Int(report[2]) << 8 | Int(report[3])
                    delayIndexes.insert(1)
                } else if report.count >= 4, report[0] == 3, report[1] == 89 {
                    configuration.right.delayMilliseconds = Int(report[2]) << 8 | Int(report[3])
                    delayIndexes.insert(2)
                }
            }

            if phase == 0 {
                update(&current)
            } else {
                update(&verified)
            }

            let complete = keyIndexes == [1, 2]
                && delayIndexes == [1, 2]
                && receivedLighting
                && receivedColor
            guard complete else { return }

            if phase == 0 {
                expected = current
                phase = 1
                do {
                    try device.apply(current)
                } catch {
                    operationError = error
                    roundTripComplete.fulfill()
                    return
                }

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    keyIndexes.removeAll()
                    delayIndexes.removeAll()
                    receivedLighting = false
                    receivedColor = false
                    phase = 2
                    device.requestConfiguration()
                }
            } else if phase == 2, !didFulfill {
                didFulfill = true
                roundTripComplete.fulfill()
            }
        }

        device.start()
        wait(for: [roundTripComplete], timeout: 8)
        XCTAssertNil(operationError)
        XCTAssertEqual(verified, expected)
    }
}
