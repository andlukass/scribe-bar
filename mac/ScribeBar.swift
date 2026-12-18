import SwiftUI
import UniformTypeIdentifiers
import CryptoKit

let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser
let cache = URL(fileURLWithPath: ProcessInfo.processInfo.environment["XDG_CACHE_HOME"] ?? home.path + "/.cache")
    .appendingPathComponent("scribe-bar")


func serviceName(_ input: String) -> String? {
    guard let url = URL(string: input), ["http", "https"].contains(url.scheme?.lowercased()),
          url.user == nil, url.password == nil, [nil, 80, 443].contains(url.port),
          let host = url.host?.lowercased() else { return nil }
    for (domain, name) in [("youtube.com", "YouTube"), ("youtu.be", "YouTube"), ("tiktok.com", "TikTok")] {
        if host == domain || host.hasSuffix("." + domain) { return name }
    }
    return nil
}

struct CachedTranscript: Decodable {
    let text: String
}

struct Recent: Identifiable {
    let originalURL: String?
    let id: URL
    let name: String
    let service: String
    let date: Date
    var key: String { String(id.lastPathComponent.prefix(64)) }
    var title: String { (name as NSString).deletingPathExtension }
    var details: String { name.hasSuffix(".srt") ? service + " · Captions" : service }

    init?(_ file: URL) {
        let key = file.deletingPathExtension().lastPathComponent
        guard ["media", "transcript"].contains(file.pathExtension), key.count > 65,
              let info = try? file.resourceValues(forKeys: [.contentModificationDateKey]) else { return nil }
        let record = file.deletingPathExtension().appendingPathExtension("url")
        originalURL = try? String(contentsOf: record, encoding: .utf8)
        var rest = String(key.dropFirst(65))
        if rest.hasPrefix("result-@") { rest.removeFirst(7) }
        if rest.hasPrefix("cc-@") { rest.removeFirst(3) }
        if rest.hasPrefix("@"), let end = rest.dropFirst().firstIndex(of: "@") {
            service = originalURL.flatMap(serviceName) ?? String(rest[rest.index(after: rest.startIndex)..<end])
            name = String(rest[rest.index(after: end)...])
        } else {
            service = "Web"
            name = rest
        }
        id = file
        date = info.contentModificationDate ?? .distantPast
    }
}

@MainActor
final class Session: ObservableObject {
    let updates = Updates()
    @Published var input = "" { didSet { selected = nil; result = nil; error = nil; copied = false } }
    @Published var language = "pt"
    @Published var stage: String?
    @Published var error: String?
    @Published var result: String?
    @Published var origin = ""
    @Published var copied = false
    @Published var items: [Recent] = []
    var source: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }
    var process: Process?
    var cancelled = false

    func refresh() {
        let files = (try? fm.contentsOfDirectory(at: cache, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let entries = files.compactMap(Recent.init).sorted {
            if $0.id.pathExtension != $1.id.pathExtension { return $0.id.pathExtension == "transcript" }
            return $0.date > $1.date
        }
        var seen = Set<String>()
        items = entries.filter { seen.insert($0.originalURL ?? $0.key).inserted }.sorted { $0.date > $1.date }
    }

    func removeFromRecents(_ item: Recent) {
        guard stage == nil else { return }
        // Coordinate with the CLI while it publishes or evicts cache entries.
        let lock = open(cache.appendingPathComponent(".lock").path, O_WRONLY | O_CREAT | O_NOFOLLOW, 0o600)
        guard lock >= 0 else { error = "Could not access the cache."; return }
        defer { close(lock) }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else {
            error = "The cache is busy. Try again in a moment."
            return
        }
        defer { refresh() }
        do {
            let files = try fm.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil)
            // One row can represent several languages, each with a separate key.
            var keys: Set<String> = [item.key]
            if let url = item.originalURL {
                for file in files where file.pathExtension == "url" {
                    if (try? String(contentsOf: file, encoding: .utf8)) == url {
                        keys.insert(String(file.lastPathComponent.prefix(64)))
                    }
                }
            }
            for file in files where ["media", "transcript", "url"].contains(file.pathExtension) {
                let name = file.lastPathComponent
                guard name.dropFirst(64).first == "-", keys.contains(String(name.prefix(64))) else { continue }
                if unlink(file.path) != 0 && errno != ENOENT { throw CocoaError(.fileWriteUnknown) }
            }
            if let selected, keys.contains(selected.key) { input = "" }
            error = nil
        } catch {
            self.error = "Could not remove this video from Recents."
        }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .audio, .mpeg4Movie, .audiovisualContent, .data]
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let file = panel.url { input = file.path }
    }

    func copy(to pasteboard: NSPasteboard = .general) {
        guard let text = result else { return }
        pasteboard.clearContents()
        copied = pasteboard.setString(text, forType: .string)
    }

    func cancel() {
        guard let process, process.isRunning else { return }
        cancelled = true
        stage = "Cancelling…"
        let pid = process.processIdentifier
        if getpgid(pid) == pid { kill(-pid, SIGTERM) } else { process.terminate() }
    }

    var selected: Recent?

    func start(_ recent: Recent? = nil) {
        guard stage == nil else { return }
        if let recent { input = recent.originalURL ?? recent.name; selected = recent }
        guard !source.isEmpty else { return }
        result = nil
        error = nil
        copied = false
        cancelled = false
        if selected != nil || serviceName(source) != nil {
            let key = SHA256.hash(data: Data((source + "\n" + language).utf8))
                .map { String(format: "%02x", $0) }.joined()
            let preferred = (try? fm.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil))?
                .first { $0.pathExtension == "transcript" && $0.lastPathComponent.hasPrefix(key + "-result-") }
            let previous = selected?.id.pathExtension == "transcript" ? selected?.id : nil
            if let file = preferred ?? previous,
               let item = Recent(file), let data = try? Data(contentsOf: file),
               let saved = try? JSONDecoder().decode(CachedTranscript.self, from: data) {
                origin = item.service + (item.name.hasSuffix(".srt") ? " · Captions" : " · Whisper")
                result = saved.text.trimmingCharacters(in: .whitespacesAndNewlines)
                try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
                refresh()
                return
            }
        }
        stage = "Preparing…"
        Task { await run(selected) }
    }

    private func run(_ recent: Recent?) async {
        let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let job = temp.appendingPathComponent("output")
        defer {
            process = nil
            stage = nil
            try? fm.removeItem(at: temp)
            refresh()
        }
        do {
            var target = source
            let platform = recent?.service ?? serviceName(target)
            var captions = (recent?.name ?? target).hasSuffix(".srt")
            if let recent, recent.originalURL == nil {
                try fm.createDirectory(at: temp, withIntermediateDirectories: true)
                let media = temp.appendingPathComponent(recent.name)
                do {
                    try fm.linkItem(at: recent.id, to: media)
                } catch {
                    try await Task.detached { try FileManager.default.copyItem(at: recent.id, to: media) }.value
                }
                try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: recent.id.path)
                target = media.path
            } else if !target.hasPrefix("/") {
                guard platform != nil else {
                    error = "Unsupported URL. Only YouTube and TikTok are supported for now."
                    return
                }
            }
            let task = Process()
            process = task
            task.executableURL = URL(fileURLWithPath: "/bin/bash")
            let resources = Bundle.main.resourceURL!
            task.arguments = [resources.appendingPathComponent("scribe-bar").path, "-o", job.path, "-l", language, "--", target]
            var env = ProcessInfo.processInfo.environment
            env["SCRIBE_BAR_HISTORY_KEY"] = recent?.originalURL == nil ? recent?.key : nil
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
            env["PYTHONDONTWRITEBYTECODE"] = "1"
            if !fm.fileExists(atPath: resources.appendingPathComponent("runtime").path) {
                let project = Bundle.main.bundleURL.deletingLastPathComponent()
                let local = project.appendingPathComponent(".deps/whisper")
                let configured = try? String(contentsOf: resources.appendingPathComponent("whisper-root"), encoding: .utf8)
                let root = env["WHISPER_ROOT"] ?? configured
                    ?? (fm.fileExists(atPath: local.path) ? local.path : project.deletingLastPathComponent().appendingPathComponent("whisper").path)
                env["WHISPER_CPP_BIN"] = env["WHISPER_CPP_BIN"] ?? root + "/whisper.cpp/build/bin/whisper-cli"
                env["WHISPER_MODEL"] = env["WHISPER_MODEL"] ?? root + "/models/ggml-small-q8_0.bin"
            }
            task.environment = env
            task.standardOutput = FileHandle.nullDevice
            let pipe = Pipe()
            task.standardError = pipe
            try task.run()
            var message = "Could not transcribe this video."
            for try await line in pipe.fileHandleForReading.bytes.lines {
                if cancelled { continue }
                if line.hasPrefix("Using captions") { captions = true }
                if line.hasPrefix("scribe-bar: ") { message = String(line.dropFirst("scribe-bar: ".count)) }
                for prefix in ["Checking captions", "Using captions", "Downloading media",
                               "Using cached media", "Extracting audio", "Transcribing locally"] where line.hasPrefix(prefix) {
                    stage = prefix + "…"
                }
            }
            task.waitUntilExit()
            guard !cancelled else { return }
            guard task.terminationStatus == 0,
                  let file = try fm.contentsOfDirectory(at: job, includingPropertiesForKeys: nil).first(where: { $0.pathExtension == "txt" })
            else { error = message; return }
            let text = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { error = "No speech found."; return }
            origin = [platform, captions ? "Captions" : "Whisper"].compactMap { $0 }.joined(separator: " · ")
            result = text
        } catch { self.error = error.localizedDescription }
    }
}

#if !arch(x86_64)
@main
struct ScribeBar: App {
    @NSApplicationDelegateAdaptor(MenuDelegate.self) private var delegate
    var body: some Scene {
        MenuBarExtra("Scribe Bar", systemImage: Panel.symbolName) {
            Panel(model: delegate.session)
        }.menuBarExtraStyle(.window)
    }
}
#endif
