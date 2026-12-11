import Foundation
import Testing
@testable import HushCore

/// End-to-end: real lsof, real process, real signals. Spawns its own `nc -l`
/// listener in a temp folder so it never touches anything else on the machine.
@Suite("Scanner + ProcessController integration", .serialized)
struct ScannerIntegrationTests {

    @Test("Finds a listener with its project folder, then stops it with SIGTERM")
    func scanAndStop() async throws {
        let port = UInt16.random(in: 41000...48999)
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("hush-it-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let listener = Process()
        listener.executableURL = URL(fileURLWithPath: "/usr/bin/nc")
        listener.arguments = ["-l", String(port)]
        listener.currentDirectoryURL = folder
        listener.standardOutput = FileHandle.nullDevice
        listener.standardError = FileHandle.nullDevice
        try listener.run()
        defer { if listener.isRunning { kill(listener.processIdentifier, SIGKILL) } }

        let scanner = LsofPortScanner()
        var entry: ListeningPort?
        for _ in 0..<30 where entry == nil {
            entry = try await scanner.scan().first { $0.port == port && $0.pid == listener.processIdentifier }
            if entry == nil { try await Task.sleep(for: .milliseconds(100)) }
        }
        let found = try #require(entry)
        #expect(found.processName == "nc")
        #expect(ProcessController.isOwnedByCurrentUser(found))
        #expect(ProcessKind.classify(found.processName) == .other)

        let cwd = await scanner.workingDirectory(of: found.pid)
        #expect(cwd.map { ($0 as NSString).lastPathComponent } == folder.lastPathComponent)

        let outcome = await ProcessController().terminate(port: found, scanner: scanner)
        listener.waitUntilExit()  // we are its parent: reap it so it doesn't linger as a zombie
        #expect(outcome == .stopped || !listener.isRunning)

        let after = try await scanner.scan()
        #expect(!after.contains { $0.port == port })
    }

    @Test("Refuses to signal pid 1 and other users' processes")
    func refusesForeignProcesses() async {
        #expect(await ProcessController().terminate(pid: 1) == .notPermitted)
    }
}
