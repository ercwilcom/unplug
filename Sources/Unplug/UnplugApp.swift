import SwiftUI

@main
struct UnplugApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            Image(systemName: model.iconName)
                .accessibilityLabel(Text("app.name"))
        }
    }
}
