import SwiftUI

@main
struct MK02ConfiguratorApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .frame(minWidth: 760, minHeight: 650)
        }
        .windowResizability(.contentMinSize)

        Settings {
            Text("MK-02 設定工具")
                .padding()
        }
    }
}
