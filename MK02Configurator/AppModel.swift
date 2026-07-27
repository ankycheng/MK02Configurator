import AppKit
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published var configuration = DeviceConfiguration()
    @Published var isConnected = false
    @Published var connectionText = "正在尋找鍵盤…"
    @Published var activityText = "等待裝置"
    @Published var isApplying = false
    @Published var alertMessage: String?

    private let device = MK02HIDDevice()
    private var receivedKeyReports = Set<UInt8>()
    private var receivedLighting = false

    init() {
        device.onConnectionChange = { [weak self] connected, message in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isConnected = connected
                self.connectionText = message
                self.activityText = connected ? "正在讀取目前設定…" : "等待裝置"
                if connected {
                    self.receivedKeyReports.removeAll()
                    self.receivedLighting = false
                }
            }
        }
        device.onReport = { [weak self] report in
            DispatchQueue.main.async {
                self?.handle(report)
            }
        }
        device.start()
    }

    func refresh() {
        receivedKeyReports.removeAll()
        receivedLighting = false
        activityText = "正在讀取目前設定…"
        device.refreshConnection()
    }

    func applyConfiguration() {
        guard isConnected else {
            alertMessage = "請先連接 MK-02BK。"
            return
        }

        isApplying = true
        activityText = "正在寫入鍵盤…"
        do {
            try device.apply(configuration)
            activityText = "設定已寫入鍵盤"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.isApplying = false
                self?.refresh()
            }
        } catch {
            isApplying = false
            activityText = "寫入失敗"
            alertMessage = error.localizedDescription
        }
    }

    func saveBackup() {
        let panel = NSSavePanel()
        panel.title = "備份 MK-02 設定"
        panel.nameFieldStringValue = "MK-02-backup.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(ConfigurationBackup(configuration: configuration)).write(to: url)
            activityText = "備份已儲存"
        } catch {
            alertMessage = "無法儲存備份：\(error.localizedDescription)"
        }
    }

    func loadBackup() {
        let panel = NSOpenPanel()
        panel.title = "載入 MK-02 設定備份"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let backup = try decoder.decode(ConfigurationBackup.self, from: Data(contentsOf: url))
            guard backup.formatVersion == 1 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            configuration = backup.configuration
            activityText = "備份已載入，尚未寫入鍵盤"
        } catch {
            alertMessage = "無法載入備份：\(error.localizedDescription)"
        }
    }

    func options(for setting: KeySetting) -> [ActionOption] {
        if ActionCatalog.option(id: setting.selectionID) != nil {
            return ActionCatalog.standard
        }
        let preserve = ActionOption(
            id: setting.selectionID,
            name: ActionCatalog.name(for: setting),
            type: setting.type,
            data: setting.actionData
        )
        return [preserve] + ActionCatalog.standard
    }

    private func handle(_ report: [UInt8]) {
        guard !report.isEmpty else { return }

        if report[0] == 0x35, report.count >= 54, (report[1] == 1 || report[1] == 2),
           let setting = KeySetting.fromReport(report)
        {
            if report[1] == 1 {
                var value = setting
                value.delayMilliseconds = configuration.left.delayMilliseconds
                configuration.left = value
            } else {
                var value = setting
                value.delayMilliseconds = configuration.right.delayMilliseconds
                configuration.right = value
            }
            receivedKeyReports.insert(report[1])
        } else if report.count >= 3, report[0] == 2, report[1] == 8 {
            configuration.lighting = LightingMode(rawValue: report[2]) ?? .off
            receivedLighting = true
        } else if report.count >= 5, report[0] == 4, report[1] == 100 {
            configuration.color = RGBColor(red: report[3], green: report[2], blue: report[4])
        } else if report.count >= 4, report[0] == 3, report[1] == 88 {
            configuration.left.delayMilliseconds = Int(report[2]) << 8 | Int(report[3])
        } else if report.count >= 4, report[0] == 3, report[1] == 89 {
            configuration.right.delayMilliseconds = Int(report[2]) << 8 | Int(report[3])
        }

        if receivedKeyReports == [1, 2], receivedLighting {
            activityText = "已讀取目前設定"
        }
    }
}
