import XCTest
@testable import MK02Configurator

final class ProtocolTests: XCTestCase {
    func testWrappedReportUsesLengthPrefix() {
        let report = MK02Protocol.wrappedReport(payload: [0x57, 0x0E])
        XCTAssertEqual(report.count, 64)
        XCTAssertEqual(Array(report.prefix(3)), [0x02, 0x57, 0x0E])
        XCTAssertTrue(report.dropFirst(3).allSatisfy { $0 == 0 })
    }

    func testCustomColorUsesDeviceGRBOrder() {
        let payload = MK02Protocol.colorPayload(
            RGBColor(red: 0x11, green: 0x22, blue: 0x33)
        )
        XCTAssertEqual(payload, [0x70, 0x22, 0x11, 0x33])
    }

    func testFunctionKeyCodes() {
        XCTAssertEqual(ActionCatalog.option(id: "key-105")?.name, "F14")
        XCTAssertEqual(ActionCatalog.option(id: "key-107")?.name, "F16")
        XCTAssertEqual(ActionCatalog.option(id: "key-108")?.name, "F17")
    }

    func testKeyPayloadPreservesExpectedLayout() {
        var setting = KeySetting(type: 1, actionData: [ModifierMask.command, 0x6B])
        setting.delayMilliseconds = 120
        let payload = MK02Protocol.keyPayload(index: 1, setting: setting)
        XCTAssertEqual(payload.count, 53)
        XCTAssertEqual(Array(payload.prefix(4)), [1, 1, ModifierMask.command, 0x6B])
    }

    func testDelayCommandUsesBigEndianMilliseconds() {
        XCTAssertEqual(
            MK02Protocol.delayPayload(index: 2, milliseconds: 0x1234),
            [0x59, 0x12, 0x34]
        )
    }

    func testLightingModeNamesMatchOfficialEnglishResources() {
        XCTAssertEqual(LightingMode.doubleBreathing.rawValue, 9)
        XCTAssertEqual(LightingMode.colorfulGradient.rawValue, 12)
        XCTAssertEqual(LightingMode.colorfulGradient.name, "彩色漸變（待機）")
    }
}
