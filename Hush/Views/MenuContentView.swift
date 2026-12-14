import SwiftUI
import HushCore

/// The popover-style window shown from the menu bar.
struct MenuContentView: View {
    @Bindable var model: PortsViewModel
    @Environment(\.openSettings) private var openSettings
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            searchField
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: 400)
        .background(
            MenuWindowObserver(
                onOpen: {
                    model.isMenuOpen = true
                    searchFocused = true
                },
                onClose: { model.isMenuOpen = false },
                onKeyDown: handleKey
            )
        )
        .onAppear { model.isMenuOpen = true; searchFocused = true }
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 8) {
            Image(model.hasLoaded && model.menuBarCount > 0 ? "MenuBarFilled" : "MenuBarHollow")
                .renderingMode(.template)
                .foregroundStyle(.tint)
            Text("Hush")
                .font(.headline)
            Spacer()
            if model.isRefreshing && !model.hasLoaded {
                ProgressView().controlSize(.small)
            }
            Button {
                Task { await model.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Refresh now")
            .keyboardShortcut("r", modifiers: .command)

            Button {
                NSApp.activate()
                openSettings()
                NSApp.activate()
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings")
            .keyboardShortcut(",", modifiers: .command)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Filter by port, process or project", text: $model.query)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onSubmit { if let row = model.selectedRow { model.openInBrowser(row) } }
            if !model.query.isEmpty {
                Button {
                    model.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear filter")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7))
    }

    @ViewBuilder
    private var content: some View {
        let rows = model.filteredRows
        if !model.hasLoaded {
            placeholder(symbol: "hourglass", title: "Scanning ports…", subtitle: nil)
        } else if let error = model.lastError, model.rows.isEmpty {
            placeholder(symbol: "exclamationmark.triangle", title: "Couldn't scan ports", subtitle: error)
        } else if model.visibleRows.isEmpty {
            placeholder(symbol: "checkmark.circle", title: "Nothing listening. Nice.", subtitle: nil)
        } else if rows.isEmpty {
            placeholder(symbol: "magnifyingglass", title: "No matches", subtitle: "Nothing matches “\(model.query)”.")
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(rows) { row in
                            PortRowView(
                                row: row,
                                isSelected: model.selection == row.id,
                                stopState: model.stopStates[row.id],
                                model: model
                            )
                            .id(row.id)
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 440)
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: model.selection) { _, id in
                    guard let id else { return }
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(id) }
                }
            }
        }
    }

    private func placeholder(symbol: String, title: String, subtitle: String?) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.callout.weight(.medium))
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 24)
    }

    private var footer: some View {
        HStack {
            if let error = model.lastError, !model.rows.isEmpty {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            } else if model.hasLoaded {
                Text(countText)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Check for Updates…") { AppInfo.openReleasesPage() }
                .buttonStyle(.borderless)
                .help("You have Hush \(AppInfo.shortVersion). Opens the latest release on GitHub in your browser.")
            Text("v\(AppInfo.shortVersion)")
                .foregroundStyle(.tertiary)
                .help("Installed version")
            Button("Quit Hush") { NSApp.terminate(nil) }
                .buttonStyle(.borderless)
                .keyboardShortcut("q", modifiers: .command)
        }
        .font(.caption)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var countText: String {
        let count = model.visibleRows.count
        return count == 1 ? "1 listening port" : "\(count) listening ports"
    }

    // MARK: Keyboard

    /// Handles navigation keys while the menu window is key. Returns true if consumed.
    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        switch (event.keyCode, flags) {
        case (KeyCode.down, _):
            model.moveSelection(by: 1)
            return true
        case (KeyCode.up, _):
            model.moveSelection(by: -1)
            return true
        case (KeyCode.escape, _) where !model.query.isEmpty:
            model.query = ""
            return true
        case (KeyCode.delete, .command):
            guard let row = model.selectedRow, row.isOwnProcess else { return false }
            model.requestStop(row)
            return true
        case (KeyCode.c, .command):
            // Leave ⌘C alone when the user has text selected in the search field.
            if let editor = event.window?.firstResponder as? NSTextView, editor.selectedRange().length > 0 {
                return false
            }
            guard let row = model.selectedRow else { return false }
            model.copyPort(row)
            return true
        default:
            return false
        }
    }

    private enum KeyCode {
        static let c: UInt16 = 8
        static let delete: UInt16 = 51
        static let escape: UInt16 = 53
        static let down: UInt16 = 125
        static let up: UInt16 = 126
    }
}
