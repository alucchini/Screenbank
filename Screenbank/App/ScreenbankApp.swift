import SwiftData
import SwiftUI

@main
struct ScreenbankApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Screenbank", id: "main") {
            RootView(model: model)
        }
        .modelContainer(model.container)
        .commands { AppCommands(model: model) }

        Settings {
            SettingsView(model: model)
        }
    }
}
