import Foundation
import Synchronization

@testable import MediaMCPCore

final class FakeMediaStore: MediaStore, @unchecked Sendable {

    var resolutions: [String: String] = [:]
    var existing: Set<String> = []
    var rowCount = 3
    var fieldWidth = 5_000
    let callGate = Gate()
    let jobGate = Gate()
    var holdCalls = false
    var playing = ""
    var holdJobs = false
    var jobFailure: String?
    var failure: ToolError?
    var reading: FolderState = .reachable
    var creating: FolderState = .reachable

    private(set) var touched = 0
    private(set) var removed: [String] = []
    var lastAssetPath: ScopedPath?
    var lastMetadataRequest: (format: String?, trackID: Int?)?
    var lastImageRequest: ImageRequest?
    var lastImageTime: MediaTime?
    var lastImageBatch: (times: [MediaTime], format: String, folder: WriteScopedPath)?
    var lastExport: (output: WriteScopedPath, request: ExportRequest)?
    var lastComposition: CompositionRequest?
    var lastMovieUpdate: MovieUpdateRequest?
    var lastCaptions: CaptionWriteRequest?
    var lastConversion: AudioConversionRequest?
    var lastRender: AudioRenderRequest?
    var lastPlayback: PlaybackRequest?
    var lastControl: PlaybackControl?
    var lastCaptionRead: (trackID: Int, range: MediaTimeRange?)?
    var lastPresetRequest: (presetName: String?, outputFileType: String?)?

    private func enter() async throws {
        touched += 1
        if holdCalls { await callGate.wait() }
        if let failure { throw failure }
    }

    func canonicalise(_ path: String) throws -> CanonicalPath {
        let expanded = UserHome.expandingTilde(in: path)
        guard expanded.hasPrefix("/") else {
            throw ToolError.badArgument(name: "url", reason: "it is not absolute")
        }
        return CanonicalPath(path: resolutions[expanded] ?? (expanded as NSString).standardizingPath)
    }

    func probe(_ path: String) -> FolderState { reading }
    func probeCreation(_ path: String) -> FolderState { creating }
    func itemExists(_ path: String) -> Bool { existing.contains(path) }
    func removeFile(_ path: String) { removed.append(path) }

    func status() async -> Value { .object(["audiovisualContentTypes": .array([.string("public.mpeg-4")])]) }

    private var wide: String { String(repeating: "w", count: fieldWidth) }

    func getAsset(_ path: ScopedPath) async throws -> AssetListing {
        try await enter()
        lastAssetPath = path
        return AssetListing(
            asset: .object(["url": .string(path.path), "isExportable": .bool(true)]),
            tracks: (0..<rowCount).map { .object(["trackID": .int($0 + 1), "mediaType": .string("vide"), "note": .string(wide)]) })
    }

    func listMetadata(_ path: ScopedPath, format: String?, trackID: Int?) async throws -> MetadataListing {
        try await enter()
        lastMetadataRequest = (format, trackID)
        return MetadataListing(
            availableFormats: ["com.apple.quicktime.mdta"],
            items: (0..<rowCount).map { .object(["identifier": .string("mdta/k\($0)"), "value": .string(wide)]) })
    }

    func listChapters(_ path: ScopedPath, locale: String?) async throws -> ChapterListing {
        try await enter()
        return ChapterListing(
            availableLocales: ["en"],
            chapters: (0..<rowCount).map { .object(["title": .string(wide), "timeRange": MediaTimeRange(start: MediaTime(value: Int64($0), timescale: 1), duration: MediaTime(value: 1, timescale: 1)).json]) })
    }

    func listMediaSelection(_ path: ScopedPath, mediaCharacteristic: String) async throws -> Value {
        try await enter()
        return .object([
            "mediaCharacteristic": .string(mediaCharacteristic),
            "options": .array((0..<rowCount).map { .object(["displayName": .string("Option \($0)")]) }),
        ])
    }

    func readCaptions(_ path: ScopedPath, trackID: Int, timeRange: MediaTimeRange?) async throws -> [Value] {
        try await enter()
        lastCaptionRead = (trackID, timeRange)
        return (0..<rowCount).map { .object(["text": .string(wide), "timeRange": MediaTimeRange(start: MediaTime(value: Int64($0), timescale: 1), duration: MediaTime(value: 1, timescale: 1)).json]) }
    }

    func generateImage(_ path: ScopedPath, time: MediaTime, request: ImageRequest) async throws -> GeneratedImage {
        try await enter()
        lastImageTime = time
        lastImageRequest = request
        return GeneratedImage(data: Data([1, 2, 3]), mimeType: "image/jpeg", width: 2, height: 1, actualTime: time)
    }

    func saveImages(
        _ path: ScopedPath, times: [MediaTime], request: ImageRequest, format: String,
        into folder: WriteScopedPath, deadline: Duration
    ) async throws -> ImageBatch {
        try await enter()
        lastImageBatch = (times, format, folder)
        lastImageRequest = request
        let done = times.prefix(rowCount)
        return ImageBatch(
            written: done.enumerated().map { .object(["path": .string("\(folder.path)/frame-\($0.offset + 1).\(format)")]) },
            failed: [], notAttempted: times.count - done.count)
    }

    func listExportPresets(_ path: ScopedPath, presetName: String?, outputFileType: String?) async throws -> ExportPresetListing {
        try await enter()
        lastPresetRequest = (presetName, outputFileType)
        return ExportPresetListing(
            presets: (0..<rowCount).map { .object(["presetName": .string("Preset\($0)"), "isCompatible": .bool(true)]) },
            detail: presetName.map { .object(["presetName": .string($0)]) })
    }

    private func job(_ output: WriteScopedPath) -> PreparedJob {
        let held = holdJobs
        let gate = jobGate
        let message = jobFailure
        return PreparedJob(output: output) { reporter in
            reporter.claimOutput()
            reporter.report(0.25)
            if held {
                await withTaskCancellationHandler { await gate.wait() } onCancel: { gate.release() }
                try Task.checkCancellation()
            }
            if let message { throw ToolError.storeFailure(message) }
            return .object(["outputURL": .string(output.path), "bytes": .int(10)])
        }
    }

    func prepareExport(_ path: ScopedPath, output: WriteScopedPath, request: ExportRequest) async throws -> PreparedJob {
        try await enter()
        lastExport = (output, request)
        return job(output)
    }

    func prepareCompositionExport(output: WriteScopedPath, request: CompositionRequest) async throws -> PreparedJob {
        try await enter()
        lastComposition = request
        return job(output)
    }

    func prepareMovieUpdate(_ path: ScopedPath, output: WriteScopedPath, request: MovieUpdateRequest) async throws -> PreparedJob {
        try await enter()
        lastMovieUpdate = request
        return job(output)
    }

    func writeCaptions(output: WriteScopedPath, request: CaptionWriteRequest) async throws -> Value {
        try await enter()
        lastCaptions = request
        return .object(["outputURL": .string(output.path), "captions": .int(request.captions.count)])
    }

    func prepareAudioConversion(_ path: ScopedPath, output: WriteScopedPath, request: AudioConversionRequest) async throws -> PreparedJob {
        try await enter()
        lastConversion = request
        return job(output)
    }

    func prepareAudioRender(_ path: ScopedPath, output: WriteScopedPath, request: AudioRenderRequest) async throws -> PreparedJob {
        try await enter()
        lastRender = request
        return job(output)
    }

    func playAudio(_ path: ScopedPath, request: PlaybackRequest) async throws -> Value {
        try await enter()
        lastPlayback = request
        playing = path.path
        return .object(["isPlaying": .bool(true), "url": .string(path.path)])
    }

    func controlPlayback(_ control: PlaybackControl) async throws -> Value {
        try await enter()
        lastControl = control
        return .object(["isPlaying": .bool(control.action == .play), "url": .string(playing)])
    }
}

func time(_ value: Int, _ timescale: Int = 1) -> Value {
    .object(["value": .int(value), "timescale": .int(timescale)])
}

func range(_ start: Int, _ duration: Int, _ timescale: Int = 1) -> Value {
    .object(["start": time(start, timescale), "duration": time(duration, timescale)])
}

final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if isOpen {
                lock.unlock()
                continuation.resume()
            } else {
                waiters.append(continuation)
                lock.unlock()
            }
        }
    }

    func release() {
        lock.lock()
        isOpen = true
        let pending = waiters
        waiters = []
        lock.unlock()
        for waiter in pending { waiter.resume() }
    }
}
