import Foundation
import Darwin

public enum StopOutcome: Sendable, Equatable {
    /// The selected listener no longer matches a fresh scan. No signal was sent.
    case staleSelection
    /// The process is gone.
    case stopped
    /// Signal delivered, but the process is still alive after the grace period.
    case stillRunning
    /// The process belongs to someone else.
    case notPermitted
    /// Some other `kill(2)` failure.
    case failed(String)
}

/// Sends signals to processes. Only ever targets processes of the current user.
public struct ProcessController: Sendable {
    public static let currentUID: UInt32 = getuid()
    private let sendSignal: @Sendable (Int32, Int32) -> Int32

    public init() {
        sendSignal = { kill($0, $1) }
    }

    init(sendSignal: @escaping @Sendable (Int32, Int32) -> Int32) {
        self.sendSignal = sendSignal
    }

    public static func isOwnedByCurrentUser(_ port: ListeningPort) -> Bool {
        port.uid == currentUID
    }

    /// Revalidates the selected listener immediately before sending SIGTERM.
    public func terminate(port: ListeningPort, scanner: any PortScanner, grace: Duration = .seconds(2)) async -> StopOutcome {
        await send(SIGTERM, to: port, scanner: scanner, grace: grace)
    }

    /// Revalidates the selected listener immediately before sending SIGKILL.
    public func forceKill(port: ListeningPort, scanner: any PortScanner, grace: Duration = .seconds(1)) async -> StopOutcome {
        await send(SIGKILL, to: port, scanner: scanner, grace: grace)
    }

    private func send(_ signal: Int32, to port: ListeningPort, scanner: any PortScanner, grace: Duration) async -> StopOutcome {
        do {
            let current = try await scanner.scan()
            guard Self.isOwnedByCurrentUser(port), current.contains(port) else {
                return .staleSelection
            }
        } catch {
            return .failed(error.localizedDescription)
        }
        return await send(signal, to: port.pid, grace: grace)
    }

    /// Sends SIGTERM and waits up to `grace` seconds for the process to exit.
    public func terminate(pid: Int32, grace: Duration = .seconds(2)) async -> StopOutcome {
        await send(SIGTERM, to: pid, grace: grace)
    }

    /// Sends SIGKILL and waits briefly for the process to disappear.
    public func forceKill(pid: Int32, grace: Duration = .seconds(1)) async -> StopOutcome {
        await send(SIGKILL, to: pid, grace: grace)
    }

    public func isRunning(pid: Int32) -> Bool {
        // Signal 0 checks existence; EPERM means it exists but isn't ours.
        kill(pid, 0) == 0 || errno == EPERM
    }

    private func send(_ signal: Int32, to pid: Int32, grace: Duration) async -> StopOutcome {
        // Never signal process groups, init, or ourselves.
        guard pid > 1, pid != getpid() else { return .notPermitted }

        if sendSignal(pid, signal) != 0 {
            let code = errno
            switch code {
            case ESRCH: return .stopped
            case EPERM: return .notPermitted
            default: return .failed(String(cString: strerror(code)))
            }
        }

        let clock = ContinuousClock()
        let deadline = clock.now + grace
        while clock.now < deadline {
            if !isRunning(pid: pid) { return .stopped }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return isRunning(pid: pid) ? .stillRunning : .stopped
    }
}
