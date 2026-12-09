import Foundation

/// Parses `lsof -F` (field) output. Pure: no I/O, no global state.
///
/// Field output is one field per line, the first character naming the field:
/// `p` PID (starts a process set), `c` command, `u` uid, `L` login name,
/// `f` file descriptor (starts a file set), `n` file name (for sockets: `addr:port`).
/// Unknown fields are ignored, so extra flags passed to lsof don't break parsing.
public enum LsofParser {

    /// Parses output of `lsof -nP -iTCP -sTCP:LISTEN -F pcuLn`.
    /// Returns one entry per PID+port, sorted by port then PID.
    public static func parseListening(_ output: String) -> [ListeningPort] {
        struct Key: Hashable { let pid: Int32; let port: UInt16 }

        var merged: [Key: ListeningPort] = [:]
        var pid: Int32?
        var command = ""
        var uid: UInt32?
        var login: String?

        for rawLine in output.split(omittingEmptySubsequences: true, whereSeparator: \.isNewline) {
            guard let tag = rawLine.first else { continue }
            let value = String(rawLine.dropFirst())

            switch tag {
            case "p":
                // New process set: reset per-process state.
                pid = Int32(value)
                command = ""
                uid = nil
                login = nil
            case "c":
                command = unescape(value)
            case "u":
                uid = UInt32(value)
            case "L":
                login = value
            case "n":
                guard let pid, let (address, port) = parseSocketName(value) else { continue }
                let key = Key(pid: pid, port: port)
                if var existing = merged[key] {
                    if !existing.addresses.contains(address) {
                        existing.addresses.append(address)
                        existing.addresses.sort()
                    }
                    merged[key] = existing
                } else {
                    merged[key] = ListeningPort(
                        pid: pid,
                        port: port,
                        processName: command.isEmpty ? "pid \(pid)" : command,
                        uid: uid,
                        user: login,
                        addresses: [address]
                    )
                }
            default:
                continue
            }
        }

        return merged.values.sorted { ($0.port, $0.pid) < ($1.port, $1.pid) }
    }

    /// Parses output of `lsof -a -p <pid> -d cwd -Fn` and returns the working directory.
    public static func parseWorkingDirectory(_ output: String) -> String? {
        var inCwd = false
        var sawFD = false
        for rawLine in output.split(omittingEmptySubsequences: true, whereSeparator: \.isNewline) {
            guard let tag = rawLine.first else { continue }
            let value = rawLine.dropFirst()
            switch tag {
            case "f":
                sawFD = true
                inCwd = (value == "cwd")
            case "n" where inCwd || !sawFD:
                let path = unescape(String(value))
                if path.hasPrefix("/") { return path }
            default:
                continue
            }
        }
        return nil
    }

    /// Splits a socket name such as `*:3000`, `127.0.0.1:5432`, `[::1]:8080`
    /// or `[fe80::1%lo0]:631` into address and port. Rejects connected
    /// sockets (`a->b`) and non-numeric ports (`*:*`).
    public static func parseSocketName(_ name: String) -> (address: String, port: UInt16)? {
        guard !name.contains("->"), let colon = name.lastIndex(of: ":") else { return nil }
        let address = String(name[..<colon])
        let portText = name[name.index(after: colon)...]
        // lsof may append a state like " (LISTEN)" when -F is combined with other flags.
        let digits = portText.prefix { $0.isASCII && $0.isNumber }
        guard !address.isEmpty, !digits.isEmpty, let port = UInt16(digits) else { return nil }
        return (address, port)
    }

    /// lsof escapes unprintable bytes in names as `\xNN` (and `\n`, `\t`, `\\`, …).
    /// Decodes those back so names display as the process sees them.
    static func unescape(_ text: String) -> String {
        guard text.contains("\\") else { return text }
        var bytes: [UInt8] = []
        var utf8 = Array(text.utf8)[...]
        while let byte = utf8.popFirst() {
            guard byte == UInt8(ascii: "\\"), let next = utf8.first else {
                bytes.append(byte)
                continue
            }
            switch next {
            case UInt8(ascii: "x"):
                let hex = utf8.dropFirst().prefix(2)
                if hex.count == 2, let value = UInt8(String(decoding: hex, as: UTF8.self), radix: 16) {
                    bytes.append(value)
                    utf8 = utf8.dropFirst(3)
                } else {
                    bytes.append(byte)
                }
            case UInt8(ascii: "n"): bytes.append(0x0A); utf8 = utf8.dropFirst()
            case UInt8(ascii: "t"): bytes.append(0x09); utf8 = utf8.dropFirst()
            case UInt8(ascii: "r"): bytes.append(0x0D); utf8 = utf8.dropFirst()
            case UInt8(ascii: "\\"): bytes.append(byte); utf8 = utf8.dropFirst()
            default: bytes.append(byte)
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
