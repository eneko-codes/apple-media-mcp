import Foundation

public struct MetadataListing: Sendable {
    public let availableFormats: [String]
    public let items: [Value]

    public init(availableFormats: [String], items: [Value]) {
        self.availableFormats = availableFormats
        self.items = items
    }
}

public struct ChapterListing: Sendable {
    public let availableLocales: [String]
    public let chapters: [Value]

    public init(availableLocales: [String], chapters: [Value]) {
        self.availableLocales = availableLocales
        self.chapters = chapters
    }
}

public struct AssetListing: Sendable {
    public let asset: Value
    public let tracks: [Value]

    public init(asset: Value, tracks: [Value]) {
        self.asset = asset
        self.tracks = tracks
    }
}

public struct ExportPresetListing: Sendable {
    public let presets: [Value]
    public let detail: Value?

    public init(presets: [Value], detail: Value?) {
        self.presets = presets
        self.detail = detail
    }
}

public protocol MediaStore: Sendable {

    func canonicalise(_ path: String) throws -> CanonicalPath
    func probe(_ path: String) -> FolderState
    func probeCreation(_ path: String) -> FolderState
    func itemExists(_ path: String) -> Bool
    func removeFile(_ path: String)

    func status() async -> Value

    func getAsset(_ path: ScopedPath) async throws -> AssetListing
    func listMetadata(_ path: ScopedPath, format: String?, trackID: Int?) async throws
        -> MetadataListing
    func listChapters(_ path: ScopedPath, locale: String?) async throws -> ChapterListing
    func listMediaSelection(_ path: ScopedPath, mediaCharacteristic: String) async throws -> Value
    func readCaptions(_ path: ScopedPath, trackID: Int, timeRange: MediaTimeRange?) async throws
        -> [Value]

    func generateImage(_ path: ScopedPath, time: MediaTime, request: ImageRequest) async throws
        -> GeneratedImage
    func saveImages(
        _ path: ScopedPath, times: [MediaTime], request: ImageRequest, format: String,
        into folder: WriteScopedPath, deadline: Duration
    ) async throws -> ImageBatch

    func listExportPresets(_ path: ScopedPath, presetName: String?, outputFileType: String?)
        async throws -> ExportPresetListing
    func prepareExport(_ path: ScopedPath, output: WriteScopedPath, request: ExportRequest)
        async throws -> PreparedJob
    func prepareCompositionExport(output: WriteScopedPath, request: CompositionRequest)
        async throws -> PreparedJob
    func prepareMovieUpdate(_ path: ScopedPath, output: WriteScopedPath, request: MovieUpdateRequest)
        async throws -> PreparedJob
    func writeCaptions(output: WriteScopedPath, request: CaptionWriteRequest) async throws -> Value
    func prepareAudioConversion(
        _ path: ScopedPath, output: WriteScopedPath, request: AudioConversionRequest
    ) async throws -> PreparedJob
    func prepareAudioRender(
        _ path: ScopedPath, output: WriteScopedPath, request: AudioRenderRequest
    ) async throws -> PreparedJob

    func playAudio(_ path: ScopedPath, request: PlaybackRequest) async throws -> Value
    func controlPlayback(_ control: PlaybackControl) async throws -> Value
}
