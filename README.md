# MK-02 設定工具

原生 macOS SwiftUI 設定工具，適用於 ITPROTECH MK-02BK：

- USB Vendor ID：`0x8808`
- USB Product ID：`0x6601`
- 設定介面：Vendor HID Usage Page `0xFF00` / Usage `1`

## 功能

- 讀取左右鍵目前設定
- 設定標準鍵、F1–F24、Command／Option／Control／Shift 組合鍵
- 設定常用媒體鍵
- 設定每顆按鍵的延遲
- 設定 15 種燈光效果與自訂 RGB
- JSON 備份與還原

本專案刻意不實作韌體燒錄命令。

授權條款：MIT。

`Tools/MK02SetLighting.swift` 是開發／實機驗證用的燈效命令列工具，只接受已知的 `0...14` 模式。

燈效模式 `12` 依原廠英文資源標示為 `Colorful gradient`；原廠中文底層資源的「常亮模式」是誤導性翻譯。

## 兩鍵同時按下

`Karabiner/mk02-simultaneous-f18.json` 可匯入 Karabiner-Elements：

- 左鍵單按仍是 F16。
- 右鍵單按仍是 F17。
- F16 + F17 在 100 ms 內同時按下時輸出 F18。
- 規則限定 USB Vendor ID `0x8808`、Product ID `0x6601`，不影響其他鍵盤。

在 BetterTouchTool 將 F18 綁定到需要的第三個動作即可。

## 編譯

```sh
xcodegen generate
xcodebuild \
  -project MK02Configurator.xcodeproj \
  -scheme MK02Configurator \
  -configuration Release \
  -derivedDataPath build \
  build
```

編譯完成的 App 位於：

```text
build/Build/Products/Release/MK02Configurator.app
```

一般測試只會讀取裝置。若要明確執行「讀取 → 原值寫回 → 再讀取」的實機測試，使用專用 scheme：

```sh
xcodebuild \
  -project MK02Configurator.xcodeproj \
  -scheme MK02HardwareWriteTest \
  -destination 'platform=macOS' \
  test
```

## 安全設計

- 開啟 App 只會偵測裝置並讀取設定。
- 寫入前會顯示確認視窗。
- 不包含韌體更新或進入燒錄模式的功能。
- 從原廠工具讀到、但目前 UI 不支援編輯的滑鼠或巨集設定，會保留原始位元組。
