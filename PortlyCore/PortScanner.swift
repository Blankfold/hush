import Foundation

public protocol PortScanner: Sendable {
    /// All listening TCP ports, sorted by port.
    func scan() async throws -> [ListeningPort]
    /// The process's current working directory, if it can be read.
    func workingDirectory(of pid: Int32) async -> String?
}

/// `PortScanner` backed by `/usr/sbin/lsof`.
public actor LsofPortScanner: PortScanner {
    public static let lsofPath = "/usr/sbin/lsof"

    private let timeout: TimeInterval
    /// cwd per PID. `nil` values are cached too, so unreadable processes aren't re-queried.
    private var cwdCache: [Int32: String?] = [:]

    public init(timeout: TimeInterval = 5) {
        self.timeout = timeout
    }

    public func scan() async throws -> [ListeningPort] {
        // +c 0: full command names instead of lsof's 9-char default.
        let result = try await CommandRunner.run(
            Self.lsofPath,
            ["+c", "0", "-nP", "-iTCP", "-sTCP:LISTEN", "-F", "pcuLn"],
            timeout: timeout
        )
        // lsof exits 1 when nothing matches; that is an empty list, not an error.
        let ports = LsofParser.parseListening(result.stdout)

        // Drop cached cwds of processes that are gone (PIDs get reused).
        let live = Set(ports.map(\.pid))
        cwdCache = cwdCache.filter { live.contains($0.key) }
        return ports
    }

    public func workingDirectory(of pid: Int32) async -> String? {
        if let cached = cwdCache[pid] { return cached }
        let result = try? await CommandRunner.run(
            Self.lsofPath,
            ["-a", "-p", String(pid), "-d", "cwd", "-Fn"],
            timeout: timeout
        )
        let path = result.flatMap { LsofParser.parseWorkingDirectory($0.stdout) }
        cwdCache[pid] = .some(path)
        return path
    }
}
