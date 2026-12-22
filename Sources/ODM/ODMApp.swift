import SwiftUI
import AppKit
import UserNotifications

@main
struct ODMApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Window("Namao", id: "main") {
            RootView()
                .environmentObject(DownloadManager.shared)
                .frame(minWidth: 860, minHeight: 480)
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Namao") { Author.showAboutPanel() }
                Button("Check for Updates…") { Updater.shared.check(userInitiated: true) }
                Button("Join Telegram Channel…") { Telegram.open() }
            }
            CommandGroup(replacing: .newItem) {
                Button("Add Download…") {
                    NotificationCenter.default.post(name: .showAddDownload, object: nil)
                }
                .keyboardShortcut("n")
                Button("Paste and Download") { DownloadManager.shared.pasteAndDownload() }
                    .keyboardShortcut("v", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .help) {
                Button("Namao Telegram Channel") { Telegram.open() }
                Button("Report a Problem on GitHub") { NSWorkspace.shared.open(URL(string: "https://github.com/niruvai/namao/issues")!) }
            }
            CommandMenu("Downloads") {
                Button("Resume All") { DownloadManager.shared.resumeAll() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Button("Pause All") { DownloadManager.shared.pauseAll() }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                Divider()
                Button("Clear Completed") { DownloadManager.shared.clearCompleted() }
            }
        }

        Settings {
            SettingsView()
                .environmentObject(DownloadManager.shared)
        }

        MenuBarExtra("Namao", systemImage: "arrow.down.circle") {
            MenuBarView()
                .environmentObject(DownloadManager.shared)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var server: LocalServer?

    /// Renames ".../ODM.app" to ".../Namao.app" and relaunches. Returns true when the app is quitting.
    static func renameBundleIfNeeded() -> Bool {
        let fm = FileManager.default
        let current = Bundle.main.bundleURL
        guard current.lastPathComponent == "ODM.app",
              !current.path.contains("/AppTranslocation/") else { return false }
        let dir = current.deletingLastPathComponent()
        let target = dir.appendingPathComponent("Namao.app", isDirectory: true)
        guard !fm.fileExists(atPath: target.path), fm.isWritableFile(atPath: dir.path) else { return false }
        do {
            try fm.moveItem(at: current, to: target)
        } catch {
            return false   // keep running as ODM.app; nothing is lost
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open \"\(target.path)\""]
        try? p.run()
        DownloadManager.shared.save()
        NSApplication.shared.terminate(nil)
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The app was renamed from ODM to Namao. An older ODM installs its updates as ODM.app, so on
        // the first launch rename the bundle to Namao.app and reopen it from there.
        if Self.renameBundleIfNeeded() { return }
        NSApplication.shared.setActivationPolicy(.regular)
        _ = DownloadManager.shared

        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().delegate = self
        }

        // Browser extension bridge on 127.0.0.1:9614
        let server = LocalServer(
            onAdd: { request in DownloadManager.shared.addFromBrowser(request) },
            onVideo: { request in DownloadManager.shared.addVideoFromBrowser(request) },
            onPrefetch: { request in DownloadManager.shared.prefetchFromBrowser(request) }
        )
        server.start()
        self.server = server

        // Updates from GitHub Releases, and keep the unpacked Chrome extension in sync with this build
        Updater.shared.start()
        DownloadManager.shared.syncChromeExtension()

        // odm://add?url=…&filename=…  (for bookmarklets / other apps)
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleGetURL(_:withReply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    @objc func handleGetURL(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let comps = URLComponents(string: s),
              let link = comps.queryItems?.first(where: { $0.name == "url" })?.value else { return }
        let name = comps.queryItems?.first(where: { $0.name == "filename" })?.value
        DownloadManager.shared.add(urlString: link, fileName: name)
    }

    // Keep running in the menu bar when the window is closed, like IDM in the tray.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        DownloadManager.shared.save()
    }

    // Show "Download complete" banners even while the app is in front.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
