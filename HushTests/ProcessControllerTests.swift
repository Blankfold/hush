import Foundation
import Testing
@testable import HushCore

@Suite("ProcessController selection validation")
struct ProcessControllerTests {
    private static let selected = ListeningPort(
        pid: Int32.max, port: 3000, processName: "node",
        uid: ProcessController.currentUID, user: "owner", addresses: ["127.0.0.1"]
    )

    @Test("Stale selections never send a signal", arguments: [false, true])
    func staleSelections(force: Bool) async {
        var changed: [ListeningPort] = []
        var port = Self.selected
        port.pid -= 1
        changed.append(port)
        port = Self.selected
        port.port += 1
        changed.append(port)
        port = Self.selected
        port.processName = "replacement"
        changed.append(port)
        port = Self.selected
        port.uid = nil
        changed.append(port)
        port = Self.selected
        port.uid = ProcessController.currentUID + 1
        changed.append(port)
        port = Self.selected
        port.user = "replacement"
        changed.append(port)
        port = Self.selected
        port.addresses = ["*"]
        changed.append(port)

        // Include disappearance and every field changing independently, even
        // when the PID and port (the row's identity) stay the same.
        for current in [[]] + changed.map({ [$0] }) {
            let signals = SignalRecorder()
            let controller = ProcessController { signals.record(pid: $0, signal: $1) }
            let scanner = StubScanner(ports: current)
            let outcome = if force {
                await controller.forceKill(port: Self.selected, scanner: scanner)
            } else {
                await controller.terminate(port: Self.selected, scanner: scanner)
            }
            #expect(outcome == .staleSelection)
            #expect(signals.calls.isEmpty)
        }
    }

    @Test("Failed validation never sends a signal", arguments: [false, true])
    func failedScan(force: Bool) async {
        let signals = SignalRecorder()
        let controller = ProcessController { signals.record(pid: $0, signal: $1) }
        let scanner = StubScanner(ports: [], fails: true)
        let outcome = if force {
            await controller.forceKill(port: Self.selected, scanner: scanner)
        } else {
            await controller.terminate(port: Self.selected, scanner: scanner)
        }
        guard case .failed = outcome else {
            Issue.record("Expected validation failure, got \(outcome)")
            return
        }
        #expect(signals.calls.isEmpty)
    }

    @Test("Unchanged selections send the requested signal", arguments: [false, true])
    func unchangedSelection(force: Bool) async {
        let signals = SignalRecorder()
        let controller = ProcessController { signals.record(pid: $0, signal: $1) }
        let scanner = StubScanner(ports: [Self.selected])
        if force {
            _ = await controller.forceKill(port: Self.selected, scanner: scanner, grace: .zero)
        } else {
            _ = await controller.terminate(port: Self.selected, scanner: scanner, grace: .zero)
        }
        #expect(signals.calls.count == 1)
        #expect(signals.calls.first?.pid == Self.selected.pid)
        #expect(signals.calls.first?.signal == (force ? SIGKILL : SIGTERM))
    }
}

private struct StubScanner: PortScanner {
    var ports: [ListeningPort]
    var fails = false

    func scan() async throws -> [ListeningPort] {
        if fails { throw CommandError.timedOut(5) }
        return ports
    }

    func workingDirectory(of pid: Int32) async -> String? { nil }
}

private final class SignalRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [(pid: Int32, signal: Int32)] = []

    var calls: [(pid: Int32, signal: Int32)] { lock.withLock { recorded } }

    func record(pid: Int32, signal: Int32) -> Int32 {
        lock.withLock { recorded.append((pid, signal)) }
        return 0
    }
}
