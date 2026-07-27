import SwiftUI

struct ContentView: View {
    @ObservedObject var model: AppModel
    @State private var showApplyConfirmation = false

    var body: some View {
        VStack(spacing: 18) {
            header

            GroupBox {
                HStack(alignment: .top, spacing: 16) {
                    KeyEditorCard(
                        title: "左鍵",
                        setting: $model.configuration.left,
                        options: model.options(for: model.configuration.left)
                    )
                    Divider()
                    KeyEditorCard(
                        title: "右鍵",
                        setting: $model.configuration.right,
                        options: model.options(for: model.configuration.right)
                    )
                }
                .padding(6)
            } label: {
                Label("按鍵設定", systemImage: "keyboard")
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("燈光效果", selection: $model.configuration.lighting) {
                        ForEach(LightingMode.allCases) { mode in
                            Text(mode.name).tag(mode)
                        }
                    }

                    HStack {
                        ColorPicker(
                            "自訂顏色",
                            selection: Binding(
                                get: { model.configuration.color.swiftUIColor },
                                set: { model.configuration.color = RGBColor(color: $0) }
                            ),
                            supportsOpacity: false
                        )
                        .disabled(model.configuration.lighting != .custom)

                        Text(
                            String(
                                format: "#%02X%02X%02X",
                                model.configuration.color.red,
                                model.configuration.color.green,
                                model.configuration.color.blue
                            )
                        )
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                    }

                    Text("選擇「自訂顏色」後，顏色才會寫入鍵盤。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(6)
            } label: {
                Label("燈光", systemImage: "lightbulb.led")
            }

            Spacer(minLength: 0)

            HStack {
                Button("載入備份…") { model.loadBackup() }
                Button("儲存備份…") { model.saveBackup() }

                Spacer()

                Text(model.activityText)
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Button("套用到鍵盤") {
                    showApplyConfirmation = true
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.isConnected || model.isApplying)
            }
        }
        .padding(22)
        .alert("寫入 MK-02BK？", isPresented: $showApplyConfirmation) {
            Button("取消", role: .cancel) {}
            Button("寫入") { model.applyConfiguration() }
        } message: {
            Text("左右鍵、燈光和延遲設定會儲存到鍵盤本體。")
        }
        .alert(
            "MK-02 設定工具",
            isPresented: Binding(
                get: { model.alertMessage != nil },
                set: { if !$0 { model.alertMessage = nil } }
            )
        ) {
            Button("好") { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "keyboard.badge.ellipsis")
                .font(.system(size: 34))
                .foregroundStyle(.tint)

            VStack(alignment: .leading, spacing: 3) {
                Text("MK-02 設定工具")
                    .font(.title2.weight(.semibold))
                Text("ITPROTECH MK-02BK · USB HID 8808:6601")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 7) {
                Circle()
                    .fill(model.isConnected ? Color.green : Color.red)
                    .frame(width: 9, height: 9)
                Text(model.connectionText)
            }
            .font(.callout.weight(.medium))

            Button {
                model.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("重新偵測並讀取")
        }
    }
}
private struct KeyEditorCard: View {
    let title: String
    @Binding var setting: KeySetting
    let options: [ActionOption]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            Picker(
                "動作",
                selection: Binding(
                    get: { setting.selectionID },
                    set: { newID in
                        if let option = options.first(where: { $0.id == newID }) {
                            setting.apply(option)
                        }
                    }
                )
            ) {
                ForEach(options) { option in
                    Text(option.name).tag(option.id)
                }
            }
            .frame(minWidth: 260)

            VStack(alignment: .leading, spacing: 7) {
                Text("修飾鍵")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    modifierToggle("⌃ Control", mask: ModifierMask.control)
                    modifierToggle("⇧ Shift", mask: ModifierMask.shift)
                }
                HStack(spacing: 12) {
                    modifierToggle("⌥ Option", mask: ModifierMask.option)
                    modifierToggle("⌘ Command", mask: ModifierMask.command)
                }
            }
            .disabled(setting.type != 1)

            Stepper(
                value: $setting.delayMilliseconds,
                in: 0...60_000,
                step: 10
            ) {
                Text("延遲：\(setting.delayMilliseconds) ms")
                    .font(.callout)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func modifierToggle(_ label: String, mask: UInt8) -> some View {
        Toggle(
            label,
            isOn: Binding(
                get: { setting.hasModifier(mask) },
                set: { setting.setModifier(mask, enabled: $0) }
            )
        )
        .toggleStyle(.checkbox)
        .frame(minWidth: 110, alignment: .leading)
    }
}
