import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemNote: String?

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                if let loginItemNote {
                    HStack {
                        Text(loginItemNote)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                            .controlSize(.small)
                    }
                }

                Toggle("Show port count in menu bar", isOn: $settings.showCountInMenuBar)

                Picker("Background refresh", selection: $settings.backgroundInterval) {
                    ForEach(AppSettings.intervalChoices, id: \.self) { seconds in
                        Text(Self.label(forSeconds: seconds)).tag(seconds)
                    }
                }
                .disabled(!settings.showCountInMenuBar)
                .help("How often Hush checks ports while the menu is closed. Only used for the menu bar count.")

                Toggle("Hide other users' and system processes", isOn: $settings.hideOtherUsers)
            }

            Section("About") {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hush").font(.headline)
                        Text("Quiet the noisy ports.")
                            .font(.caption)
                        Text("Version \(AppInfo.version)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    Spacer()
                    Text("BLANKFOLD")
                        .font(.caption2.weight(.semibold))
                        .kerning(1.5)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("No network access. No analytics. Everything stays on your Mac.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Check for Updates…") { AppInfo.openReleasesPage() }
                        .controlSize(.small)
                        .help("Opens the latest release on GitHub in your browser. Hush itself never goes online.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { refreshLoginItemState() }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled, service.status != .enabled {
                try service.register()
            } else if !enabled, service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            }
        } catch {
            loginItemNote = error.localizedDescription
        }
        refreshLoginItemState()
    }

    private func refreshLoginItemState() {
        let status = SMAppService.mainApp.status
        if status == .requiresApproval {
            loginItemNote = "Approve Hush in System Settings › Login Items."
        } else if status == .enabled || !launchAtLogin {
            loginItemNote = nil
        }
        let enabled = status == .enabled || status == .requiresApproval
        if launchAtLogin != enabled { launchAtLogin = enabled }
    }

    static func label(forSeconds seconds: Int) -> String {
        seconds < 60 ? "Every \(seconds) s" : "Every \(seconds / 60) min"
    }
}
