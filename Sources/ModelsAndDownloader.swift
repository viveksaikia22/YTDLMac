import AppKit
import Foundation
import SwiftUI

enum DownloadKind: String, CaseIterable, Identifiable {
    case video = "Video"
    case audio = "Audio"
    var id: String { rawValue }
}

enum QualityPreset: String, CaseIterable, Identifiable {
    case best = "Best"
    case uhd8k = "UHD 8K"
    case hd4k = "HD 4K"
    case hq2k = "HQ 2K"
    case p1080 = "1080p"
    case p720 = "720p"
    var id: String { rawValue }

    var maxHeight: Int? {
        switch self {
        case .best: return nil
        case .uhd8k: return 4320
        case .hd4k: return 2160
        case .hq2k: return 1440
        case .p1080: return 1080
        case .p720: return 720
        }
    }
}

enum TargetPreset: String, CaseIterable, Identifiable {
    case macOS = "Mac OS"
    case fcpH264 = "FCP H.264"
    case fcpProRes = "FCP ProRes 422"
    case wav = "WAV"
    var id: String { rawValue }
}

enum SaveDestination: String, CaseIterable, Identifiable {
    case downloads = "Downloads"
    case ytDownloads = "YT Downloads"
    case custom = "Custom..."
    var id: String { rawValue }
}

enum DownloadJobStatus: String {
    case ready = "Ready"
    case queued = "Queued"
    case running = "Running"
    case completed = "Completed"
    case failed = "Failed"
    case cancelled = "Cancelled"
}

struct DownloadJob: Identifiable {
    let id = UUID()
    let url: String
    var title: String? = nil
    var kind: DownloadKind
    var quality: QualityPreset
    var target: TargetPreset
    var saveTo: SaveDestination
    var customFolderURL: URL?
    var status: DownloadJobStatus = .ready
    var progress: Double = 0
    var statusText: String = "Click Download to start"
    var outputURL: URL?
    var logOutput: String = ""
    var isCancelled: Bool = false

    var displayTitle: String {
        if let title, !title.isEmpty { return title }
        if let outputURL { return outputURL.deletingPathExtension().lastPathComponent }
        return url
    }
}

@MainActor
final class DownloaderViewModel: ObservableObject {
    @Published var urlText = ""
    @Published var autoDetectClipboard = true
    @Published var kind: DownloadKind = .video
    @Published var quality: QualityPreset = .best
    @Published var target: TargetPreset = .macOS
    @Published var saveTo: SaveDestination = .downloads
    @Published var customFolderURL: URL?
    @Published var items: [DownloadJob] = []
    @Published var lastOutputURL: URL?
    @Published var statusText = "Ready"

    private var lastPasteboardCount = NSPasteboard.general.changeCount
    private var workerTask: Task<Void, Never>?
    private var currentProcess: Process?
    private var activeJobID: UUID?

    private var brewBin: String {
        FileManager.default.fileExists(atPath: "/opt/homebrew/bin/yt-dlp")
            ? "/opt/homebrew/bin"
            : "/usr/local/bin"
    }

    func selectSaveDestination(_ dest: SaveDestination) {
        if dest == .custom {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.prompt = "Select Folder"
            if panel.runModal() == .OK, let picked = panel.url {
                customFolderURL = picked
                saveTo = .custom
                statusText = "Saving to \(picked.path)"
            }
            return
        }
        saveTo = dest
    }

    func pasteLinkFromClipboard(addToList: Bool = true) {
        let pb = NSPasteboard.general
        lastPasteboardCount = pb.changeCount
        guard let raw = pb.string(forType: .string),
              let url = YouTubeLinkDetector.extractYouTubeURL(from: raw) else {
            statusText = "No YouTube link found on clipboard"
            return
        }
        urlText = url.absoluteString
        if addToList {
            addLink(url: url.absoluteString, allowDuplicate: false)
        }
        statusText = "Pasted link — choose options and click Download"
    }

    func syncClipboardIfEnabled() {
        guard autoDetectClipboard else { return }
        let pb = NSPasteboard.general
        guard pb.changeCount != lastPasteboardCount else { return }
        lastPasteboardCount = pb.changeCount

        guard let raw = pb.string(forType: .string),
              let url = YouTubeLinkDetector.extractYouTubeURL(from: raw) else { return }

        urlText = url.absoluteString
        if !items.contains(where: { $0.url == url.absoluteString && $0.status != .completed && $0.status != .cancelled }) {
            addLink(url: url.absoluteString, allowDuplicate: false)
        }
        statusText = "Detected YouTube link — click Download when ready"
    }

    func addLink(url: String? = nil, allowDuplicate: Bool = false) {
        let raw = (url ?? urlText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        let normalized = YouTubeLinkDetector.extractYouTubeURL(from: raw)?.absoluteString ?? raw

        if !allowDuplicate,
           items.contains(where: { $0.url == normalized && $0.status != .completed && $0.status != .cancelled }) {
            statusText = "Link already in list"
            return
        }

        let job = DownloadJob(
            url: normalized,
            kind: kind,
            quality: quality,
            target: target,
            saveTo: saveTo,
            customFolderURL: customFolderURL
        )
        items.insert(job, at: 0)
        if url == nil { urlText = "" }
        fetchTitle(for: job.id, url: normalized)
    }

    func updateJob(_ id: UUID, mutate: (inout DownloadJob) -> Void) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        mutate(&items[idx])
    }

    func startDownload(for id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        guard items[idx].status != .running && items[idx].status != .queued else { return }

        items[idx].status = .queued
        items[idx].progress = 0
        items[idx].isCancelled = false
        items[idx].statusText = "Queued..."
        drainQueueIfNeeded()
    }

    func cancelJob(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        if items[idx].status == .queued {
            items[idx].status = .cancelled
            items[idx].statusText = "Cancelled"
            return
        }
        if items[idx].status == .running && activeJobID == id {
            items[idx].isCancelled = true
            items[idx].statusText = "Cancelling..."
            currentProcess?.terminate()
        }
    }

    func removeJob(id: UUID) {
        cancelJob(id: id)
        items.removeAll { $0.id == id }
    }

    func clearCompleted() {
        items.removeAll { $0.status == .completed || $0.status == .cancelled }
    }

    func reveal(_ url: URL) { OutputFileActions.revealInFinder(url) }
    func openInFCP(_ url: URL) {
        OutputFileActions.openInFinalCutPro(url) { [weak self] msg in self?.statusText = msg }
    }

    private func fetchTitle(for id: UUID, url: String) {
        let bin = brewBin
        Task {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "\(bin)/yt-dlp")
            proc.arguments = ["--no-playlist", "--no-warnings", "--skip-download", "--print", "%(title)s", url]

            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "\(bin):/usr/bin:/bin:/usr/sbin:/sbin"
            proc.environment = env

            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = Pipe()

            do {
                try proc.run()
                proc.waitUntilExit()
                guard proc.terminationStatus == 0 else { return }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let fetched = String(data: data, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard let fetched, !fetched.isEmpty else { return }

                await MainActor.run {
                    self.updateJob(id) { job in
                        if job.title == nil { job.title = fetched }
                    }
                }
            } catch {
                // Keep URL fallback if metadata lookup fails
            }
        }
    }

    private func outputFolder(for job: DownloadJob) -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch job.saveTo {
        case .downloads:
            return home.appendingPathComponent("Downloads", isDirectory: true)
        case .ytDownloads:
            return home.appendingPathComponent("Movies/YT Downloads", isDirectory: true)
        case .custom:
            return job.customFolderURL ?? home.appendingPathComponent("Downloads", isDirectory: true)
        }
    }

    private func drainQueueIfNeeded() {
        guard workerTask == nil else { return }
        workerTask = Task { [weak self] in
            defer {
                Task { @MainActor in
                    self?.workerTask = nil
                    self?.activeJobID = nil
                }
            }
            while let self, let nextIndex = self.items.firstIndex(where: { $0.status == .queued }) {
                let jobID = self.items[nextIndex].id
                self.activeJobID = jobID
                self.items[nextIndex].status = .running
                self.items[nextIndex].statusText = "Starting..."
                await self.runJob(jobID: jobID)
            }
            await MainActor.run { self?.statusText = "Idle" }
        }
    }

    private func runJob(jobID: UUID) async {
        guard let startIdx = items.firstIndex(where: { $0.id == jobID }) else { return }
        let job = items[startIdx]
        let fm = FileManager.default
        let baseDir = outputFolder(for: job)
        let stagingDir = fm.temporaryDirectory.appendingPathComponent("YTDLPStaging-\(jobID.uuidString)", isDirectory: true)

        try? fm.createDirectory(at: baseDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stagingDir) }

        let wantsProRes = (job.kind == .video && job.target == .fcpProRes)
        let wantsWAV = (job.kind == .audio || job.target == .wav)
        let targetDir = wantsProRes ? stagingDir : baseDir
        let template = targetDir.appendingPathComponent("%(title)s [%(id)s].%(ext)s").path

        var args = [
            "--newline", "--no-playlist", "--ffmpeg-location", brewBin,
            "--print", "after_move:filepath", "-o", template
        ]

        if wantsWAV {
            args += ["-x", "--audio-format", "wav", "--audio-quality", "0"]
        } else {
            let selector: String
            if let h = job.quality.maxHeight {
                selector = "bv*[height<=\(h)]+ba/b"
            } else {
                selector = "bv*+ba/b"
            }
            if job.target == .fcpH264 {
                args += ["-S", "vcodec:h264,acodec:aac", "-f", selector, "--merge-output-format", "mp4"]
            } else {
                args += ["-f", selector, "--merge-output-format", "mp4"]
            }
        }
        args.append(job.url)

        var capturedPath: String?
        let ytStatus = await runSubprocess(
            jobID: jobID, executable: "\(brewBin)/yt-dlp", arguments: args,
            progressScale: wantsProRes ? 0.45 : 1.0, progressOffset: 0.0,
            onLine: { line in
                if line.hasPrefix("/"), FileManager.default.fileExists(atPath: line) { capturedPath = line }
            }
        )

        if isJobCancelled(jobID) { updateJob(jobID) { $0.status = .cancelled; $0.statusText = "Cancelled" }; return }
        guard ytStatus == 0 else { updateJob(jobID) { $0.status = .failed; $0.statusText = "yt-dlp failed (\(ytStatus))" }; return }

        if wantsProRes {
            guard let sourcePath = capturedPath ?? (try? fm.contentsOfDirectory(at: stagingDir, includingPropertiesForKeys: nil))?
                .first(where: { ["mp4", "mkv", "webm", "mov"].contains($0.pathExtension.lowercased()) })?.path else {
                updateJob(jobID) { $0.status = .failed; $0.statusText = "Missing source for ProRes" }; return
            }
            let sourceURL = URL(fileURLWithPath: sourcePath)
            let outFile = baseDir.appendingPathComponent(sourceURL.deletingPathExtension().lastPathComponent).appendingPathExtension("mov")
            updateJob(jobID) { $0.statusText = "Transcoding to ProRes 422..." }
            let ffStatus = await runSubprocess(
                jobID: jobID, executable: "\(brewBin)/ffmpeg",
                arguments: ["-y", "-i", sourceURL.path, "-c:v", "prores_ks", "-profile:v", "2", "-vendor", "apl0", "-pix_fmt", "yuv422p10le", "-c:a", "pcm_s24le", "-ar", "48000", outFile.path],
                progressScale: 0.55, progressOffset: 0.45, onLine: { _ in }
            )
            if isJobCancelled(jobID) { updateJob(jobID) { $0.status = .cancelled; $0.statusText = "Cancelled" }; return }
            if ffStatus == 0 {
                updateJob(jobID) { $0.progress = 1.0; $0.status = .completed; $0.outputURL = outFile; $0.statusText = "Saved \(outFile.lastPathComponent)" }
                lastOutputURL = outFile
            } else {
                updateJob(jobID) { $0.status = .failed; $0.statusText = "ffmpeg failed (\(ffStatus))" }
            }
        } else {
            let finalURL = capturedPath.map { URL(fileURLWithPath: $0) }
            updateJob(jobID) { $0.progress = 1.0; $0.status = .completed; $0.outputURL = finalURL; $0.statusText = "Completed" }
            if let finalURL { lastOutputURL = finalURL }
        }
    }

    private func isJobCancelled(_ jobID: UUID) -> Bool { items.first(where: { $0.id == jobID })?.isCancelled ?? false }

    private func runSubprocess(
        jobID: UUID, executable: String, arguments: [String],
        progressScale: Double, progressOffset: Double, onLine: @escaping (String) -> Void
    ) async -> Int32 {
        await withCheckedContinuation { continuation in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: executable)
            proc.arguments = arguments
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "\(brewBin):/usr/bin:/bin:/usr/sbin:/sbin"
            proc.environment = env

            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
                Task { @MainActor in
                    guard let self else { return }
                    self.updateJob(jobID) { $0.logOutput += chunk }
                    for rawLine in chunk.split(whereSeparator: \.isNewline) {
                        let line = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
                        onLine(line)
                        if line.contains("[download]"),
                           let r = line.range(of: #"(\d+(?:\.\d+)?)%"#, options: .regularExpression),
                           let v = Double(line[r].dropLast()) {
                            self.updateJob(jobID) {
                                $0.progress = min(max(progressOffset + (min(max(v / 100.0, 0), 1) * progressScale), 0), 1)
                                $0.statusText = line
                            }
                        } else if line.contains("frame=") || line.contains("[ExtractAudio]") || line.contains("[Merger]") {
                            self.updateJob(jobID) { $0.statusText = line }
                        }
                    }
                }
            }
            proc.terminationHandler = { [weak self] finished in
                Task { @MainActor in
                    pipe.fileHandleForReading.readabilityHandler = nil
                    self?.currentProcess = nil
                    continuation.resume(returning: finished.terminationStatus)
                }
            }
            currentProcess = proc
            do { try proc.run() } catch {
                currentProcess = nil
                updateJob(jobID) { $0.logOutput += "\n\(error.localizedDescription)\n" }
                continuation.resume(returning: -1)
            }
        }
    }
}