#if os(macOS)
import Foundation

/// What one `/usr/bin/security` run printed.
struct SecurityOutput: Sendable {
    var exitCode: Int32
    var stdout: String
    var stderr: String = ""
}

/// Runs `security`; a fake in tests.
protocol SecurityRunner: Sendable {
    func run(_ arguments: [String], input: String?) throws -> SecurityOutput
}

struct SecurityTimeout: Error {}

/// Runs a command with a deadline. `security` has been seen to hang, so a stuck call becomes an error, never a stall.
struct ProcessRunner: SecurityRunner {
    var executable = "/usr/bin/security"
    var timeout: TimeInterval = 8

    func run(_ arguments: [String], input: String?) throws -> SecurityOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let out = Pipe(), err = Pipe(), inp = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = inp
        try process.run()
        if let input { inp.fileHandleForWriting.write(Data(input.utf8)) }
        try? inp.fileHandleForWriting.close()

        // Drain both pipes off this thread: a child that fills a pipe while we wait on exit deadlocks.
        nonisolated(unsafe) var outData = Data(), errData = Data()
        let group = DispatchGroup()
        DispatchQueue.global().async(group: group) { outData = out.fileHandleForReading.readDataToEndOfFile() }
        DispatchQueue.global().async(group: group) { errData = err.fileHandleForReading.readDataToEndOfFile() }
        if group.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            _ = group.wait(timeout: .now() + 1)
            throw SecurityTimeout()
        }
        process.waitUntilExit()
        return SecurityOutput(exitCode: process.terminationStatus, stdout: String(decoding: outData, as: UTF8.self),
                              stderr: String(decoding: errData, as: UTF8.self))
    }
}

/// Generic passwords through the Apple-signed `/usr/bin/security` instead of `SecItem`.
///
/// Nook has no team ID, so each build is a new code identity, and an item `SecItem` created trusts only the build
/// that made it: the first read after an upgrade asks for the login keychain password. Items `security` creates
/// trust `security`, whose identity never changes, so upgrades read them without a prompt.
///
/// Values are base64 (safe for `security -i`'s parser) and go in on stdin, never in argv where `ps` sees them.
/// Encoded values past `chunkLength` are split across `account:0…n` items behind a manifest in `account`.
public struct SecurityCLIStore: SecretStore {
    /// A new name: the `app.nook.sync` items `SecItem` made trust old builds only, and reading them would prompt.
    public static let defaultService = "app.nook.sync.v2"
    static let notFound: Int32 = 44
    static let chunkLength = 2_048
    static let maxChunks = 64
    static let manifestPrefix = "nook-chunks:"

    let service: String
    let runner: any SecurityRunner

    public init(service: String = defaultService) {
        // Tests use MemoryStore or a fake runner: a test must never reach the login keychain.
        let name = ProcessInfo.processInfo.processName
        precondition(!name.contains("swiftpm-testing-helper") && !name.hasSuffix("xctest") && NSClassFromString("XCTestCase") == nil,
                     "SecurityCLIStore in a test run; use MemoryStore")
        self.init(service: service, runner: ProcessRunner())
    }

    init(service: String, runner: any SecurityRunner) {
        self.service = service
        self.runner = runner
    }

    public func load(_ account: String) -> String? {
        try? read(account)
    }

    public func save(_ account: String, _ value: String?) {
        if let value, !value.isEmpty { try? write(account, value) } else { try? delete(account) }
    }

    func read(_ account: String) throws -> String? {
        guard let raw = try readRaw(account) else { return nil }
        guard let decoded = Self.decode(raw) else { return nil }
        guard decoded.hasPrefix(Self.manifestPrefix) else { return decoded }
        guard let count = Int(decoded.dropFirst(Self.manifestPrefix.count)), (1...Self.maxChunks).contains(count) else { return nil }
        var joined = ""
        for i in 0..<count {
            guard let chunk = try readRaw("\(account):\(i)") else { return nil }
            joined += chunk
        }
        return Self.decode(joined)
    }

    func write(_ account: String, _ value: String) throws {
        let encoded = Data(value.utf8).base64EncodedString()
        guard encoded.count > Self.chunkLength else {
            try writeRaw(account, encoded)
            deleteChunks(account, from: 0)
            return
        }
        let chunks = stride(from: 0, to: encoded.count, by: Self.chunkLength).map { offset in
            let start = encoded.index(encoded.startIndex, offsetBy: offset)
            return String(encoded[start..<(encoded.index(start, offsetBy: Self.chunkLength, limitedBy: encoded.endIndex) ?? encoded.endIndex)])
        }
        guard chunks.count <= Self.maxChunks else { throw SecurityFailure(operation: "write", exitCode: 0) }
        for (i, chunk) in chunks.enumerated() { try writeRaw("\(account):\(i)", chunk) }
        try writeRaw(account, Data("\(Self.manifestPrefix)\(chunks.count)".utf8).base64EncodedString())
        deleteChunks(account, from: chunks.count)
    }

    func delete(_ account: String) throws {
        let out = try runner.run(["delete-generic-password", "-s", service, "-a", account], input: nil)
        guard out.exitCode == 0 || out.exitCode == Self.notFound else { throw SecurityFailure(operation: "delete", exitCode: out.exitCode) }
        deleteChunks(account, from: 0)
    }

    private func readRaw(_ account: String) throws -> String? {
        let out = try runner.run(["find-generic-password", "-s", service, "-a", account, "-w"], input: nil)
        if out.exitCode == Self.notFound { return nil }
        guard out.exitCode == 0 else { throw SecurityFailure(operation: "read", exitCode: out.exitCode) }
        return out.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func writeRaw(_ account: String, _ base64: String) throws {
        // `-i` reads the command from stdin, which keeps the secret out of argv.
        let out = try runner.run(["-i"], input: "add-generic-password -U -s \(service) -a \(account) -w \(base64)\n")
        guard out.exitCode == 0 else { throw SecurityFailure(operation: "write", exitCode: out.exitCode) }
    }

    /// Removes leftover chunks from `first` on, stopping at the first one that isn't there.
    private func deleteChunks(_ account: String, from first: Int) {
        for i in first..<Self.maxChunks {
            guard (try? runner.run(["delete-generic-password", "-s", service, "-a", "\(account):\(i)"], input: nil))?.exitCode == 0 else { return }
        }
    }

    private static func decode(_ base64: String) -> String? {
        Data(base64Encoded: base64).flatMap { String(data: $0, encoding: .utf8) }
    }
}

struct SecurityFailure: Error {
    var operation: String
    var exitCode: Int32
}
#endif
