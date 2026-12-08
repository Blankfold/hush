import Testing
@testable import PortlyCore

@Suite("LsofParser – listening sockets")
struct LsofParserListeningTests {

    @Test("Real output: merges duplicate IPv4/IPv6 *:port sockets")
    func realOutput() {
        let ports = LsofParser.parseListening(LsofFixtures.realListening)
        #expect(ports.map(\.port) == [5000, 7000, 13469, 50117])
        #expect(ports.map(\.pid) == [646, 646, 57107, 683])

        let controlCenter = ports.first { $0.port == 7000 }
        #expect(controlCenter?.processName == "ControlCenter")
        #expect(controlCenter?.uid == 501)
        #expect(controlCenter?.user == "tim")
        #expect(controlCenter?.addresses == ["*"])
    }

    @Test("IPv6: brackets are kept in the address, port is parsed after the last colon")
    func ipv6() {
        let ports = LsofParser.parseListening(LsofFixtures.ipv6Mixed)
        #expect(ports.map(\.port) == [631, 5173, 5432, 6379])

        let vite = ports.first { $0.port == 5173 }
        #expect(vite?.pid == 4242)
        #expect(vite?.addresses == ["127.0.0.1", "[::1]"])
        #expect(vite?.isLoopbackOnly == true)

        let redis = ports.first { $0.port == 6379 }
        #expect(redis?.addresses == ["[::1]"])

        let cups = ports.first { $0.port == 631 }
        #expect(cups?.addresses == ["[fe80::1%lo0]"])
        #expect(cups?.user == "_mdnsresponder")
        #expect(cups?.uid == 65)
    }

    @Test("Multiple ports per PID become separate entries; same port across stacks merges")
    func multiplePorts() {
        let ports = LsofParser.parseListening(LsofFixtures.multiplePortsPerPID)
        #expect(ports.map(\.port) == [3000, 3001, 9229])
        #expect(Set(ports.map(\.pid)) == [5001])
        #expect(ports.allSatisfy { $0.processName == "next-server (v15.1.0)" })

        let main = ports.first { $0.port == 3000 }
        #expect(main?.addresses == ["*", "[::]"])
        #expect(main?.isLoopbackOnly == false)
        #expect(Set(ports.map(\.id)).count == 3)
    }

    @Test("Process names with spaces and lsof escapes")
    func oddNames() {
        let ports = LsofParser.parseListening(LsofFixtures.oddNames)
        #expect(ports.map(\.processName) == ["my weird\tapp", "OrbStack Helper", "Google Chrome Helper"])
        #expect(ports.map(\.port) == [4000, 8000, 9222])
    }

    @Test("Root processes and missing login names")
    func rootAndMissingLogin() {
        let ports = LsofParser.parseListening(LsofFixtures.rootAndMissingLogin)
        #expect(ports.count == 2)
        #expect(ports[0].uid == 0)
        #expect(ports[0].user == "root")
        #expect(ports[1].user == nil)
        #expect(ports[1].userLabel == "uid 502")
    }

    @Test("Empty, garbage and partial output never crash")
    func robustness() {
        #expect(LsofParser.parseListening("").isEmpty)
        #expect(LsofParser.parseListening("\n\n").isEmpty)
        #expect(LsofParser.parseListening("lsof: WARNING: can't stat() nfs file system").isEmpty)
        // n before any p: ignored
        #expect(LsofParser.parseListening("n*:3000\n").isEmpty)
        // Process set with no command still yields an entry with a fallback name.
        let noCommand = LsofParser.parseListening("p12\nu501\nf1\nn*:8080\n")
        #expect(noCommand.first?.processName == "pid 12")
        // Unknown fields (e.g. from extra -F letters) are skipped.
        let extra = LsofParser.parseListening("p12\ncnode\ng12\nR1\nu501\nf1\ntIPv4\nPTCP\nn*:8080\nTST=LISTEN\n")
        #expect(extra.first?.port == 8080)
        // CRLF line endings
        #expect(LsofParser.parseListening("p1\r\ncnode\r\nn*:80\r\n").first?.port == 80)
    }

    @Test("Socket names", arguments: [
        ("*:3000", "*", UInt16(3000)),
        ("127.0.0.1:5432", "127.0.0.1", 5432),
        ("[::1]:8080", "[::1]", 8080),
        ("[::]:22", "[::]", 22),
        ("[fe80::1%lo0]:631", "[fe80::1%lo0]", 631),
        ("localhost:4200 (LISTEN)", "localhost", 4200),
    ])
    func socketNames(name: String, address: String, port: UInt16) {
        let parsed = LsofParser.parseSocketName(name)
        #expect(parsed?.address == address)
        #expect(parsed?.port == port)
    }

    @Test("Rejects connections, wildcards and out-of-range ports", arguments: [
        "127.0.0.1:52000->127.0.0.1:5432", "*:*", "nonsense", ":80", "*:70000", "",
    ])
    func rejectedSocketNames(name: String) {
        #expect(LsofParser.parseSocketName(name) == nil)
    }
}

@Suite("LsofParser – working directory")
struct LsofParserCwdTests {
    @Test func cwd() {
        #expect(LsofParser.parseWorkingDirectory(LsofFixtures.cwd) == "/Users/tim/Developer/blankfold/portly")
    }

    @Test func cwdWithSpaces() {
        #expect(LsofParser.parseWorkingDirectory(LsofFixtures.cwdWithSpaces) == "/Users/tim/Projects/My Cool App")
    }

    @Test func emptyOrDenied() {
        #expect(LsofParser.parseWorkingDirectory("") == nil)
        #expect(LsofParser.parseWorkingDirectory("p1\nfcwd\n") == nil)
        // Other descriptors are ignored even if lsof returns them.
        #expect(LsofParser.parseWorkingDirectory("p1\nftxt\nn/usr/bin/foo\nfcwd\nn/tmp\n") == "/tmp")
    }
}

@Suite("ProcessKind")
struct ProcessKindTests {
    @Test("Dev servers", arguments: ["node", "bun", "deno", "python3.12", "Python", "ruby", "java", "go", "php", "vite", "next-server", "uvicorn", "puma"])
    func dev(name: String) {
        #expect(ProcessKind.classify(name) == .devServer)
    }

    @Test("Container backends", arguments: ["com.docker.backend", "Docker Desktop", "OrbStack Helper", "vpnkit-bridge", "limactl"])
    func containers(name: String) {
        #expect(ProcessKind.classify(name) == .containerBackend)
    }

    @Test("Everything else asks first", arguments: ["postgres", "ControlCenter", "rapportd", "nginx", "Google Chrome Helper", "launchd"])
    func other(name: String) {
        #expect(ProcessKind.classify(name) == .other)
    }

    @Test func commonPorts() {
        #expect(CommonPorts.isCommon(5173))
        #expect(!CommonPorts.isCommon(5174))
    }
}
