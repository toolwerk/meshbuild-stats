import Foundation

/// Ergebnis eines Aufrufs von `meshbuild`.
struct CLIResult: Sendable {
    var stdout: Data
    var stderr: Data
    var status: Int32
    var timedOut: Bool

    var succeeded: Bool { status == 0 && !timedOut }
}

/// Der einzige Ort, an dem die App Prozesse startet (SPEC §1 „Aufruf“): fester Pfad,
/// Argumente als Liste, keine Shell, Zeitgrenze je Aufruf.
struct MeshBuildCLI: Sendable {
    let executable: URL

    /// Feste Orte, kein Suchen im PATH der Anmeldeshell.
    static func candidates(home: URL) -> [URL] {
        [
            home.appending(path: ".cargo/bin/meshbuild"),
            URL(filePath: "/opt/homebrew/bin/meshbuild"),
            URL(filePath: "/usr/local/bin/meshbuild"),
        ]
    }

    static func locate(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> MeshBuildCLI? {
        candidates(home: home)
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
            .map(MeshBuildCLI.init(executable:))
    }

    static let defaultTimeout: TimeInterval = 20

    func run(_ arguments: [String], timeout: TimeInterval = defaultTimeout) async throws -> CLIResult {
        let executable = executable
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                do {
                    continuation.resume(returning: try Self.runBlocking(executable, arguments, timeout: timeout))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private final class Buffer: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        func append(_ value: Data) { lock.withLock { data.append(value) } }
        var value: Data { lock.withLock { data } }
    }

    private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var raised = false
        func raise() { lock.withLock { raised = true } }
        var isRaised: Bool { lock.withLock { raised } }
    }

    private static func runBlocking(_ executable: URL, _ arguments: [String], timeout: TimeInterval) throws -> CLIResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        // meshbuild startet meshbuildd aus seinem eigenen Ordner und braucht ssh.
        environment["PATH"] = executable.deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin"
        environment["NO_COLOR"] = "1"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()

        // Lesen über readabilityHandler: blockiert nichts, auch wenn ein Kindprozess die Pipe
        // erbt und nie schließt.
        let stdout = Buffer(), stderr = Buffer()
        let closed = DispatchSemaphore(value: 0)
        for (pipe, buffer) in [(out, stdout), (err, stderr)] {
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    handle.readabilityHandler = nil
                    closed.signal()
                } else {
                    buffer.append(data)
                }
            }
        }

        let timedOut = Flag()
        let killer = DispatchWorkItem {
            guard process.isRunning else { return }
            timedOut.raise()
            process.terminate()
            // Wer SIGTERM übergeht, bekommt nach 3 s SIGKILL; sonst hinge die Abfrage für immer.
            let pid = process.processIdentifier
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
                if process.isRunning { kill(pid, SIGKILL) }
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        process.waitUntilExit()
        killer.cancel()
        // Beide Enden abwarten, höchstens 2 s; danach beide Leser abmelden.
        let deadline = DispatchTime.now() + 2
        _ = closed.wait(timeout: deadline)
        _ = closed.wait(timeout: deadline)
        out.fileHandleForReading.readabilityHandler = nil
        err.fileHandleForReading.readabilityHandler = nil
        return CLIResult(stdout: stdout.value, stderr: stderr.value,
                         status: process.terminationStatus, timedOut: timedOut.isRaised)
    }
}
