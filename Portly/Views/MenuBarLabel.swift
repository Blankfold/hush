import SwiftUI

/// The status item: an icon, plus the number of listening ports if enabled.
struct MenuBarLabel: View {
    let model: PortsViewModel

    var body: some View {
        let count = model.menuBarCount
        if model.settings.showCountInMenuBar && model.hasLoaded && count > 0 {
            HStack(spacing: 3) {
                Image(systemName: "point.3.filled.connected.trianglepath.dotted")
                Text(verbatim: String(count)).monospacedDigit()
            }
            .accessibilityLabel("Portly, \(count) listening ports")
        } else {
            Image(systemName: "point.3.filled.connected.trianglepath.dotted")
                .accessibilityLabel("Portly")
        }
    }
}
