import AppKit
import Observation
import HushCore

/// One row in the menu: a listening port plus everything the UI needs to render it.
struct PortRow: Identifiable, Equatable {
    let port: ListeningPort
    let workingDirectory: String?
    let kind: ProcessKind
    let isOwnProcess: Bool

    var id: String { port.id }

    /// Last path component of the working directory, if it says anything useful.
    var project: String? {
        guard let workingDirectory, workingDirectory != "/" else { return nil }
        if workingDirectory == NSHomeDirectory() { return "~" }
        return (workingDirectory as NSString).lastPathComponent
    }

    var isCommonPort: Bool { CommonPorts.isCommon(port.port) }

    var localURL: URL? { URL(string: "http://localhost:\(port.port)") }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return String(port.port).hasPrefix(q)
            || port.processName.lowercased().contains(q)
            || (project?.lowercased().contains(q) ?? false)
            || String(port.pid) == q
            || port.userLabel.lowercased() == q
    }
}

/// Per-row state of the stop flow.
enum StopState: Equatable {
    case confirming(ProcessKind)
    case stopping
    case stillRunning
    case failed(String)
}

@MainActor
@Observable
final class PortsViewModel {
    let settings: AppSettings

    private(set) var rows: [PortRow] = []
    private(set) var hasLoaded = false
    private(set) var isRefreshing = false
    private(set) var lastError: String?
    private(set) var lastUpdated: Date?
    private(set) var stopStates: [PortRow.ID: StopState] = [:]

    var query = "" {
        didSet { selectFirstIfNeeded() }
    }
    var selection: PortRow.ID?

    /// Set by the menu window when it opens/closes. Drives the refresh cadence.
    var isMenuOpen = false {
        didSet {
            guard isMenuOpen != oldValue else { return }
            if !isMenuOpen {
                query = ""
                stopStates = stopStates.filter { $0.value == .stopping }
            }
            schedulePolling()
        }
    }

    @ObservationIgnored private let scanner: any PortScanner
    @ObservationIgnored private let controller: ProcessController
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var workingDirectories: [Int32: String?] = [:]

    static let openInterval: Duration = .seconds(3)

    init(scanner: any PortScanner = LsofPortScanner(), controller: ProcessController = ProcessController(), settings: AppSettings = AppSettings()) {
        self.scanner = scanner
        self.controller = controller
        self.settings = settings
        settings.onChange = { [weak self] in
            self?.schedulePolling()
        }
        schedulePolling()
    }

    // MARK: Derived state

    /// Rows after the "hide other users" setting, before the search filter.
    var visibleRows: [PortRow] {
        settings.hideOtherUsers ? rows.filter(\.isOwnProcess) : rows
    }

    var filteredRows: [PortRow] {
        visibleRows.filter { $0.matches(query) }
    }

    var menuBarCount: Int { visibleRows.count }

    // MARK: Refreshing

    /// (Re)starts the polling loop: every 3 s while open; while closed only if the
    /// menu bar count is shown, at the configured interval.
    private func schedulePolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let open = self.isMenuOpen
                let background = self.settings.showCountInMenuBar
                guard open || background else { return }  // idle until the menu opens

                await self.refresh()

                let delay: Duration = open ? Self.openInterval : .seconds(self.settings.backgroundInterval)
                try? await Task.sleep(for: delay)
            }
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            let ports = try await scanner.scan()
            let livePIDs = Set(ports.map(\.pid))
            workingDirectories = workingDirectories.filter { livePIDs.contains($0.key) }

            // Working directories are only needed for display, so skip them while closed.
            if isMenuOpen {
                await loadWorkingDirectories(for: ports)
            }

            rows = ports.map { port in
                PortRow(
                    port: port,
                    workingDirectory: workingDirectories[port.pid] ?? nil,
                    kind: ProcessKind.classify(port.processName),
                    isOwnProcess: ProcessController.isOwnedByCurrentUser(port)
                )
            }
            let ids = Set(rows.map(\.id))
            stopStates = stopStates.filter { ids.contains($0.key) }
            lastError = nil
            lastUpdated = .now
        } catch {
            lastError = error.localizedDescription
        }
        hasLoaded = true
        selectFirstIfNeeded()
    }

    private func loadWorkingDirectories(for ports: [ListeningPort]) async {
        let missing = Set(ports.map(\.pid)).filter { workingDirectories[$0] == nil }
        guard !missing.isEmpty else { return }
        let scanner = self.scanner
        let found = await withTaskGroup(of: (Int32, String?).self) { group in
            for pid in missing {
                group.addTask { (pid, await scanner.workingDirectory(of: pid)) }
            }
            var result: [Int32: String?] = [:]
            for await (pid, path) in group { result[pid] = .some(path) }
            return result
        }
        workingDirectories.merge(found) { _, new in new }
    }

    // MARK: Selection

    private func selectFirstIfNeeded() {
        let ids = filteredRows.map(\.id)
        if let selection, ids.contains(selection) { return }
        selection = ids.first
    }

    func moveSelection(by offset: Int) {
        let ids = filteredRows.map(\.id)
        guard !ids.isEmpty else { selection = nil; return }
        guard let current = selection, let index = ids.firstIndex(of: current) else {
            selection = ids.first
            return
        }
        selection = ids[max(0, min(ids.count - 1, index + offset))]
    }

    var selectedRow: PortRow? {
        guard let selection else { return nil }
        return filteredRows.first { $0.id == selection }
    }

    // MARK: Row actions

    func openInBrowser(_ row: PortRow) {
        guard let url = row.localURL else { return }
        NSWorkspace.shared.open(url)
    }

    func copyPort(_ row: PortRow) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(String(row.port.port), forType: .string)
    }

    func revealInFinder(_ row: PortRow) {
        guard let path = row.workingDirectory else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path, isDirectory: true)])
    }

    /// Entry point for the stop button: stops dev servers right away, asks first for anything else.
    func requestStop(_ row: PortRow) {
        guard row.isOwnProcess else { return }
        if stopStates[row.id] == .stopping { return }
        if row.kind == .devServer {
            Task { await stop(row) }
        } else {
            stopStates[row.id] = .confirming(row.kind)
        }
    }

    func confirmStop(_ row: PortRow) {
        Task { await stop(row) }
    }

    func cancelStop(_ row: PortRow) {
        stopStates[row.id] = nil
    }

    func forceQuit(_ row: PortRow) {
        guard row.isOwnProcess else { return }
        Task {
            stopStates[row.id] = .stopping
            apply(await controller.forceKill(port: row.port, scanner: scanner), to: row)
            await refresh()
        }
    }

    private func stop(_ row: PortRow) async {
        guard row.isOwnProcess else { return }
        stopStates[row.id] = .stopping
        apply(await controller.terminate(port: row.port, scanner: scanner), to: row)
        await refresh()
    }

    private func apply(_ outcome: StopOutcome, to row: PortRow) {
        switch outcome {
        case .staleSelection:
            stopStates[row.id] = nil
            workingDirectories[row.port.pid] = nil
        case .stopped:
            stopStates[row.id] = nil
            workingDirectories[row.port.pid] = nil
        case .stillRunning:
            stopStates[row.id] = .stillRunning
        case .notPermitted:
            stopStates[row.id] = .failed("Not permitted. The process belongs to another user.")
        case .failed(let message):
            stopStates[row.id] = .failed(message)
        }
    }
}
