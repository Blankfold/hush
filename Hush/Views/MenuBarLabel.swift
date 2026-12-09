import SwiftUI

/// The status item: a template ring-and-dot icon, plus the number of listening ports if enabled.
/// The dot is filled while at least one port is listening and hollow when nothing is.
struct MenuBarLabel: View {
    let model: PortsViewModel

    var body: some View {
        let count = model.menuBarCount
        let listening = model.hasLoaded && count > 0
        let icon = Image(listening ? "MenuBarFilled" : "MenuBarHollow")
            .renderingMode(.template)
        if model.settings.showCountInMenuBar && listening {
            HStack(spacing: 3) {
                icon
                Text(verbatim: String(count)).monospacedDigit()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Hush, \(count) listening ports")
        } else {
            icon.accessibilityLabel(listening ? "Hush, listening ports" : "Hush, no listening ports")
        }
    }
}
