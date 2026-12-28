import AppKit
import NookKit

/// A new version installed over the running app (`brew upgrade --cask nook`) opens in its place: the app
/// notices its bundle now holds another version (watching the bundle, not polling), quits as ⌘Q does,
/// and leaves a helper that opens the new one once this process is gone.
/// Homebrew can't do it itself: cask install steps run sandboxed, with no Apple Events or `open`.
///
/// Runs only for a `.app` in /Applications without `-uitest*` args. For a manual check elsewhere,
/// launch with `NOOK_RELAUNCH_ANYWHERE=1` (e.g. `open --env NOOK_RELAUNCH_ANYWHERE=1 /tmp/x/Nook.app`).
@MainActor
final class Relaunch {
    static let shared = Relaunch()

    private var sources: [DispatchSourceFileSystemObject] = []
    /// Set while the quit for a new version runs: the exit then opens the new one.
    private var pending = false
    /// The last version acted on: if the quit is cancelled, it isn't tried again until another arrives.
    private var asked: String?
    private var checking = false

    func start() {
        let bundle = Bundle.main.bundleURL.resolvingSymlinksInPath()
        let args = ProcessInfo.processInfo.arguments
        let anywhere = ProcessInfo.processInfo.environment["NOOK_RELAUNCH_ANYWHERE"] == "1"
        guard bundle.pathExtension == "app",
              anywhere || bundle.path.hasPrefix("/Applications/"),
              !args.contains(where: { $0.hasPrefix("-uitest") }),
              let running = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        else { return }
        let plist = bundle.appendingPathComponent("Contents/Info.plist")
        // The bundle and the folder holding it: Homebrew 7 keeps the bundle and swaps its Contents (a
        // change in the bundle), a fresh install replaces the bundle (a change in the folder).
        watch(bundle, plist: plist, running: running)
        watch(bundle.deletingLastPathComponent(), plist: plist, running: running)
    }

    private func watch(_ dir: URL, plist: URL, running: String) {
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete, .link], queue: .main)
        // On the main queue: this closure is formed in a main-actor method, so Swift 6 checks it runs there and
        // traps on any other queue (every `brew upgrade` crashed the app instead of reopening it).
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if !source.data.isDisjoint(with: [.rename, .delete]) {
                    // The bundle itself was replaced: follow the new one at the same path.
                    source.cancel()
                    self.sources.removeAll { $0 === source }
                    self.watch(dir, plist: plist, running: running)
                }
                self.changed(plist: plist, running: running)
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        sources.append(source)
    }

    private func changed(plist: URL, running: String) {
        guard !checking, let version = BundleVersion.installedOther(at: plist, running: running), version != asked else { return }
        checking = true
        // Let the move settle before acting on it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            checking = false
            guard BundleVersion.installedOther(at: plist, running: running) == version, version != asked else { return }
            asked = version
            pending = true
            NSApp.terminate(nil)
            // `terminate` returns only when the quit was cancelled: a later ⌘Q shouldn't reopen the app.
            pending = false
        }
    }

    /// Termination is final: if it's for a new version, a helper opens it once this process is gone.
    func willTerminate() {
        guard pending else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        // `open` before this process is gone would only raise the dying app; give up waiting after 10s.
        // By path, not `-b`: Launch Services could pick another copy (an Xcode build) for the bundle id.
        p.arguments = ["-c", "i=0; while kill -0 \"$1\" 2>/dev/null && [ \"$i\" -lt 100 ]; do sleep 0.1; i=$((i+1)); done; exec /usr/bin/open \"$2\"",
                       "sh", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundleURL.path]
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }
}
