import SwiftUI

@main
struct UnplugApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var updater = Updater()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model, updater: updater)
        } label: {
            Image(systemName: model.iconName)
                .accessibilityLabel(Text("app.name"))
        }
    }
}
