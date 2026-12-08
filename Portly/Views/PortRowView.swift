import SwiftUI
import PortlyCore

struct PortRowView: View {
    let row: PortRow
    let isSelected: Bool
    let stopState: StopState?
    let model: PortsViewModel

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                portBadge
                details
                Spacer(minLength: 4)
                trailing
            }
            if let stopState {
                StopPanel(row: row, state: stopState, model: model)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(background, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture { model.selection = row.id }
        .onTapGesture(count: 2) { model.openInBrowser(row) }
        .contextMenu { contextMenu }
        .animation(.easeOut(duration: 0.15), value: stopState)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Port \(row.port.port), \(row.port.processName)")
    }

    // MARK: Parts

    private var portBadge: some View {
        Text(verbatim: String(row.port.port))
            .font(.system(.callout, design: .monospaced).weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(row.isCommonPort ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .frame(minWidth: 58)
            .background {
                if row.isCommonPort {
                    Capsule().fill(.tint.opacity(0.14))
                }
            }
            .opacity(row.isOwnProcess ? 1 : 0.55)
            .help(row.isCommonPort ? "Common dev port" : "")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(row.port.processName)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let project = row.project {
                    Text("·").foregroundStyle(.tertiary)
                    Text(project)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(row.workingDirectory ?? "")
                }
            }
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .opacity(row.isOwnProcess ? 1 : 0.55)
    }

    private var subtitle: String {
        var parts = ["PID \(row.port.pid)", row.port.userLabel]
        if row.port.isLoopbackOnly { parts.append("local only") }
        if !row.isOwnProcess { parts.append("can't stop: not your process") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var trailing: some View {
        if !row.isOwnProcess {
            Image(systemName: "lock.fill")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .help("Owned by \(row.port.userLabel). Portly only stops your own processes.")
        } else if stopState == .stopping {
            ProgressView().controlSize(.small)
        } else {
            HStack(spacing: 2) {
                if isHovering || isSelected {
                    RowButton(symbol: "safari", help: "Open http://localhost:\(row.port.port)") { model.openInBrowser(row) }
                    RowButton(symbol: "doc.on.doc", help: "Copy port") { model.copyPort(row) }
                    RowButton(symbol: "folder", help: "Reveal project in Finder") { model.revealInFinder(row) }
                        .disabled(row.workingDirectory == nil)
                }
                RowButton(symbol: "stop.circle", help: "Stop \(row.port.processName)", role: .destructive) { model.requestStop(row) }
            }
        }
    }

    @ViewBuilder
    private var contextMenu: some View {
        Button("Open in Browser") { model.openInBrowser(row) }
        Button("Copy Port") { model.copyPort(row) }
        Button("Reveal in Finder") { model.revealInFinder(row) }
            .disabled(row.workingDirectory == nil)
        Divider()
        Button("Stop \(row.port.processName)") { model.requestStop(row) }
            .disabled(!row.isOwnProcess)
    }

    private var background: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.selection.opacity(0.35)) }
        if isHovering { return AnyShapeStyle(.quaternary.opacity(0.5)) }
        return AnyShapeStyle(.clear)
    }
}

private struct RowButton: View {
    let symbol: String
    let help: String
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Image(systemName: symbol)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(role == .destructive ? AnyShapeStyle(.red.opacity(0.85)) : AnyShapeStyle(.secondary))
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Inline confirmation / progress / result panel under a row.
private struct StopPanel: View {
    let row: PortRow
    let state: StopState
    let model: PortsViewModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            Text(message)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            buttons
        }
        .padding(8)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private var buttons: some View {
        switch state {
        case .confirming:
            Button("Cancel") { model.cancelStop(row) }
                .controlSize(.small)
            Button("Stop", role: .destructive) { model.confirmStop(row) }
                .controlSize(.small)
        case .stillRunning:
            Button("Cancel") { model.cancelStop(row) }
                .controlSize(.small)
            Button("Force Quit", role: .destructive) { model.forceQuit(row) }
                .controlSize(.small)
        case .failed:
            Button("OK") { model.cancelStop(row) }
                .controlSize(.small)
        case .stopping:
            ProgressView().controlSize(.small)
        }
    }

    private var message: String {
        switch state {
        case .confirming(.containerBackend):
            "This stops \(row.port.processName) and all its containers. Stop anyway?"
        case .confirming:
            "“\(row.port.processName)” isn't a typical dev server. Stop it?"
        case .stopping:
            "Stopping…"
        case .stillRunning:
            "Still running after 2 seconds."
        case .failed(let reason):
            "Couldn't stop: \(reason)"
        }
    }

    private var symbol: String {
        switch state {
        case .confirming(.containerBackend), .stillRunning, .failed: "exclamationmark.triangle.fill"
        default: "questionmark.circle.fill"
        }
    }

    private var tint: Color {
        switch state {
        case .confirming(.containerBackend), .failed: .red
        case .stillRunning: .orange
        default: .accentColor
        }
    }
}
