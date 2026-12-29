import AppKit

/// Only packaged by Tools/test.sh. A background-only recipient with no registered URL scheme.
@MainActor
final class Receiver: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        let receipt = Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "receipt.txt")
        guard let url = urls.first, url.scheme == "fnswitch-test", url.host == "threads" else { exit(2) }
        do {
            try url.absoluteString.write(to: receipt, atomically: true, encoding: .utf8)
            exit(0)
        } catch { exit(3) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { exit(4) }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let receiver = Receiver()
app.delegate = receiver
app.run()
