import Foundation

public struct MediaTools: ToolHandler {
    private let store: any MediaStore
    private let scope: PathScope
    private let format: Format
    private let timeout: Duration
    private let jobs: ExportJobs
    private let log: @Sendable (String) -> Void

    public init(
        store: any MediaStore, timeout: Duration = ToolCatalog.callTimeout, jobs: ExportJobs? = nil,
        log: (@Sendable (String) -> Void)? = nil
    ) {
        self.store = store
        self.format = Format()
        self.scope = PathScope(store: store)
        self.timeout = timeout
        self.jobs = jobs ?? ExportJobs(removePartialOutput: { [store] in store.removeFile($0) })
        self.log = log ?? { Diagnostics.write($0) }
    }

    public func handle(_ parameters: ToolCall) async -> ToolOutput {
        let started = ContinuousClock.now
        let objects = Self.files(in: parameters.arguments)
        let trail = FinderAlias.Trail()
        let outcome = await FinderAlias.$trail.withValue(trail) {
            await ToolStandard.$noticesAddedLater.withValue({ trail.notices }) {
                await Deadline.run(within: timeout) {
                    do {
                        return Result<ToolOutput, any Error>.success(try await run(parameters))
                    } catch {
                        return .failure(error)
                    }
                }
            }
        }
        switch outcome {
        case .success(var output)?:
            if !objects.isEmpty {
                output.objects = objects
                output.count = objects.count
            }
            return Self.saying(trail.notices, in: output)
        case .failure(let error)?:
            return Self.saying(
                trail.notices, in: failure(error, tool: parameters.name, since: started, objects: objects))
        case nil:
            let writes =
                ToolCatalog.all().first { $0.name == parameters.name }?.annotations.readOnlyHint != true
            let seconds = Int(timeout.components.seconds)
            let abandoned: ToolError =
                Self.playbackTools.contains(parameters.name)
                ? .timedOutPlayback(seconds: seconds) : .timedOut(seconds: seconds, writes: writes)
            return Self.saying(
                trail.notices, in: failure(abandoned, tool: parameters.name, since: started, objects: objects))
        }
    }

    private static func saying(_ notices: [String], in output: ToolOutput) -> ToolOutput {
        guard case .text(let text)? = output.content.first else { return output }
        var said = output
        said.content[0] = .text(ToolStandard.withNotices(notices, text))
        return said
    }

    static let playbackTools: Set<String> = [ToolCatalog.playAudioName, ToolCatalog.controlPlaybackName]

    static let pathArguments: Set<String> = ["url", "outputURL", "outputDirectory", "exportID"]

    static func files(in arguments: [String: Value]?, depth: Int = 0) -> [TouchedObject] {
        guard depth < 3 else { return [] }
        var found: [TouchedObject] = []
        for (name, value) in (arguments ?? [:]).sorted(by: { $0.key < $1.key }) {
            switch value {
            case .string(let text) where pathArguments.contains(name):
                let trimmed = PathScope.filePath(text.trimmingCharacters(in: .whitespacesAndNewlines))
                guard !trimmed.isEmpty else { continue }
                let path = URL(fileURLWithPath: UserHome.expandingTilde(in: trimmed)).standardizedFileURL.path
                found.append(TouchedObject(name: URL(fileURLWithPath: path).lastPathComponent, identifier: path))
            case .object:
                found += files(in: value.objectValue, depth: depth + 1)
            case .array(let items):
                for item in items { found += files(in: item.objectValue, depth: depth + 1) }
            default:
                continue
            }
        }
        var seen: Set<String> = []
        return found.filter { seen.insert($0.identifier ?? $0.name).inserted }
    }

    private func failure(
        _ error: any Error, tool: String, since started: ContinuousClock.Instant, objects: [TouchedObject]
    ) -> ToolOutput {
        Diagnostics.toolFailed(tool, error: error, since: started, to: log)
        let reported = error as? ToolError ?? ToolError.storeFailure(error.localizedDescription)
        return ToolOutput(failure: Diagnostics.kind(of: reported), text: reported.message, objects: objects)
    }

    private func text(_ string: String) -> ToolOutput {
        ToolOutput(text: string, objects: [])
    }

    private func run(_ parameters: ToolCall) async throws -> ToolOutput {
        guard ToolCatalog.all().contains(where: { $0.name == parameters.name }) else {
            throw ToolError.unknownTool(parameters.name)
        }
        let arguments = Arguments(parameters.arguments)
        try arguments.requireOnly(ToolCatalog.argumentNames(of: parameters.name))

        switch parameters.name {
        case ToolCatalog.statusName: return text(await status())
        case ToolCatalog.getAssetName: return text(try await getAsset(arguments))
        case ToolCatalog.listMetadataName: return text(try await listMetadata(arguments))
        case ToolCatalog.listChaptersName: return text(try await listChapters(arguments))
        case ToolCatalog.listMediaSelectionName: return text(try await listMediaSelection(arguments))
        case ToolCatalog.readCaptionsName: return text(try await readCaptions(arguments))
        case ToolCatalog.generateImageName: return try await generateImage(arguments)
        case ToolCatalog.saveImagesName: return text(try await saveImages(arguments))
        case ToolCatalog.listExportPresetsName: return text(try await listExportPresets(arguments))
        case ToolCatalog.exportAssetName: return text(try await exportAsset(arguments))
        case ToolCatalog.exportCompositionName: return text(try await exportComposition(arguments))
        case ToolCatalog.updateMovieName: return text(try await updateMovie(arguments))
        case ToolCatalog.writeCaptionsName: return text(try await writeCaptions(arguments))
        case ToolCatalog.convertAudioName: return text(try await convertAudio(arguments))
        case ToolCatalog.renderAudioName: return text(try await renderAudio(arguments))
        case ToolCatalog.getExportName: return text(try getExport(arguments))
        case ToolCatalog.cancelExportName: return text(try await cancelExport(arguments))
        case ToolCatalog.playAudioName: return try await playAudio(arguments)
        case ToolCatalog.controlPlaybackName: return try await controlPlayback(arguments)
        default: throw ToolError.unknownTool(parameters.name)
        }
    }

    private func status() async -> String {
        format.status(binaryPath: Self.binaryPath, facts: await store.status())
    }

    private func getAsset(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let page = try arguments.page(defaultLimit: ToolCatalog.defaultTrackLimit, limits: ToolCatalog.trackLimitRange)
        let listing = try await store.getAsset(path)
        return format.asset(listing, path: path.path, limit: page.limit, offset: page.offset, notices: arguments.notices)
    }

    private func listMetadata(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let formatName = try arguments.optionalString("format")
        let trackID = try arguments.optionalIdentifier("trackID", in: ToolCatalog.trackIDRange)
        let item = try arguments.item()
        let page = item == nil ? try arguments.page(defaultLimit: ToolCatalog.defaultMetadataLimit, limits: ToolCatalog.metadataLimitRange) : (limit: 1, offset: 0)
        let listing = try await store.listMetadata(path, format: formatName, trackID: trackID)
        if let item { return try readItem(listing.items, item, things: "metadata items", field: "value", arguments: arguments) }
        return format.metadata(listing, path: path.path, limit: page.limit, offset: page.offset, notices: arguments.notices)
    }

    private func readItem(
        _ rows: [Value], _ item: (position: Int, window: Arguments.Window), things: String, field: String,
        arguments: Arguments
    ) throws -> String {
        guard item.position <= rows.count else {
            throw ToolError.badArgument(name: "item", reason: "the listing holds \(rows.count) \(things)")
        }
        return Format.whole(
            rows[item.position - 1], field: field,
            heading: "item \(item.position) of \(rows.count) \(things):", window: item.window, notices: arguments.notices)
    }

    private func listChapters(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let locale = try arguments.optionalString("locale")
        let item = try arguments.item()
        let page = item == nil ? try arguments.page(defaultLimit: ToolCatalog.defaultChapterLimit, limits: ToolCatalog.chapterLimitRange) : (limit: 1, offset: 0)
        let listing = try await store.listChapters(path, locale: locale)
        if let item { return try readItem(listing.chapters, item, things: "chapters", field: "title", arguments: arguments) }
        return format.chapters(listing, path: path.path, limit: page.limit, offset: page.offset, notices: arguments.notices)
    }

    private func listMediaSelection(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let characteristic = try arguments.requiredChoice("mediaCharacteristic", from: ToolCatalog.mediaCharacteristics)
        let page = try arguments.page(defaultLimit: ToolCatalog.defaultMetadataLimit, limits: ToolCatalog.metadataLimitRange)
        let group = try await store.listMediaSelection(path, mediaCharacteristic: characteristic)
        return format.selection(group, limit: page.limit, offset: page.offset, notices: arguments.notices)
    }

    private func readCaptions(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let trackID = try arguments.requiredIdentifier("trackID", in: ToolCatalog.trackIDRange)
        let range = try arguments.optionalTimeRange("timeRange")
        let item = try arguments.item()
        let page = item == nil ? try arguments.page(defaultLimit: ToolCatalog.defaultCaptionLimit, limits: ToolCatalog.captionLimitRange) : (limit: 1, offset: 0)
        let rows = try await store.readCaptions(path, trackID: trackID, timeRange: range)
        if let item { return try readItem(rows, item, things: "captions", field: "text", arguments: arguments) }
        return format.captions(rows, path: path.path, limit: page.limit, offset: page.offset, notices: arguments.notices)
    }

    private func imageRequest(_ arguments: Arguments, writes: Bool) throws -> ImageRequest {
        let size = writes
            ? try arguments.optionalSize("maximumSize", in: ToolCatalog.imageSizeRange)
            : try arguments.clampedSize("maximumSize", in: ToolCatalog.imageSizeRange)
        return ImageRequest(
            maximumSize: size
                ?? MediaSize(width: ToolCatalog.defaultImageSide, height: ToolCatalog.defaultImageSide),
            appliesPreferredTrackTransform: try arguments.bool("appliesPreferredTrackTransform", default: true),
            apertureMode: try arguments.optionalChoice("apertureMode", from: ToolCatalog.apertureModes),
            requestedTimeToleranceBefore: try arguments.optionalTime("requestedTimeToleranceBefore"),
            requestedTimeToleranceAfter: try arguments.optionalTime("requestedTimeToleranceAfter"),
            dynamicRangePolicy: try arguments.optionalChoice("dynamicRangePolicy", from: ToolCatalog.dynamicRangePolicies))
    }

    private func generateImage(_ arguments: Arguments) async throws -> ToolOutput {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let time = try arguments.requiredTime("time")
        let request = try imageRequest(arguments, writes: false)
        let image = try await store.generateImage(path, time: time, request: request)
        let description =
            "Frame of \(path.path) at \(Format.compact(time.json)): \(image.width)×\(image.height) \(image.mimeType), "
            + "\(image.data.count) bytes. actualTime \(Format.compact(image.actualTime.json))."
        return ToolOutput(
            content: [.text(ToolStandard.withNotices(arguments.notices, description)), .image(data: image.data.base64EncodedString(), mimeType: image.mimeType)],
            objects: [])
    }

    private func saveImages(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let timeValues = try arguments.requiredArray("times", limit: ToolCatalog.imageBatchLimit)
        let times = try timeValues.enumerated().map { index, value -> MediaTime in
            guard case .object(let fields) = value else {
                throw ToolError.badArgument(name: "times[\(index)]", reason: "an object was expected")
            }
            return try Arguments(["time": .object(fields)], context: "times[\(index)]").requiredTime("time")
        }
        let folder = try scope.resolveForWrite(try arguments.requiredString("outputDirectory"), argument: "outputDirectory", isFolder: true)
        let imageFormat = try arguments.optionalChoice("format", from: ToolCatalog.imageFormats) ?? "png"
        let request = try imageRequest(arguments, writes: true)
        let batch = try await store.saveImages(
            path, times: times, request: request, format: imageFormat, into: folder,
            deadline: ToolCatalog.imageBatchTimeout)
        var notices = arguments.notices
        if batch.notAttempted > 0 {
            notices.append(Notice.partial(after: batch.written.count + batch.failed.count, things: "frames", narrowBy: "fewer times"))
        }
        let heading = "Wrote \(batch.written.count) of \(times.count) images into \(folder.path)."
        return ToolStandard.fitting(batch.written.count) { size in
            var lines = [heading, "written:"]
            lines += batch.written.prefix(size).map { "  " + Format.compact($0) }
            var held = notices
            if size < batch.written.count {
                held.append("Showing \(size) of \(batch.written.count) written files: the rest are in the folder as frame-NNNN files.")
            }
            if !batch.failed.isEmpty {
                lines.append("failed:")
                lines += batch.failed.map { "  " + Format.compact($0) }
            }
            return ToolStandard.withNotices(held, lines.joined(separator: "\n"))
        }
    }

    private func listExportPresets(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let presetName = try arguments.optionalString("presetName")
        let fileType = try arguments.optionalString("outputFileType")
        let page = try arguments.page(defaultLimit: ToolCatalog.defaultPresetLimit, limits: ToolCatalog.presetLimitRange)
        let listing = try await store.listExportPresets(path, presetName: presetName, outputFileType: fileType)
        return format.presets(listing, path: path.path, limit: page.limit, offset: page.offset, notices: arguments.notices)
    }

    private func exportRequest(_ arguments: Arguments, allowTimeRange: Bool) throws -> ExportRequest {
        let handling = try arguments.optionalChoice("audioTrackGroupHandling", from: ToolCatalog.audioTrackGroupHandlings)
        return ExportRequest(
            presetName: try arguments.requiredString("presetName"),
            outputFileType: try arguments.requiredString("outputFileType"),
            timeRange: allowTimeRange ? try arguments.optionalTimeRange("timeRange") : nil,
            metadata: try arguments.metadataInputs("metadata"),
            metadataItemFilterForSharing: try arguments.optionalChoice("metadataItemFilter", from: ["forSharing"]) != nil,
            fileLengthLimit: try arguments.optionalIdentifier("fileLengthLimit", in: 1...Int.max),
            shouldOptimizeForNetworkUse: try arguments.bool("shouldOptimizeForNetworkUse"),
            canPerformMultiplePassesOverSourceMediaData: try arguments.bool("canPerformMultiplePassesOverSourceMediaData"),
            audioTrackGroupHandling: handling)
    }

    private func start(_ tool: String, _ prepared: PreparedJob, notices: [String]) throws -> String {
        let id = try jobs.start(tool: tool, job: prepared)
        return format.started(tool: tool, id: id, output: prepared.output.path, notices: notices)
    }

    private func newOutput(_ arguments: Arguments, source: ScopedPath? = nil) throws -> WriteScopedPath {
        let output = try scope.resolveForWrite(try arguments.requiredString("outputURL"))
        try scope.requireNew(output)
        if let source, source.path.lowercased() == output.path.lowercased() {
            throw ToolError.outputExists(path: output.path)
        }
        return output
    }

    private func exportAsset(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let request = try exportRequest(arguments, allowTimeRange: true)
        let output = try newOutput(arguments, source: path)
        let prepared = try await store.prepareExport(path, output: output, request: request)
        return try start(ToolCatalog.exportAssetName, prepared, notices: arguments.notices)
    }

    private func exportComposition(_ arguments: Arguments) async throws -> String {
        let request = try compositionRequest(arguments)
        let output = try newOutput(arguments)
        let prepared = try await store.prepareCompositionExport(output: output, request: request)
        return try start(ToolCatalog.exportCompositionName, prepared, notices: arguments.notices)
    }

    func compositionRequest(_ arguments: Arguments) throws -> CompositionRequest {
        let export = try exportRequest(arguments, allowTimeRange: false)
        let segments = try arguments.objects("segments", limit: ToolCatalog.segmentLimit, required: true) ?? []
        let parsedSegments = try segments.map { segment -> CompositionSegment in
            try segment.requireOnly(["url", "timeRange", "at"])
            let parsed = CompositionSegment(
                path: try scope.resolve(try segment.requiredString("url")),
                timeRange: try segment.requiredTimeRange("timeRange"), at: try segment.requiredTime("at"))
            try Self.requireWithinComposition(parsed.at.rational + parsed.timeRange.duration.rational, name: "segments.at")
            return parsed
        }
        let scales = try (arguments.objects("scaleTimeRanges", limit: ToolCatalog.editLimit) ?? []).map { entry -> CompositionScale in
            try entry.requireOnly(["timeRange", "duration"])
            let scale = CompositionScale(timeRange: try entry.requiredTimeRange("timeRange"), duration: try entry.requiredTime("duration"))
            try Self.requireWithinComposition(scale.duration.rational, name: "scaleTimeRanges.duration")
            return scale
        }
        let parameters = try (arguments.objects("inputParameters", limit: ToolCatalog.editLimit) ?? []).map { entry -> AudioTrackParameters in
            try entry.requireOnly(["audioTrackIndex", "volumes", "volumeRamps", "audioTimePitchAlgorithm"])
            let volumes = try (entry.objects("volumes", limit: ToolCatalog.editLimit) ?? []).map { volume -> VolumeSetting in
                try volume.requireOnly(["at", "volume"])
                return VolumeSetting(at: try volume.requiredTime("at"), volume: try volume.requiredRefusedOutside("volume", in: 0...100))
            }
            let ramps = try (entry.objects("volumeRamps", limit: ToolCatalog.editLimit) ?? []).map { ramp -> VolumeRamp in
                try ramp.requireOnly(["fromStartVolume", "toEndVolume", "timeRange"])
                return VolumeRamp(
                    fromStartVolume: try ramp.requiredRefusedOutside("fromStartVolume", in: 0...100),
                    toEndVolume: try ramp.requiredRefusedOutside("toEndVolume", in: 0...100),
                    timeRange: try ramp.requiredTimeRange("timeRange"))
            }
            try Self.requireNonOverlapping(ramps)
            try Self.requireOutsideRamps(volumes: volumes, ramps: ramps)
            return AudioTrackParameters(
                audioTrackIndex: try entry.requiredIdentifier("audioTrackIndex", in: 0...1000), volumes: volumes, ramps: ramps,
                audioTimePitchAlgorithm: try entry.optionalChoice("audioTimePitchAlgorithm", from: ToolCatalog.audioTimePitchAlgorithms))
        }
        if !parameters.isEmpty, export.audioTrackGroupHandling == "preserveAlternateTracks" {
            throw ToolError.badArgument(
                name: "audioTrackGroupHandling", reason: "preserveAlternateTracks cannot be combined with inputParameters, because an audio mix and alternate track handling together raise an exception in AVFoundation")
        }
        let indexes = parameters.map(\.audioTrackIndex)
        guard Set(indexes).count == indexes.count else {
            throw ToolError.badArgument(name: "inputParameters", reason: "each audioTrackIndex may appear once")
        }
        let video = try arguments.optionalObject("videoComposition").map(videoRequest)
        return CompositionRequest(segments: parsedSegments, scales: scales, audioParameters: parameters, video: video, export: export)
    }

    static func requireWithinComposition(_ end: Rational, name: String) throws {
        guard end <= Rational(numerator: Int128(ToolCatalog.compositionSecondsLimit), denominator: 1) else {
            throw ToolError.badArgument(
                name: name, reason: "a composition may last at most \(ToolCatalog.compositionSecondsLimit) seconds")
        }
    }

    static func requireNonOverlapping(_ ramps: [VolumeRamp]) throws {
        let spans = ramps.map(\.timeRange).sorted { $0.start.rational < $1.start.rational }
        for (first, second) in zip(spans, spans.dropFirst()) where second.start.rational < first.end {
            throw ToolError.badArgument(name: "volumeRamps", reason: "ramps of one track may not overlap in time")
        }
    }

    static func requireOutsideRamps(volumes: [VolumeSetting], ramps: [VolumeRamp]) throws {
        for volume in volumes {
            for ramp in ramps where ramp.timeRange.start.rational < volume.at.rational && volume.at.rational < ramp.timeRange.end {
                throw ToolError.badArgument(
                    name: "volumes", reason: "a volume point may not fall strictly inside a volume ramp of the same track")
            }
        }
    }

    private func videoRequest(_ video: Arguments) throws -> VideoCompositionRequest {
        try video.requireOnly(["renderSize", "frameDuration", "colorPrimaries", "colorTransferFunction", "colorYCbCrMatrix", "layerInstructions"])
        let frameDuration = try video.requiredTime("frameDuration")
        guard Rational(numerator: Int128(frameDuration.value) * Int128(ToolCatalog.frameRateLimit), denominator: Int128(frameDuration.timescale)) >= Rational(numerator: 1, denominator: 1) else {
            throw ToolError.badArgument(
                name: "videoComposition.frameDuration", reason: "it must be at least 1/\(ToolCatalog.frameRateLimit) of a second")
        }
        let layers = try (video.objects("layerInstructions", limit: 16, required: true) ?? []).map { layer -> LayerInstruction in
            try layer.requireOnly(["videoTrackIndex", "cropRectangles", "transforms", "opacities"])
            return LayerInstruction(
                videoTrackIndex: try layer.requiredIdentifier("videoTrackIndex", in: 0...1000),
                crops: try (layer.objects("cropRectangles", limit: ToolCatalog.editLimit) ?? []).map {
                    try $0.requireOnly(["at", "rectangle"])
                    return CropSetting(at: try $0.requiredTime("at"), rectangle: try $0.requiredRectangle("rectangle"))
                },
                transforms: try (layer.objects("transforms", limit: ToolCatalog.editLimit) ?? []).map {
                    try $0.requireOnly(["at", "transform"])
                    return TransformSetting(at: try $0.requiredTime("at"), transform: try $0.requiredTransform("transform"))
                },
                opacities: try (layer.objects("opacities", limit: ToolCatalog.editLimit) ?? []).map {
                    try $0.requireOnly(["at", "opacity"])
                    return OpacitySetting(at: try $0.requiredTime("at"), opacity: try $0.requiredRefusedOutside("opacity", in: 0...1))
                })
        }
        let indexes = layers.map(\.videoTrackIndex)
        guard Set(indexes).count == indexes.count else {
            throw ToolError.badArgument(name: "layerInstructions", reason: "each videoTrackIndex may appear once")
        }
        return VideoCompositionRequest(
            renderSize: try video.requiredSize("renderSize", in: 1...16384), frameDuration: frameDuration,
            colorPrimaries: try video.optionalChoice("colorPrimaries", from: ToolCatalog.colorPrimaries),
            colorTransferFunction: try video.optionalChoice("colorTransferFunction", from: ToolCatalog.colorTransferFunctions),
            colorYCbCrMatrix: try video.optionalChoice("colorYCbCrMatrix", from: ToolCatalog.colorYCbCrMatrices),
            layerInstructions: layers)
    }

    private func updateMovie(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let metadata = try arguments.metadataInputs("metadata")
        let tracks = try (arguments.objects("tracks", limit: ToolCatalog.trackUpdateLimit) ?? []).map { entry -> MovieTrackUpdate in
            try entry.requireOnly(["trackID", "metadata", "preferredTransform", "isEnabled", "alternateGroupID", "extendedLanguageTag", "associations"])
            let associations = try (entry.objects("associations", limit: 16) ?? []).map { association -> TrackAssociationInput in
                try association.requireOnly(["toTrackID", "type"])
                return TrackAssociationInput(
                    toTrackID: try association.requiredIdentifier("toTrackID", in: 1...ToolCatalog.trackIDRange.upperBound),
                    type: try association.requiredChoice("type", from: ToolCatalog.trackAssociationTypes))
            }
            return MovieTrackUpdate(
                trackID: try entry.requiredIdentifier("trackID", in: 1...ToolCatalog.trackIDRange.upperBound),
                metadata: try entry.metadataInputs("metadata"),
                preferredTransform: try entry.optionalTransform("preferredTransform"),
                isEnabled: try entry.optionalBool("isEnabled"),
                alternateGroupID: try entry.optionalIdentifier("alternateGroupID", in: 0...65535),
                extendedLanguageTag: try entry.optionalString("extendedLanguageTag"), associations: associations)
        }
        let identifiers = tracks.map(\.trackID)
        guard Set(identifiers).count == identifiers.count else {
            throw ToolError.badArgument(name: "tracks", reason: "each trackID may appear once")
        }
        let output = try newOutput(arguments, source: path)
        let prepared = try await store.prepareMovieUpdate(
            path, output: output, request: MovieUpdateRequest(metadata: metadata, tracks: tracks))
        return try start(ToolCatalog.updateMovieName, prepared, notices: arguments.notices)
    }

    private func writeCaptions(_ arguments: Arguments) async throws -> String {
        let fileType = try arguments.requiredChoice("fileType", from: ToolCatalog.captionFileTypes)
        let captions = try (arguments.objects("captions", limit: ToolCatalog.captionEntryLimit, required: true) ?? []).map { entry -> CaptionInput in
            try entry.requireOnly(["text", "timeRange"])
            return CaptionInput(text: try entry.requiredString("text"), timeRange: try entry.requiredTimeRange("timeRange"))
        }
        for (index, caption) in captions.enumerated() {
            guard caption.timeRange.duration.value > 0 else {
                throw ToolError.badArgument(name: "captions[\(index)].timeRange", reason: "the duration must be longer than zero")
            }
            guard caption.timeRange.end <= Rational(numerator: Int128(ToolCatalog.captionSecondsLimit), denominator: 1) else {
                throw ToolError.badArgument(
                    name: "captions[\(index)].timeRange", reason: "a caption must end by \(ToolCatalog.captionSecondsLimit) seconds, the last time an SCC time code holds")
            }
        }
        for (first, second) in zip(captions, captions.dropFirst()) where second.timeRange.start.rational < first.timeRange.end {
            throw ToolError.badArgument(name: "captions", reason: "captions must be in start order and may not overlap: each starts when the one before it ends or later")
        }
        let output = try newOutput(arguments)
        let receipt = try await store.writeCaptions(
            output: output,
            request: CaptionWriteRequest(fileType: fileType, captions: captions))
        return ToolStandard.withNotices(arguments.notices, "Wrote \(output.path): " + Format.compact(receipt))
    }

    static let formatsByExtension: [String: [String]] = [
        "wav": ["linearPCM"], "aif": ["linearPCM"], "aiff": ["linearPCM"],
        "caf": ToolCatalog.audioFormatIDs, "m4a": ["mpeg4AAC", "mpeg4AAC_HE", "appleLossless"],
        "flac": ["flac"],
    ]

    func audioOutput(_ arguments: Arguments, outputPath: String) throws -> AudioConversionRequest {
        let formatID = try arguments.requiredChoice("AVFormatIDKey", from: ToolCatalog.audioFormatIDs)
        let fileExtension = URL(fileURLWithPath: outputPath).pathExtension.lowercased()
        guard let allowed = Self.formatsByExtension[fileExtension] else {
            throw ToolError.badArgument(
                name: "outputURL", reason: "the extension must be one of \(ToolCatalog.audioFileExtensions.joined(separator: ", "))")
        }
        guard allowed.contains(formatID) else {
            throw ToolError.badArgument(
                name: "AVFormatIDKey", reason: ".\(fileExtension) holds \(allowed.joined(separator: ", ")), not \(formatID)")
        }
        let bitDepth = try arguments.optionalIdentifier("AVLinearPCMBitDepthKey", in: 8...32)
        if let bitDepth, ![8, 16, 24, 32].contains(bitDepth) {
            throw ToolError.badArgument(name: "AVLinearPCMBitDepthKey", reason: "8, 16, 24 or 32 was expected")
        }
        let isFloat = try arguments.optionalBool("AVLinearPCMIsFloatKey")
        let bitRate = try arguments.optionalIdentifier("AVEncoderBitRateKey", in: 8000...3_000_000)
        let strategy = try arguments.optionalChoice("AVEncoderBitRateStrategyKey", from: ToolCatalog.bitRateStrategies)
        if formatID == "linearPCM" {
            guard bitRate == nil, strategy == nil else {
                throw ToolError.badArgument(name: "AVEncoderBitRateKey", reason: "bit rate settings apply to compressed formats, not linearPCM")
            }
            if isFloat == true, let bitDepth, bitDepth != 32 {
                throw ToolError.badArgument(name: "AVLinearPCMIsFloatKey", reason: "floating point samples are 32 bits")
            }
        } else {
            guard bitDepth == nil, isFloat == nil else {
                throw ToolError.badArgument(name: "AVLinearPCMBitDepthKey", reason: "bit depth settings apply to linearPCM only")
            }
        }
        let dither = try arguments.bool("dither")
        if dither, formatID != "linearPCM" || isFloat == true || (bitDepth ?? 16) != 16 {
            throw ToolError.badArgument(name: "dither", reason: "dither applies when writing 16-bit integer linearPCM; AVAudioConverter rejects it for other depths")
        }
        if formatID == "opus", let rate = try arguments.optionalRefusedOutside("AVSampleRateKey", in: 8000...384_000),
            ![8000, 12000, 16000, 24000, 48000].contains(rate)
        {
            throw ToolError.badArgument(name: "AVSampleRateKey", reason: "opus takes 8000, 12000, 16000, 24000 or 48000 Hz")
        }
        if formatID == "opus", !arguments.has("AVSampleRateKey") {
            throw ToolError.badArgument(name: "AVSampleRateKey", reason: "opus needs a rate of 8000, 12000, 16000, 24000 or 48000 Hz")
        }
        return AudioConversionRequest(
            formatID: formatID,
            sampleRate: try arguments.optionalRefusedOutside("AVSampleRateKey", in: 8000...384_000),
            numberOfChannels: try arguments.optionalIdentifier("AVNumberOfChannelsKey", in: 1...8),
            linearPCMBitDepth: bitDepth, linearPCMIsFloat: isFloat, bitRate: bitRate, bitRateStrategy: strategy,
            sampleRateConverterAlgorithm: try arguments.optionalChoice("AVSampleRateConverterAlgorithmKey", from: ToolCatalog.sampleRateConverterAlgorithms),
            downmix: try arguments.bool("downmix"), dither: dither)
    }

    private func convertAudio(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let output = try newOutput(arguments, source: path)
        let request = try audioOutput(arguments, outputPath: output.path)
        let prepared = try await store.prepareAudioConversion(path, output: output, request: request)
        return try start(ToolCatalog.convertAudioName, prepared, notices: arguments.notices)
    }

    private func renderAudio(_ arguments: Arguments) async throws -> String {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let output = try newOutput(arguments, source: path)
        let settings = try audioOutput(arguments, outputPath: output.path)
        let effects = try (arguments.objects("effects", limit: ToolCatalog.effectLimit, required: true) ?? []).map(Self.effect)
        let tail = try arguments.optionalRefusedOutside("tailSeconds", in: 0...60) ?? 0
        let prepared = try await store.prepareAudioRender(
            path, output: output, request: AudioRenderRequest(effects: effects, tailSeconds: tail, outputSettings: settings))
        return try start(ToolCatalog.renderAudioName, prepared, notices: arguments.notices)
    }

    static func effect(_ entry: Arguments) throws -> AudioEffect {
        let type = try entry.requiredChoice("type", from: ["timePitch", "varispeed", "equalizer", "reverb", "delay", "distortion"])
        switch type {
        case "timePitch":
            try entry.requireOnly(["type", "rate", "pitch"])
            return .timePitch(
                rate: try entry.optionalRefusedOutside("rate", in: ToolCatalog.timePitchRateRange) ?? 1,
                pitch: try entry.optionalRefusedOutside("pitch", in: ToolCatalog.pitchRange) ?? 0)
        case "varispeed":
            try entry.requireOnly(["type", "rate"])
            return .varispeed(rate: try entry.requiredRefusedOutside("rate", in: ToolCatalog.varispeedRateRange))
        case "equalizer":
            try entry.requireOnly(["type", "globalGain", "bands"])
            let bands = try (entry.objects("bands", limit: ToolCatalog.equalizerBandLimit, required: true) ?? []).map { band -> EqualizerBand in
                try band.requireOnly(["filterType", "frequency", "bandwidth", "gain"])
                return EqualizerBand(
                    filterType: try band.requiredChoice("filterType", from: ToolCatalog.equalizerFilterTypes),
                    frequency: try band.requiredRefusedOutside("frequency", in: 20...20000),
                    bandwidth: try band.requiredRefusedOutside("bandwidth", in: 0.05...5),
                    gain: try band.requiredRefusedOutside("gain", in: ToolCatalog.gainRange))
            }
            return .equalizer(bands: bands, globalGain: try entry.optionalRefusedOutside("globalGain", in: ToolCatalog.gainRange) ?? 0)
        case "reverb":
            try entry.requireOnly(["type", "preset", "wetDryMix"])
            return .reverb(
                preset: try entry.requiredChoice("preset", from: ToolCatalog.reverbPresets),
                wetDryMix: try entry.optionalRefusedOutside("wetDryMix", in: 0...100) ?? 50)
        case "delay":
            try entry.requireOnly(["type", "delayTime", "feedback", "lowPassCutoff", "wetDryMix"])
            return .delay(
                delayTime: try entry.optionalRefusedOutside("delayTime", in: 0...2) ?? 1,
                feedback: try entry.optionalRefusedOutside("feedback", in: -100...100) ?? 50,
                lowPassCutoff: try entry.optionalRefusedOutside("lowPassCutoff", in: 10...20000) ?? 15000,
                wetDryMix: try entry.optionalRefusedOutside("wetDryMix", in: 0...100) ?? 100)
        default:
            try entry.requireOnly(["type", "preset", "preGain", "wetDryMix"])
            return .distortion(
                preset: try entry.requiredChoice("preset", from: ToolCatalog.distortionPresets),
                preGain: try entry.optionalRefusedOutside("preGain", in: -80...20) ?? -6,
                wetDryMix: try entry.optionalRefusedOutside("wetDryMix", in: 0...100) ?? 50)
        }
    }

    private func getExport(_ arguments: Arguments) throws -> String {
        let identifier = try arguments.optionalString("exportID")
        guard identifier != nil else {
            for name in ["character_offset", "max_characters"] where arguments.has(name) {
                throw ToolError.badArgument(name: name, reason: "it reads one job's error in full, so it needs exportID")
            }
            let page = try arguments.page(defaultLimit: ToolCatalog.defaultExportLimit, limits: ToolCatalog.exportLimitRange)
            return format.jobs(try jobs.snapshots(matching: nil), window: nil, limit: page.limit, offset: page.offset, notices: arguments.notices)
        }
        for name in ["limit", "offset"] where arguments.has(name) {
            throw ToolError.badArgument(name: name, reason: "it pages the list of jobs and does not apply together with exportID")
        }
        let window = try arguments.window()
        return format.jobs(try jobs.snapshots(matching: identifier), window: window, limit: 1, offset: 0, notices: arguments.notices)
    }

    private func cancelExport(_ arguments: Arguments) async throws -> String {
        guard try arguments.bool("confirm") else {
            throw ToolError.badArgument(name: "confirm", reason: "it must be true: stopping the job deletes its partial output file")
        }
        let snapshot = try await jobs.cancel(
            try arguments.requiredString("exportID"), expectedName: try arguments.requiredString("expected_name"))
        return Format.compact(Format.jobJSON(snapshot))
    }

    private static func playbackReceipt(_ sentence: String, _ result: Value, notices: [String]) -> ToolOutput {
        let named = result.objectValue?["url"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        let name = named.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "the audio"
        let objects = named.map { [TouchedObject(name: name, identifier: $0)] } ?? []
        let text = sentence.replacingOccurrences(of: "{file}", with: name) + "\n" + Format.compact(result)
        return ToolOutput(text: ToolStandard.withNotices(notices, text), objects: objects)
    }

    private func playAudio(_ arguments: Arguments) async throws -> ToolOutput {
        let path = try scope.resolve(try arguments.requiredString("url"))
        let request = PlaybackRequest(
            volume: try arguments.double("volume", default: 1, in: ToolCatalog.volumeRange),
            pan: try arguments.double("pan", default: 0, in: ToolCatalog.panRange),
            rate: try arguments.double("rate", default: 1, in: ToolCatalog.rateRange),
            numberOfLoops: try arguments.int("numberOfLoops", default: 0, in: ToolCatalog.loopsRange),
            currentTime: try arguments.optionalClamped("currentTime", in: ToolCatalog.positionRange))
        return Self.playbackReceipt(
            "Playing {file} aloud.", try await store.playAudio(path, request: request), notices: arguments.notices)
    }

    private func controlPlayback(_ arguments: Arguments) async throws -> ToolOutput {
        let name = try arguments.requiredChoice("action", from: ToolCatalog.playbackActions)
        guard let action = PlaybackAction(rawValue: name) else { throw ToolError.unknownTool(name) }
        let volume = try arguments.optionalClamped("volume", in: ToolCatalog.volumeRange)
        let currentTime = try arguments.optionalClamped("currentTime", in: ToolCatalog.positionRange)
        if action == .setVolume, volume == nil { throw ToolError.missingArgument("volume") }
        if action == .setCurrentTime, currentTime == nil { throw ToolError.missingArgument("currentTime") }
        let fade = try arguments.double("fadeDuration", default: 0, in: ToolCatalog.fadeDurationRange)
        let result = try await store.controlPlayback(
            PlaybackControl(action: action, volume: volume, fadeDuration: fade, currentTime: currentTime))
        return Self.playbackReceipt("Playback of {file}: \(action.rawValue).", result, notices: arguments.notices)
    }

    static var binaryPath: String {
        CommandLine.arguments.first.map { URL(fileURLWithPath: $0).standardizedFileURL.path } ?? "(unknown)"
    }
}
