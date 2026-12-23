#if os(macOS)
import Foundation
import Testing
@testable import NookKit

/// A fake `security`: a dictionary of items, plus every call it saw. Never the real keychain.
final class FakeSecurity: SecurityRunner, @unchecked Sendable {
    private let lock = NSLock()
    var items: [String: String] = [:] // "service/account" -> stored password
    var calls: [(args: [String], input: String?)] = []

    func run(_ arguments: [String], input: String?) throws -> SecurityOutput {
        lock.withLock {
            calls.append((arguments, input))
            let words = arguments == ["-i"] ? (input ?? "").split(whereSeparator: \.isWhitespace).map(String.init) : arguments
            func flag(_ f: String) -> String { words[words.firstIndex(of: f)! + 1] }
            let key = "\(flag("-s"))/\(flag("-a"))"
            switch words[0] {
            case "find-generic-password":
                guard let v = items[key] else { return SecurityOutput(exitCode: 44, stdout: "") }
                return SecurityOutput(exitCode: 0, stdout: v + "\n")
            case "add-generic-password":
                items[key] = flag("-w")
                return SecurityOutput(exitCode: 0, stdout: "")
            case "delete-generic-password":
                return SecurityOutput(exitCode: items.removeValue(forKey: key) == nil ? 44 : 0, stdout: "")
            default:
                return SecurityOutput(exitCode: 1, stdout: "")
            }
        }
    }
}

@Suite struct SecurityCLIStoreTests {
    let fake = FakeSecurity()
    var store: SecurityCLIStore { SecurityCLIStore(service: "test.service", runner: fake) }

    @Test func roundTripsShortValues() {
        store.save("tokens", "héllo \"quoted\" -w $x")
        #expect(store.load("tokens") == "héllo \"quoted\" -w $x")
        #expect(fake.items.count == 1)
        #expect(Data(base64Encoded: fake.items["test.service/tokens"]!) != nil)
    }

    @Test func chunksLongValuesAndShrinksBack() {
        let long = String(repeating: "abcdefghij", count: 1_000) // 13,336 base64 chars: 7 chunks
        store.save("tokens", long)
        #expect(store.load("tokens") == long)
        #expect(fake.items.count == 8)
        #expect(fake.items.values.allSatisfy { $0.count <= SecurityCLIStore.chunkLength })

        store.save("tokens", "short")
        #expect(store.load("tokens") == "short")
        #expect(fake.items.keys.sorted() == ["test.service/tokens"])
    }

    @Test func missingItemIsNil() throws {
        #expect(store.load("nothing") == nil)
        try store.delete("nothing") // exit 44 is "not found", not a failure
    }

    @Test func savingNilDeletes() {
        store.save("tokens", "x")
        store.save("tokens", nil)
        #expect(store.load("tokens") == nil)
        #expect(fake.items.isEmpty)
    }

    @Test func secretNeverInArgv() {
        let secret = "s3cret-" + String(repeating: "z", count: 3_000)
        store.save("tokens", secret)
        let encoded = Data(secret.utf8).base64EncodedString()
        for call in fake.calls {
            let argv = call.args.joined(separator: " ")
            #expect(!argv.contains("s3cret"))
            #expect(!argv.contains(String(encoded.prefix(16))))
            #expect(!call.args.contains("-w") || call.args.contains("find-generic-password"))
        }
        #expect(fake.calls.contains { $0.args == ["-i"] && $0.input?.contains(String(encoded.prefix(16))) == true })
    }

    @Test func otherFailuresThrow() {
        struct Broken: SecurityRunner {
            func run(_ arguments: [String], input: String?) throws -> SecurityOutput { SecurityOutput(exitCode: 51, stdout: "") }
        }
        let store = SecurityCLIStore(service: "test.service", runner: Broken())
        #expect(throws: SecurityFailure.self) { try store.read("x") }
        #expect(throws: SecurityFailure.self) { try store.write("x", "y") }
        #expect(store.load("x") == nil)
    }

    @Test func hungProcessTimesOut() {
        // /bin/sleep stands in for a hung `security`; nothing here reaches the keychain.
        let runner = ProcessRunner(executable: "/bin/sleep", timeout: 0.3)
        let start = Date()
        #expect(throws: SecurityTimeout.self) { try runner.run(["5"], input: nil) }
        #expect(Date().timeIntervalSince(start) < 3)
    }

    @Test func processRunnerPassesStdin() throws {
        let out = try ProcessRunner(executable: "/bin/cat").run([], input: "piped")
        #expect(out.exitCode == 0 && out.stdout == "piped")
    }

    @Test func defaultServiceIsNew() {
        #expect(SecurityCLIStore.defaultService == "app.nook.sync.v2")
    }
}
#endif
