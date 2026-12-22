import Foundation

/// One part of the first-run setup, shown on the setup screen.
struct ToolStep: Identifiable, Equatable {
    enum State: Equatable {
        case waiting
        case downloading(received: Int64, total: Int64)
        case installing
        case done
        case failed(String)
    }
    let id: String
    let title: String
    let detail: String
    var state: State
}

/// Manages the helper tools ODM uses for web video:
///  • yt-dlp  – the video downloader (https://github.com/yt-dlp/yt-dlp)
///  • Deno    – JavaScript runtime yt-dlp needs to solve YouTube's player challenges
///  • ffmpeg  – merges separate HD video and audio streams into one MP4
/// Missing tools are downloaded on first use into ~/Library/Application Support/ODM/bin,
/// and yt-dlp is refreshed every few days because YouTube changes often.
final class YtDlp: ObservableObject {
    static let shared = YtDlp()

    @Published private(set) var version: String?
    @Published private(set) var status: String?        // e.g. "Downloading ffmpeg…"
    @Published private(set) var lastError: String?
    @Published private(set) var toolsChanged = 0       // bumps after installs so Settings refreshes

    // First-run setup screen
    @Published private(set) var steps: [ToolStep] = [
        ToolStep(id: "engine", title: "Video downloader", detail: "Downloads videos from websites", state: .waiting),
        ToolStep(id: "youtube", title: "YouTube support", detail: "Needed to read YouTube videos", state: .waiting),
        ToolStep(id: "joiner", title: "HD video & audio joiner", detail: "Joins HD video and sound into one MP4", state: .waiting),
    ]
    @Published private(set) var setupComplete = false
    @Published private(set) var setupRunning = false
    @Published private(set) var setupError: String?

    var isInstalling: Bool { status != nil }

    private let workQueue = DispatchQueue(label: "odm.tools")
    private let ytdlpURL = URL(string: "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos")!
    /// "onedir" build: a launcher plus an _internal folder. Starts several seconds faster than the
    /// single-file build, which unpacks its whole Python runtime on every launch.
    private let ytdlpOnedirURL = URL(string: "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos.zip")!
    private static let maxAge: TimeInterval = 3 * 24 * 3600
    /// A 403 retry may refresh yt-dlp, but not more often than this.
    private static let minForcedUpdateAge: TimeInterval = 6 * 3600
    private static let onedirFailureKey = "ytdlpOnedirFailedAt"

    #if arch(arm64)
    private let denoURL = URL(string: "https://github.com/denoland/deno/releases/latest/download/deno-aarch64-apple-darwin.zip")!
    private let ffmpegURLs = [
        URL(string: "https://ffmpeg.martin-riedl.de/redirect/latest/macos/arm64/release/ffmpeg.zip")!,
        URL(string: "https://github.com/eugeneware/ffmpeg-static/releases/latest/download/ffmpeg-darwin-arm64.gz")!,
    ]
    #else
    private let denoURL = URL(string: "https://github.com/denoland/deno/releases/latest/download/deno-x86_64-apple-darwin.zip")!
    private let ffmpegURLs = [
        URL(string: "https://ffmpeg.martin-riedl.de/redirect/latest/macos/amd64/release/ffmpeg.zip")!,
        URL(string: "https://github.com/eugeneware/ffmpeg-static/releases/latest/download/ffmpeg-darwin-x64.gz")!,
    ]
    #endif

    private init() {
        setupComplete = allToolsPresent
        // Folders left by an earlier update (kept until now in case a download was still using them).
        let fm = FileManager.default
        if let names = try? fm.contentsOfDirectory(atPath: binDir.path) {
            for n in names where n.hasPrefix("yt-dlp-app.old") {
                try? fm.removeItem(at: binDir.appendingPathComponent(n))
            }
        }
    }

    // MARK: Locations

    var binDir: URL {
        let dir = FileUtil.appSupportDir.appendingPathComponent("bin", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var managedBinary: URL { binDir.appendingPathComponent("yt-dlp") }
    var onedirDir: URL { binDir.appendingPathComponent("yt-dlp-app", isDirectory: true) }
    var onedirBinary: URL { onedirDir.appendingPathComponent("yt-dlp_macos") }

    private func firstExecutable(_ paths: [String]) -> String? {
        paths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Our fast onedir copy first, then our single-file copy, then Homebrew / MacPorts.
    var binary: URL? {
        firstExecutable([onedirBinary.path, managedBinary.path,
                         "/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp", "/opt/local/bin/yt-dlp"])
            .map { URL(fileURLWithPath: $0) }
    }

    var denoPath: String? {
        firstExecutable([binDir.appendingPathComponent("deno").path, "/opt/homebrew/bin/deno",
                         "/usr/local/bin/deno", NSHomeDirectory() + "/.deno/bin/deno"])
    }

    var ffmpegPath: String? {
        firstExecutable([binDir.appendingPathComponent("ffmpeg").path, "/opt/homebrew/bin/ffmpeg",
                         "/usr/local/bin/ffmpeg", "/opt/local/bin/ffmpeg"])
    }

    /// PATH for yt-dlp: our tools first, so it finds Deno and ffmpeg.
    var searchPath: String {
        [binDir.path, "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
            .joined(separator: ":")
    }

    /// True when the video downloader, YouTube support and the HD joiner are all installed.
    var allToolsPresent: Bool { binary != nil && denoPath != nil && ffmpegPath != nil }

    /// First-run setup: installs every missing tool, reporting progress in `steps`.
    /// The main window stays on the setup screen until this succeeds.
    func runSetup() {
        guard !setupRunning else { return }
        if allToolsPresent {
            setupComplete = true
            return
        }
        setupRunning = true
        setupError = nil
        workQueue.async {
            _ = self.prepareSync(forceUpdate: false)
            let ok = self.allToolsPresent
            DispatchQueue.main.async {
                self.setStatus(nil)
                self.setupRunning = false
                self.toolsChanged += 1
                if ok {
                    self.setupComplete = true
                } else {
                    self.setupError = "Some parts could not be installed. Check your internet connection and try again."
                }
            }
        }
    }

    private func updateStep(_ id: String, _ state: ToolStep.State) {
        let apply = {
            if let i = self.steps.firstIndex(where: { $0.id == id }), self.steps[i].state != state {
                self.steps[i].state = state
            }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }

    /// Progress callback for `fetch` that feeds a setup step.
    private func progress(for id: String) -> (Int64, Int64) -> Void {
        return { [weak self] got, total in self?.updateStep(id, .downloading(received: got, total: total)) }
    }

    // MARK: Install / update

    /// Makes sure yt-dlp (required), Deno and ffmpeg (best effort) are present, then calls back on the
    /// main thread with yt-dlp's location. `forceUpdate` re-downloads yt-dlp even if it is recent.
    func prepare(forceUpdate: Bool = false, _ completion: @escaping (Result<URL, Error>) -> Void) {
        workQueue.async {
            let result = self.prepareSync(forceUpdate: forceUpdate)
            DispatchQueue.main.async {
                self.setStatus(nil)
                if case .failure(let e) = result { self.lastError = e.localizedDescription }
                self.toolsChanged += 1
                completion(result)
            }
        }
    }

    /// Settings → "Update": fetch the newest yt-dlp now.
    func install() {
        prepare(forceUpdate: true) { _ in }
    }

    private func prepareSync(forceUpdate: Bool) -> Result<URL, Error> {
        let fm = FileManager.default
        DispatchQueue.main.async { self.lastError = nil }

        // 1. yt-dlp (required). Prefer the faster onedir build; the single-file build stays as a fallback.
        var ytdlp = binary
        let hasOnedir = fm.isExecutableFile(atPath: onedirBinary.path)
        let hasSingle = fm.isExecutableFile(atPath: managedBinary.path)
        let current: URL? = hasOnedir ? onedirBinary : (hasSingle ? managedBinary : nil)
        let age = current
            .flatMap { (try? fm.attributesOfItem(atPath: $0.path)[.modificationDate]) as? Date }
            .map { Date().timeIntervalSince($0) } ?? .infinity
        let lastFailure = UserDefaults.standard.double(forKey: Self.onedirFailureKey)
        let onedirRecentlyFailed = Date().timeIntervalSince1970 - lastFailure < 24 * 3600
        let refreshDue = current != nil && (age > Self.maxAge || (forceUpdate && age > Self.minForcedUpdateAge))
        let migrate = !hasOnedir && !onedirRecentlyFailed

        if ytdlp == nil || refreshDue || migrate {
            setStatus("Preparing video tools…")
            updateStep("engine", .downloading(received: 0, total: 0))
            var installed = false
            if !onedirRecentlyFailed || hasOnedir {
                do {
                    try installOnedir()
                    ytdlp = onedirBinary
                    installed = true
                    UserDefaults.standard.removeObject(forKey: Self.onedirFailureKey)
                } catch {
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.onedirFailureKey)
                }
            }
            // Onedir didn't work: fall back to the single-file build, exactly as before.
            let singleNeeded = ytdlp == nil || (current == managedBinary && refreshDue)
            if !installed && singleNeeded {
                do {
                    let tmp = try fetch(ytdlpURL, progress: progress(for: "engine"))
                    updateStep("engine", .installing)
                    try installExecutable(from: tmp, to: managedBinary)
                    ytdlp = managedBinary
                } catch {
                    if ytdlp == nil {
                        updateStep("engine", .failed("Could not download. Check your internet connection."))
                        return .failure(DMError.message("Could not prepare video downloads (\(error.localizedDescription)). Check your internet connection."))
                    }
                    // Keep using the older copy if the update failed.
                }
            }
        }
        guard let ytdlpBinary = ytdlp else {
            updateStep("engine", .failed("Could not install. Check your internet connection."))
            return .failure(DMError.message("Video downloads are not available right now."))
        }
        updateStep("engine", .done)

        // 2. Deno (YouTube needs a JavaScript runtime)
        if denoPath == nil {
            setStatus("Preparing video tools…")
            updateStep("youtube", .downloading(received: 0, total: 0))
            if let zip = try? fetch(denoURL, progress: progress(for: "youtube")) {
                updateStep("youtube", .installing)
                if let file = try? unzipFind(zip, named: "deno") {
                    try? installExecutable(from: file, to: binDir.appendingPathComponent("deno"))
                }
            }
        }
        updateStep("youtube", denoPath != nil ? .done : .failed("Could not download. Check your internet connection."))

        // 3. ffmpeg (needed for HD)
        if ffmpegPath == nil {
            setStatus("Preparing video tools…")
            let target = binDir.appendingPathComponent("ffmpeg")
            for url in ffmpegURLs {
                updateStep("joiner", .downloading(received: 0, total: 0))
                guard let archive = try? fetch(url, progress: progress(for: "joiner")) else { continue }
                updateStep("joiner", .installing)
                let file: URL?
                if url.pathExtension == "gz" {
                    file = try? gunzip(archive)
                } else {
                    file = try? unzipFind(archive, named: "ffmpeg")
                }
                guard let f = file else { continue }
                try? installExecutable(from: f, to: target)
                if YtDlp.runQuick(target, ["-version"]) != nil { break }
                try? fm.removeItem(at: target)   // didn't run on this Mac; try the next source
            }
        }
        updateStep("joiner", ffmpegPath != nil ? .done : .failed("Could not download. Check your internet connection."))
        return .success(ytdlpBinary)
    }

    /// Downloads and checks the onedir yt-dlp, then swaps it in. Throws (and changes nothing) on any problem.
    private func installOnedir() throws {
        let fm = FileManager.default
        let zip = try fetch(ytdlpOnedirURL, progress: progress(for: "engine"))
        updateStep("engine", .installing)
        let work = fm.temporaryDirectory.appendingPathComponent("odm-ytdlp-" + UUID().uuidString, isDirectory: true)
        defer {
            try? fm.removeItem(at: zip)
            try? fm.removeItem(at: work)
        }
        try fm.createDirectory(at: work, withIntermediateDirectories: true)

        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", zip.path, work.path]
        try unzip.run()
        unzip.waitUntilExit()
        let exe = work.appendingPathComponent("yt-dlp_macos")
        guard unzip.terminationStatus == 0, fm.fileExists(atPath: exe.path),
              fm.fileExists(atPath: work.appendingPathComponent("_internal").path) else {
            throw DMError.message("Unexpected yt-dlp package")
        }
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: exe.path)
        _ = YtDlp.runQuick(URL(fileURLWithPath: "/usr/bin/xattr"), ["-cr", work.path])
        // First launch on a new Mac can be slow while macOS checks the files.
        guard YtDlp.runQuick(exe, ["--version"], timeout: 180) != nil else {
            throw DMError.message("yt-dlp package does not run on this Mac")
        }

        // Swap in. The previous copy is only renamed (a running download may still use it) and is
        // deleted the next time ODM starts.
        let dest = onedirDir
        var old: URL?
        if fm.fileExists(atPath: dest.path) {
            let o = binDir.appendingPathComponent("yt-dlp-app.old-\(Int(Date().timeIntervalSince1970))")
            try fm.moveItem(at: dest, to: o)
            old = o
        }
        do {
            try fm.moveItem(at: work, to: dest)
        } catch {
            if let o = old { try? fm.moveItem(at: o, to: dest) }
            throw error
        }
        try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: onedirBinary.path)
    }

    /// yt-dlp arguments that pass the user's browser sign-in, when that setting is on.
    static func cookieArgs(for pageURL: String) -> [String] {
        guard Prefs.useBrowserCookies else { return [] }
        if let file = CookieStore.file(for: pageURL) {
            return ["--cookies", file.path]
        }
        // No sign-in from the extension for this site yet (e.g. a pasted TikTok link): download
        // without one. Reading Chrome's cookie database directly fails on most Macs, and public
        // videos don't need a sign-in anyway.
        return []
    }

    private func setStatus(_ s: String?) {
        if Thread.isMainThread { status = s } else { DispatchQueue.main.async { self.status = s } }
    }

    /// Blocking download (only called on workQueue). Returns a temp file we own.
    private func fetch(_ url: URL, progress: ((Int64, Int64) -> Void)? = nil) throws -> URL {
        final class Box {
            var result: Result<URL, Error> = .failure(DMError.message("Download did not start"))
            var lastReport = Date.distantPast
        }
        let sem = DispatchSemaphore(value: 0)
        let box = Box()
        let task = URLSession.shared.downloadTask(with: url) { tmp, response, error in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let tmp = tmp, code == 200 {
                let dst = FileManager.default.temporaryDirectory.appendingPathComponent("odm-" + UUID().uuidString)
                do {
                    try FileManager.default.moveItem(at: tmp, to: dst)
                    box.result = .success(dst)
                } catch {
                    box.result = .failure(error)
                }
            } else if let error = error {
                box.result = .failure(error)
            } else {
                box.result = .failure(DMError.message("HTTP \(code)"))
            }
            sem.signal()
        }
        // Report progress a few times a second (the setup screen shows it).
        var observation: NSKeyValueObservation?
        if let progress = progress {
            observation = task.progress.observe(\.fractionCompleted) { p, _ in
                let now = Date()
                guard now.timeIntervalSince(box.lastReport) > 0.2 else { return }
                box.lastReport = now
                progress(p.completedUnitCount, p.totalUnitCount)
            }
        }
        task.resume()
        sem.wait()
        observation?.invalidate()
        if let progress = progress, case .success = box.result {
            let total = max(task.countOfBytesExpectedToReceive, task.countOfBytesReceived)
            progress(task.countOfBytesReceived, total)
        }
        return try box.result.get()
    }

    private func installExecutable(from src: URL, to dst: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
        try fm.moveItem(at: src, to: dst)
        try fm.setAttributes([.posixPermissions: 0o755, .modificationDate: Date()], ofItemAtPath: dst.path)
        // Downloaded by us, but clear the quarantine flag just in case.
        _ = YtDlp.runQuick(URL(fileURLWithPath: "/usr/bin/xattr"), ["-d", "com.apple.quarantine", dst.path])
    }

    /// Unzips with ditto and returns the first file with the given name.
    private func unzipFind(_ zip: URL, named name: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("odm-unzip-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-x", "-k", zip.path, dir.path]
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw DMError.message("Could not unzip \(name)") }
        let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)
        while let u = e?.nextObject() as? URL {
            if u.lastPathComponent == name { return u }
        }
        throw DMError.message("\(name) not found in archive")
    }

    private func gunzip(_ gz: URL) throws -> URL {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("odm-gunzip-" + UUID().uuidString)
        FileManager.default.createFile(atPath: out.path, contents: nil)
        let handle = try FileHandle(forWritingTo: out)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/gunzip")
        p.arguments = ["-c", gz.path]
        p.standardOutput = handle
        try p.run()
        p.waitUntilExit()
        try handle.close()
        guard p.terminationStatus == 0 else { throw DMError.message("Could not unpack ffmpeg") }
        return out
    }

    func refreshVersion() {
        guard let b = binary else {
            version = nil
            return
        }
        DispatchQueue.global().async {
            let out = YtDlp.runQuick(b, ["--version"])
            DispatchQueue.main.async { self.version = out }
        }
    }

    /// Runs a short command and returns its trimmed stdout (nil if it fails).
    /// Gives up (and stops the program) after `timeout` seconds, so a stuck tool can't hang ODM.
    static func runQuick(_ exe: URL, _ args: [String], timeout: TimeInterval = 60) -> String? {
        final class Box { var data = Data() }
        let p = Process()
        p.executableURL = exe
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let box = Box()
        let finished = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            box.data = pipe.fileHandleForReading.readDataToEndOfFile()
            finished.signal()
        }
        if finished.wait(timeout: .now() + timeout) == .timedOut {
            p.terminate()
            return nil
        }
        p.waitUntilExit()
        let data = box.data
        guard p.terminationStatus == 0 else { return nil }
        let s = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return s ?? ""
    }

    /// Sites handled by yt-dlp automatically when a link is added.
    static func isVideoPage(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let hosts = ["youtube.com", "youtu.be", "youtube-nocookie.com", "vimeo.com", "dailymotion.com",
                     "facebook.com", "fb.watch", "instagram.com", "tiktok.com", "twitter.com", "x.com",
                     "twitch.tv", "soundcloud.com", "bilibili.com", "reddit.com"]
        guard hosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { return false }
        // A direct file link on those sites (e.g. an .mp4 on a CDN subdomain) is still a plain file.
        let ext = url.pathExtension.lowercased()
        return ext.isEmpty || ["html", "htm", "php"].contains(ext)
    }
}

// MARK: - Running one yt-dlp download

enum VideoEvent {
    case title(String)
    case progress(downloaded: Int64, total: Int64, speed: Double)
    case completed(URL)
    case failed(String)
    case stopped
}

/// Runs yt-dlp for one video and reports progress. Pausing stops the process; starting again
/// continues from yt-dlp's .part files.
final class VideoEngine {
    private let process = Process()
    private let outPipe = Pipe()
    private let errPipe = Pipe()
    private let queue = DispatchQueue(label: "odm.video")
    private let onEvent: (VideoEvent) -> Void

    private var outReader = LineReader()
    private var errReader = LineReader()
    private var userStopped = false
    private var finished = false
    private var filePath: String?
    private var lastError: String?
    private var lastProgress = Date.distantPast

    init(binary: URL, pageURL: String, directory: String, quality: String, connections: Int,
         ffmpeg: String?, searchPath: String, extraArgs: [String] = [], useCookies: Bool = true,
         infoJSON: URL? = nil,
         onEvent: @escaping (VideoEvent) -> Void) {
        self.onEvent = onEvent

        var args: [String] = [
            "--newline", "--progress", "--no-simulate",
            "--no-playlist", "--no-mtime", "--continue",
            "--concurrent-fragments", String(max(1, min(connections, 16))),
            "--progress-template",
            "download:TDM %(progress.downloaded_bytes)s %(progress.total_bytes)s %(progress.total_bytes_estimate)s %(progress.speed)s",
            "--print", "before_dl:TDMTITLE %(title)s",
            "--print", "after_move:TDMFILE %(filepath)s",
            "-o", (directory as NSString).appendingPathComponent("%(title).150B [%(id)s].%(ext)s"),
        ]
        // Save Bangla letters in their decomposed form from the start ("য়" as য + ়, "ো" as ে + া).
        // On exFAT/FAT drives macOS can't open a name with the other form, and Finder hides it.
        // ODM also renames the finished file to the fully decomposed form (FileUtil.normalizePath).
        for (from, to) in [("\u{09DF}", "\u{09AF}\u{09BC}"), ("\u{09DC}", "\u{09A1}\u{09BC}"),
                           ("\u{09DD}", "\u{09A2}\u{09BC}"), ("\u{09CB}", "\u{09C7}\u{09BE}"),
                           ("\u{09CC}", "\u{09C7}\u{09D7}")] {
            args += ["--replace-in-metadata", "title", from, to]
        }

        let height = Int(quality)
        if quality == "audio" {
            args += ["-f", "ba[ext=m4a]/ba/b"]
        } else if let ffmpeg = ffmpeg {
            args += ["--ffmpeg-location", ffmpeg, "--merge-output-format", "mp4"]
            if let h = height {
                // Prefer H.264 + AAC so the file plays in QuickTime / on every device.
                args += ["-f", "bv*[height<=\(h)]+ba/b[height<=\(h)]/bv*+ba/b", "-S", "res,vcodec:h264,acodec:m4a"]
            } else {
                args += ["-f", "bv*+ba/b", "-S", "res,vcodec:h264,acodec:m4a"]
            }
        } else {
            // No ffmpeg: only formats that already contain video + audio in one file.
            args += ["-f", height.map { "b[height<=\($0)]/b" } ?? "b"]
        }
        if useCookies { args += YtDlp.cookieArgs(for: pageURL) }
        args += extraArgs
        if let info = infoJSON {
            // Video info was already fetched in the background: skip the slow extraction step.
            args += ["--load-info-json", info.path]
        } else {
            args.append(pageURL)
        }

        process.executableURL = binary
        process.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = searchPath + ":" + (env["PATH"] ?? "")
        env["PYTHONUNBUFFERED"] = "1"
        env["PYTHONIOENCODING"] = "utf-8"
        process.environment = env
        process.standardOutput = outPipe
        process.standardError = errPipe
    }

    func start() {
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            self?.queue.async { self?.consume(d, stderr: false) }
        }
        errPipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            self?.queue.async { self?.consume(d, stderr: true) }
        }
        process.terminationHandler = { [weak self] p in
            // Give the pipes a moment to deliver their last lines.
            self?.queue.asyncAfter(deadline: .now() + 0.3) {
                self?.finish(status: p.terminationStatus)
            }
        }
        do {
            try process.run()
        } catch {
            queue.async {
                self.finished = true
                self.onEvent(.failed("Could not start the video download: \(error.localizedDescription)"))
            }
        }
    }

    func stop() {
        queue.async {
            self.userStopped = true
            if self.process.isRunning { self.process.terminate() }
        }
    }

    private func consume(_ data: Data, stderr: Bool) {
        let lines = stderr ? errReader.feed(data) : outReader.feed(data)
        for line in lines { handle(line) }
    }

    private func handle(_ line: String) {
        if line.hasPrefix("TDMTITLE ") {
            onEvent(.title(String(line.dropFirst(9))))
        } else if line.hasPrefix("TDMFILE ") {
            filePath = String(line.dropFirst(8))
        } else if line.hasPrefix("TDM ") {
            let parts = line.split(separator: " ").map(String.init)
            guard parts.count >= 5 else { return }
            let num: (String) -> Double? = { Double($0) }
            let downloaded = Int64(num(parts[1]) ?? 0)
            let total = Int64(num(parts[2]) ?? num(parts[3]) ?? -1)
            let speed = num(parts[4]) ?? 0
            let now = Date()
            guard now.timeIntervalSince(lastProgress) > 0.3 || (total > 0 && downloaded >= total) else { return }
            lastProgress = now
            onEvent(.progress(downloaded: downloaded, total: total, speed: speed))
        } else if let r = line.range(of: "ERROR: ") {
            var msg = String(line[r.upperBound...])
            // "[youtube] abc123: Sign in to confirm…" -> "Sign in to confirm…"
            if msg.hasPrefix("["), let close = msg.range(of: "]: ") ?? msg.range(of: ": ") {
                msg = String(msg[close.upperBound...])
            }
            lastError = msg
        }
    }

    private func finish(status: Int32) {
        guard !finished else { return }
        finished = true
        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil
        for line in outReader.flush() + errReader.flush() { handle(line) }

        if userStopped {
            onEvent(.stopped)
        } else if status == 0, let path = filePath {
            onEvent(.completed(URL(fileURLWithPath: FileUtil.normalizePath(path) ?? path)))
        } else if status == 0 {
            onEvent(.failed("The video download finished without a file. Try again."))
        } else {
            onEvent(.failed(lastError ?? "The video download stopped (error \(status)). Try again."))
        }
    }
}

/// Splits a byte stream into lines (handles \r progress updates too).
struct LineReader {
    private var buffer = Data()

    mutating func feed(_ data: Data) -> [String] {
        buffer.append(data)
        var lines: [String] = []
        while let idx = buffer.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
            let lineData = buffer.subdata(in: buffer.startIndex..<idx)
            buffer.removeSubrange(buffer.startIndex...idx)
            if let s = String(data: lineData, encoding: .utf8), !s.isEmpty { lines.append(s) }
        }
        return lines
    }

    mutating func flush() -> [String] {
        defer { buffer.removeAll() }
        guard let s = String(data: buffer, encoding: .utf8), !s.isEmpty else { return [] }
        return [s]
    }
}

// MARK: - Browser sign-in cookies for yt-dlp

/// A cookie as sent by the browser extension (chrome.cookies API shape).
struct BrowserCookie: Decodable {
    let domain: String
    let name: String
    let value: String
    let path: String?
    let secure: Bool?
    let httpOnly: Bool?
    let expirationDate: Double?
    let hostOnly: Bool?
}

/// Keeps the latest cookies the extension sent for each site (e.g. youtube.com) in a private
/// Netscape cookies.txt file, which yt-dlp reads with --cookies. Works with any Chrome profile and
/// needs no Keychain prompt.
enum CookieStore {
    static var dir: URL {
        let d = FileUtil.appSupportDir.appendingPathComponent("cookies", isDirectory: true)
        let fm = FileManager.default
        if !fm.fileExists(atPath: d.path) {
            try? fm.createDirectory(at: d, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        }
        return d
    }

    static func baseDomain(_ host: String) -> String {
        let h = host.lowercased()
        if h == "youtu.be" || h.hasSuffix(".youtu.be") { return "youtube.com" }
        let parts = h.split(separator: ".")
        return parts.suffix(2).joined(separator: ".")
    }

    private static func fileURL(for urlString: String) -> URL? {
        guard let host = URL(string: urlString)?.host else { return nil }
        let name = baseDomain(host).replacingOccurrences(of: "/", with: "_")
        return dir.appendingPathComponent(name + ".txt")
    }

    /// The saved cookies file for this page's site, if the extension has sent one.
    static func file(for urlString: String) -> URL? {
        guard let f = fileURL(for: urlString), FileManager.default.fileExists(atPath: f.path) else { return nil }
        return f
    }

    static func save(_ cookies: [BrowserCookie], for urlString: String) {
        guard !cookies.isEmpty, let f = fileURL(for: urlString) else { return }
        var text = "# Netscape HTTP Cookie File\n# Written by Namao from the browser extension\n\n"
        for c in cookies {
            let clean: (String) -> String = { $0.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: "") }
            let hostOnly = c.hostOnly ?? !c.domain.hasPrefix(".")
            var domain = c.domain
            if !hostOnly && !domain.hasPrefix(".") { domain = "." + domain }
            let prefix = (c.httpOnly ?? false) ? "#HttpOnly_" : ""
            let fields = [
                prefix + clean(domain),
                hostOnly ? "FALSE" : "TRUE",
                clean(c.path ?? "/"),
                (c.secure ?? false) ? "TRUE" : "FALSE",
                String(Int64(c.expirationDate ?? 0)),
                clean(c.name),
                clean(c.value),
            ]
            text += fields.joined(separator: "\t") + "\n"
        }
        do {
            try text.write(to: f, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: f.path)
        } catch {
            NSLog("ODM: could not save cookies: \(error)")
        }
    }
}
