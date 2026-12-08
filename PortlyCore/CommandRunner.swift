import Foundation

public enum CommandError: Error, Sendable, LocalizedError {
    case launchFailed(String)
    case timedOut(TimeInterval)

    public var errorDescription: String? {
        switch self {
        case .launchFailed(let reason): "Couldn't run lsof: \(reason)"
        case .timedOut(let seconds): "lsof didn't answer within \(Int(seconds)) s."
        }
    }
}

public struct CommandResult: Sendable {
    public var status: Int32
    public var stdout: String
}

/// Runs an executable off the main thread with a hard timeout.
public enum CommandRunner {
    private static let queue = DispatchQueue(label: "com.blankfold.portly.command", qos: .utility, attributes: .concurrent)

    public static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval = 5) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try runBlocking(executable, arguments, timeout: timeout) })
            }
        }
    }

    private static func runBlocking(_ executable: String, _ arguments: [String], timeout: TimeInterval) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        // Fixed, minimal environment: predictable output, no user locale surprises.
        process.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            throw CommandError.launchFailed(error.localizedDescription)
        }

        let timedOut = TimeoutFlag()
        let killer = DispatchWorkItem { [weak process] in
            guard let process, process.isRunning else { return }
            timedOut.set()
            process.terminate()
            // Escalate if SIGTERM is ignored.
            DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)

        // Read to EOF before waiting, so a full pipe can't deadlock the child.
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        killer.cancel()

        if timedOut.isSet { throw CommandError.timedOut(timeout) }
        return CommandResult(status: process.terminationStatus, stdout: String(decoding: data, as: UTF8.self))
    }
}

private final class TimeoutFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func set() { lock.withLock { value = true } }
    var isSet: Bool { lock.withLock { value } }
}
