import Foundation
import Darwin

public enum StopOutcome: Sendable, Equatable {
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

    public init() {}

    public static func isOwnedByCurrentUser(_ port: ListeningPort) -> Bool {
        port.uid == currentUID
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

        if kill(pid, signal) != 0 {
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
