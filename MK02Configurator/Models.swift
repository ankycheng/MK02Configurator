import AppKit
import SwiftUI

enum MK02Protocol {
    static let vendorID = 0x8808
    static let productID = 0x6601
    static let usagePage = 0xFF00
    static let usage = 0x0001
    static let reportLength = 64
    static let keyPayloadLength = 53

    static func wrappedReport(payload: [UInt8]) -> [UInt8] {
        precondition(payload.count <= reportLength - 1)
        var report = [UInt8](repeating: 0, count: reportLength)
        report[0] = UInt8(payload.count)
        report.replaceSubrange(1..<(payload.count + 1), with: payload)
        return report
    }

    static func keyPayload(index: UInt8, setting: KeySetting) -> [UInt8] {
        var payload = [UInt8](repeating: 0, count: keyPayloadLength)
        payload[0] = index
        payload[1] = setting.type
        let action = Array(setting.actionData.prefix(keyPayloadLength - 2))
        payload.replaceSubrange(2..<(2 + action.count), with: action)
        return payload
    }

    static func lightingPayload(mode: LightingMode) -> [UInt8] {
        [0x57, mode.rawValue]
    }

    static func colorPayload(_ color: RGBColor) -> [UInt8] {
        // The controller uses G-R-B order, unlike normal RGB APIs.
        [0x70, color.green, color.red, color.blue]
    }

    static func delayPayload(index: UInt8, milliseconds: Int) -> [UInt8] {
        let value = UInt16(clamping: milliseconds)
        return [0x57 + index, UInt8(value >> 8), UInt8(value & 0xFF)]
    }
}

struct KeySetting: Codable, Equatable {
    /// 0 = disabled, 1 = keyboard, 2 = mouse, 3 = consumer/media, 4 = macro.
    var type: UInt8
    /// The 51 bytes following the type byte. Keeping all bytes preserves actions
    /// created by the Windows utility even when this UI cannot edit them yet.
    var actionData: [UInt8]
    var delayMilliseconds: Int

    init(
        type: UInt8 = 1,
        actionData: [UInt8] = [0, 0x6B],
        delayMilliseconds: Int = 0
    ) {
        self.type = type
        self.actionData = Self.normalized(actionData)
        self.delayMilliseconds = min(max(delayMilliseconds, 0), 60_000)
    }

    var modifier: UInt8 {
        get { actionData[0] }
        set { actionData[0] = newValue }
    }

    var keyCode: UInt8 {
        get { actionData[1] }
        set { actionData[1] = newValue }
    }

    var selectionID: String {
        switch type {
        case 0:
            return "disabled"
        case 1:
            return "key-\(keyCode)"
        case 3:
            return "media-" + actionData.prefix(4).map { String(format: "%02X", $0) }.joined()
        default:
            return "preserve-\(type)"
        }
    }

    mutating func apply(_ option: ActionOption) {
        type = option.type
        actionData = Self.normalized(option.data)
    }

    mutating func setModifier(_ mask: UInt8, enabled: Bool) {
        if enabled {
            modifier |= mask
        } else {
            modifier &= ~mask
        }
    }

    func hasModifier(_ mask: UInt8) -> Bool {
        modifier & mask != 0
    }

    static func fromReport(_ report: [UInt8], delay: Int = 0) -> KeySetting? {
        guard report.count >= 54, report[0] == 0x35 else { return nil }
        return KeySetting(
            type: report[2],
            actionData: Array(report[3...53]),
            delayMilliseconds: delay
        )
    }

    private static func normalized(_ source: [UInt8]) -> [UInt8] {
        Array(source.prefix(51)) + [UInt8](repeating: 0, count: max(0, 51 - source.count))
    }
}

struct DeviceConfiguration: Codable, Equatable {
    var left = KeySetting(type: 1, actionData: [0, 0x6B])
    var right = KeySetting(type: 1, actionData: [0, 0x6C])
    var lighting = LightingMode.colorfulGradient
    var color = RGBColor(red: 255, green: 255, blue: 255)
}

struct ConfigurationBackup: Codable {
    let formatVersion: Int
    let savedAt: Date
    let device: String
    let configuration: DeviceConfiguration

    init(configuration: DeviceConfiguration) {
        formatVersion = 1
        savedAt = Date()
        device = "ITPROTECH MK-02BK (8808:6601)"
        self.configuration = configuration
    }
}

enum LightingMode: UInt8, CaseIterable, Codable, Identifiable {
    case off = 0
    case pressRandom
    case pressRed
    case pressGreen
    case pressBlue
    case pressYellow
    case pressCyan
    case pressPurple
    case pressWhite
    case doubleBreathing
    case doubleFlash
    case singleFlash
    case colorfulGradient
    case lamp
    case custom

    var id: UInt8 { rawValue }

    var name: String {
        switch self {
        case .off: return "關閉"
        case .pressRandom: return "按下：隨機顏色"
        case .pressRed: return "按下：紅色"
        case .pressGreen: return "按下：綠色"
        case .pressBlue: return "按下：藍色"
        case .pressYellow: return "按下：黃色"
        case .pressCyan: return "按下：青色"
        case .pressPurple: return "按下：紫色"
        case .pressWhite: return "按下：白色"
        case .doubleBreathing: return "按下：雙鍵呼吸"
        case .doubleFlash: return "按下：雙鍵閃爍"
        case .singleFlash: return "按下：單鍵閃爍"
        case .colorfulGradient: return "彩色漸變（待機）"
        case .lamp: return "檯燈（白色常亮）"
        case .custom: return "自訂顏色"
        }
    }
}

struct RGBColor: Codable, Equatable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8

    var swiftUIColor: Color {
        Color(
            red: Double(red) / 255,
            green: Double(green) / 255,
            blue: Double(blue) / 255
        )
    }

    init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(color: Color) {
        let nsColor = NSColor(color)
        let converted = nsColor.usingColorSpace(.sRGB) ?? nsColor
        red = UInt8(clamping: Int((converted.redComponent * 255).rounded()))
        green = UInt8(clamping: Int((converted.greenComponent * 255).rounded()))
        blue = UInt8(clamping: Int((converted.blueComponent * 255).rounded()))
    }
}

struct ActionOption: Identifiable, Equatable {
    let id: String
    let name: String
    let type: UInt8
    let data: [UInt8]

    static func keyboard(_ name: String, code: UInt8) -> ActionOption {
        ActionOption(id: "key-\(code)", name: name, type: 1, data: [0, code])
    }

    static func media(_ name: String, bytes: [UInt8]) -> ActionOption {
        ActionOption(
            id: "media-" + bytes.map { String(format: "%02X", $0) }.joined(),
            name: name,
            type: 3,
            data: bytes
        )
    }
}

enum ActionCatalog {
    static let standard: [ActionOption] = {
        var result = [
            ActionOption(id: "disabled", name: "停用按鍵", type: 0, data: []),
            .keyboard("Esc", code: 0x29),
            .keyboard("Tab", code: 0x2B),
            .keyboard("Return", code: 0x28),
            .keyboard("Space", code: 0x2C),
            .keyboard("Backspace", code: 0x2A),
            .keyboard("Delete", code: 0x4C),
            .keyboard("Insert", code: 0x49),
            .keyboard("Home", code: 0x4A),
            .keyboard("End", code: 0x4D),
            .keyboard("Page Up", code: 0x4B),
            .keyboard("Page Down", code: 0x4E),
            .keyboard("←", code: 0x50),
            .keyboard("→", code: 0x4F),
            .keyboard("↑", code: 0x52),
            .keyboard("↓", code: 0x51)
        ]

        for value in 1...12 {
            result.append(.keyboard("F\(value)", code: UInt8(0x39 + value)))
        }
        for value in 13...24 {
            result.append(.keyboard("F\(value)", code: UInt8(0x68 + value - 13)))
        }
        for (offset, character) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() {
            result.append(.keyboard(String(character), code: UInt8(0x04 + offset)))
        }
        for (offset, name) in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"].enumerated() {
            result.append(.keyboard(name, code: UInt8(0x1E + offset)))
        }

        result.append(contentsOf: [
            .media("播放／暫停", bytes: [0x04, 0xCD, 0x00, 0x00]),
            .media("停止播放", bytes: [0x04, 0xB7, 0x00, 0x00]),
            .media("上一首", bytes: [0x04, 0xB6, 0x00, 0x00]),
            .media("下一首", bytes: [0x04, 0xB5, 0x00, 0x00]),
            .media("靜音", bytes: [0x04, 0xE2, 0x00, 0x00]),
            .media("音量降低", bytes: [0x04, 0xEA, 0x00, 0x00]),
            .media("音量提高", bytes: [0x04, 0xE9, 0x00, 0x00]),
            .media("螢幕亮度提高", bytes: [0x04, 0x6F, 0x00, 0x00]),
            .media("螢幕亮度降低", bytes: [0x04, 0x70, 0x00, 0x00])
        ])
        return result
    }()

    static func option(id: String) -> ActionOption? {
        standard.first { $0.id == id }
    }

    static func name(for setting: KeySetting) -> String {
        if let option = option(id: setting.selectionID) {
            return option.name
        }
        switch setting.type {
        case 2: return "滑鼠設定（保留原值）"
        case 4: return "巨集設定（保留原值）"
        default: return "未知設定（保留原值）"
        }
    }
}

enum ModifierMask {
    static let control: UInt8 = 0x01
    static let shift: UInt8 = 0x02
    static let option: UInt8 = 0x04
    static let command: UInt8 = 0x08
}
