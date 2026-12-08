import Foundation

/// One process listening on one TCP port. IPv4 and IPv6 sockets of the same
/// PID and port are merged into a single value; `addresses` keeps them all.
public struct ListeningPort: Identifiable, Hashable, Sendable {
    public var pid: Int32
    public var port: UInt16
    public var processName: String
    /// Numeric user ID of the process owner.
    public var uid: UInt32?
    /// Login name of the process owner, if lsof could resolve it.
    public var user: String?
    /// Bound addresses, e.g. `*`, `127.0.0.1`, `[::1]`. Sorted, unique.
    public var addresses: [String]

    public var id: String { "\(pid):\(port)" }

    public init(pid: Int32, port: UInt16, processName: String, uid: UInt32?, user: String?, addresses: [String]) {
        self.pid = pid
        self.port = port
        self.processName = processName
        self.uid = uid
        self.user = user
        self.addresses = addresses
    }

    /// True if the socket is reachable only from this machine.
    public var isLoopbackOnly: Bool {
        !addresses.isEmpty && addresses.allSatisfy { $0.hasPrefix("127.") || $0 == "[::1]" || $0 == "localhost" }
    }

    /// Display label for the owner, falling back to the numeric uid.
    public var userLabel: String {
        if let user, !user.isEmpty { return user }
        if let uid { return "uid \(uid)" }
        return "unknown"
    }
}

/// Ports commonly used by local development servers and databases.
public enum CommonPorts {
    public static let dev: Set<UInt16> = [3000, 3001, 4200, 5173, 5432, 6379, 8000, 8080, 8888, 27017]

    public static func isCommon(_ port: UInt16) -> Bool { dev.contains(port) }
}
