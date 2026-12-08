import SwiftUI

@main
struct PortlyApp: App {
    @State private var model = PortsViewModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(settings: model.settings)
        }
    }
}
