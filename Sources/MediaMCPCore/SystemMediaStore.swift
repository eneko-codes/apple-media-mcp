import AVFoundation
import CoreMedia
import Foundation

final class Unchecked<Wrapped>: @unchecked Sendable {
    let value: Wrapped

    init(_ value: Wrapped) {
        self.value = value
    }
}

public struct SystemMediaStore: MediaStore {

    let playback = PlaybackHolder()

    public init() {}

    private var fileManager: FileManager { .default }

    public func canonicalise(_ path: String) throws -> CanonicalPath {
        let expanded = UserHome.expandingTilde(in: path)
        guard expanded.hasPrefix("/") else {
            throw ToolError.badArgument(
                name: "url",
                reason: "'\(ToolStandard.echo(path))' is not absolute. Give a full path, or one starting with ~")
        }
        let standardised = URL(fileURLWithPath: expanded).standardizedFileURL
        if fileManager.fileExists(atPath: standardised.path) {
            return CanonicalPath(path: standardised.resolvingSymlinksInPath().path)
        }
        var missing: [String] = []
        var ancestor = standardised
        while ancestor.path != "/" {
            missing.append(ancestor.lastPathComponent)
            ancestor = ancestor.deletingLastPathComponent()
            if fileManager.fileExists(atPath: ancestor.path) {
                let resolved = missing.reversed().reduce(ancestor.resolvingSymlinksInPath()) {
                    $0.appendingPathComponent($1)
                }
                return CanonicalPath(path: resolved.path)
            }
        }
        return CanonicalPath(path: standardised.path)
    }

    public func probe(_ path: String) -> FolderState {
        let descriptor = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { return Self.state(of: errno) }
        close(descriptor)
        return .reachable
    }

    public func probeCreation(_ path: String) -> FolderState {
        let descriptor = open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return Self.state(of: errno) }
        close(descriptor)
        unlink(path)
        return .reachable
    }

    static func state(of code: Int32) -> FolderState {
        switch code {
        case ENOENT, ENOTDIR: return .missing
        case EACCES: return .modeRefused
        default: return .macOSRefused
        }
    }

    public func itemExists(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0
    }

    public func removeFile(_ path: String) {
        try? fileManager.removeItem(atPath: path)
    }

    static func errnoCode(of error: Error) -> Int32? {
        let bridged = error as NSError
        if bridged.domain == NSPOSIXErrorDomain { return Int32(bridged.code) }
        if let underlying = bridged.userInfo[NSUnderlyingErrorKey] as? NSError, underlying.domain == NSPOSIXErrorDomain {
            return Int32(underlying.code)
        }
        return nil
    }

    static func refusal(of error: Error, path: String, writing: Bool) -> ToolError? {
        switch errnoCode(of: error) {
        case EPERM?: return .macOSRefused(path: path, writing: writing)
        case EACCES?: return .filePermissionRefused(path: path, writing: writing)
        default:
            let bridged = error as NSError
            guard bridged.domain == NSCocoaErrorDomain,
                bridged.code == NSFileReadNoPermissionError || bridged.code == NSFileWriteNoPermissionError
            else { return nil }
            return .macOSRefused(path: path, writing: bridged.code == NSFileWriteNoPermissionError)
        }
    }

    func translate(_ error: Error, path: String, writing: Bool = false) -> Error {
        if error is ToolError || error is CancellationError { return error }
        let nsError = error as NSError
        if let refusal = Self.refusal(of: error, path: path, writing: writing) { return refusal }
        if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileReadNoSuchFileError || nsError.code == NSFileNoSuchFileError {
            return ToolError.notFound(path: path)
        }
        if nsError.domain == AVFoundationErrorDomain, nsError.code == AVError.contentIsProtected.rawValue {
            return ToolError.protectedContent(path: path)
        }
        if nsError.domain == AVFoundationErrorDomain,
            [AVError.fileFormatNotRecognized.rawValue, AVError.failedToLoadMediaData.rawValue, AVError.decoderNotFound.rawValue, AVError.noDataCaptured.rawValue].contains(nsError.code)
        {
            return ToolError.notMedia(path: path, detail: nsError.localizedDescription)
        }
        return ToolError.storeFailure("\(nsError.localizedDescription) (\(nsError.domain) \(nsError.code))")
    }

    func requireFile(_ path: String) throws {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else {
            throw ToolError.notFound(path: path)
        }
        guard !isDirectory.boolValue else {
            throw ToolError.notMedia(path: path, detail: "it is a folder")
        }
    }

    func asset(_ path: ScopedPath) throws -> AVURLAsset {
        try requireFile(path.path)
        return AVURLAsset(
            url: URL(fileURLWithPath: path.path),
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    }

    func readableAsset(_ path: ScopedPath) async throws -> AVURLAsset {
        let asset = try asset(path)
        do {
            let (readable, protected) = try await asset.load(.isReadable, .hasProtectedContent)
            if protected { throw ToolError.protectedContent(path: path.path) }
            guard readable else {
                throw ToolError.notMedia(path: path.path, detail: "AVFoundation reports isReadable false")
            }
        } catch {
            throw translate(error, path: path.path)
        }
        return asset
    }

    static func cmTime(_ time: MediaTime) -> CMTime {
        CMTime(value: time.value, timescale: time.timescale)
    }

    static func cmRange(_ range: MediaTimeRange) -> CMTimeRange {
        CMTimeRange(start: cmTime(range.start), duration: cmTime(range.duration))
    }

    static func json(_ time: CMTime) -> Value {
        guard time.isNumeric else {
            var flags: [String] = []
            if time.isIndefinite { flags.append("indefinite") }
            if time.isPositiveInfinity { flags.append("positiveInfinity") }
            if time.isNegativeInfinity { flags.append("negativeInfinity") }
            return .string(flags.first ?? "invalid")
        }
        return .object(["value": .int(Int(time.value)), "timescale": .int(Int(time.timescale))])
    }

    static func json(_ range: CMTimeRange) -> Value {
        .object(["start": json(range.start), "duration": json(range.duration)])
    }

    static func seconds(_ time: CMTime) -> Double? {
        time.isNumeric ? time.seconds : nil
    }

    static func fourCC(_ code: UInt32) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((code >> UInt32($0)) & 0xFF) }
        if bytes.allSatisfy({ $0 >= 32 && $0 < 127 }) { return String(decoding: bytes, as: UTF8.self) }
        return String(code)
    }

    static func exportPresets() -> [String] {
        Set(AVAssetExportSession.allExportPresets() + [AVAssetExportPresetPassthrough]).sorted()
    }

    public func status() async -> Value {
        let types = AVURLAsset.audiovisualContentTypes.map { Value.string($0.identifier) }.sorted { $0.stringValue ?? "" < $1.stringValue ?? "" }
        let movies = AVMovie.movieTypes().map(\.rawValue).sorted().map { Value.string($0) }
        let presets = Self.exportPresets().map { Value.string($0) }
        return .object([
            "audiovisualContentTypes": .array(types), "movieTypes": .array(movies),
            "exportPresets": .array(presets),
            "audioFileExtensions": .array(ToolCatalog.audioFileExtensions.map { .string($0) }),
        ])
    }

    public func getAsset(_ path: ScopedPath) async throws -> AssetListing {
        let asset = try asset(path)
        do {
            let (duration, playable, exportable, readable) = try await asset.load(.duration, .isPlayable, .isExportable, .isReadable)
            let (composable, protected, groups) = try await asset.load(.isComposable, .hasProtectedContent, .trackGroups)
            let tracks = try await asset.load(.tracks)
            var rows: [Value] = []
            for track in tracks { rows.append(try await Self.trackJSON(track)) }
            let facts: [String: Value] = [
                "url": .string(path.path), "duration": Self.json(duration),
                "durationSeconds": Self.seconds(duration).map { .double($0) } ?? .null,
                "isPlayable": .bool(playable), "isExportable": .bool(exportable), "isReadable": .bool(readable),
                "isComposable": .bool(composable), "hasProtectedContent": .bool(protected),
                "trackGroups": .array(groups.map { .object(["trackIDs": .array($0.trackIDs.map { .int(Int(truncating: $0)) })]) }),
                "trackCount": .int(tracks.count),
            ]
            return AssetListing(asset: .object(facts), tracks: rows)
        } catch {
            throw translate(error, path: path.path)
        }
    }

    static func trackJSON(_ track: AVAssetTrack) async throws -> Value {
        let (descriptions, size, transform, frameRate, dataRate) = try await track.load(
            .formatDescriptions, .naturalSize, .preferredTransform, .nominalFrameRate, .estimatedDataRate)
        let (characteristics, tag, range, enabled, playable, decodable) = try await track.load(
            .mediaCharacteristics, .extendedLanguageTag, .timeRange, .isEnabled, .isPlayable, .isDecodable)
        var fields: [String: Value] = [
            "trackID": .int(Int(track.trackID)), "mediaType": .string(track.mediaType.rawValue),
            "timeRange": json(range), "isEnabled": .bool(enabled), "isPlayable": .bool(playable),
            "isDecodable": .bool(decodable),
            "mediaCharacteristics": .array(characteristics.map { .string($0.rawValue) }),
            "estimatedDataRate": .double(Double(dataRate)),
            "formatDescriptions": .array(descriptions.map(formatJSON)),
        ]
        if let tag { fields["extendedLanguageTag"] = .string(tag) }
        if track.mediaType == .video {
            fields["naturalSize"] = .object(["width": .double(Double(size.width)), "height": .double(Double(size.height))])
            fields["nominalFrameRate"] = .double(Double(frameRate))
            fields["preferredTransform"] = .object([
                "a": .double(transform.a), "b": .double(transform.b), "c": .double(transform.c),
                "d": .double(transform.d), "tx": .double(transform.tx), "ty": .double(transform.ty),
            ])
        }
        return .object(fields)
    }

    static func formatJSON(_ description: CMFormatDescription) -> Value {
        var fields: [String: Value] = [
            "mediaType": .string(fourCC(CMFormatDescriptionGetMediaType(description))),
            "mediaSubType": .string(fourCC(CMFormatDescriptionGetMediaSubType(description))),
        ]
        if let stream = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee {
            fields["sampleRate"] = .double(stream.mSampleRate)
            fields["channelCount"] = .int(Int(stream.mChannelsPerFrame))
            if stream.mBitsPerChannel > 0 { fields["bitsPerChannel"] = .int(Int(stream.mBitsPerChannel)) }
        }
        if CMFormatDescriptionGetMediaType(description) == kCMMediaType_Video {
            let dimensions = CMVideoFormatDescriptionGetDimensions(description)
            fields["width"] = .int(Int(dimensions.width))
            fields["height"] = .int(Int(dimensions.height))
        }
        return .object(fields)
    }

    private func metadataRow(_ item: AVMetadataItem) async throws -> Value {
        var fields: [String: Value] = [:]
        if let identifier = item.identifier { fields["identifier"] = .string(identifier.rawValue) }
        fields["keySpace"] = item.keySpace.map { .string($0.rawValue) } ?? .null
        if let key = item.key { fields["key"] = .string(String(describing: key)) }
        if let tag = item.extendedLanguageTag { fields["extendedLanguageTag"] = .string(tag) }
        if let dataType = item.dataType { fields["dataType"] = .string(dataType) }
        if item.time.isNumeric { fields["time"] = Self.json(item.time) }
        if item.duration.isNumeric, item.duration.seconds > 0 { fields["duration"] = Self.json(item.duration) }
        let (text, number, date, data) = try await item.load(.stringValue, .numberValue, .dateValue, .dataValue)
        if let text {
            fields["value"] = .string(text)
        } else if let number {
            fields["value"] = .double(number.doubleValue)
        } else if let date {
            fields["value"] = .string(date.formatted(.iso8601))
        } else if let data {
            fields["dataSize"] = .int(data.count)
        }
        return .object(fields)
    }

    public func listMetadata(_ path: ScopedPath, format: String?, trackID: Int?) async throws -> MetadataListing {
        let asset = try asset(path)
        do {
            var source: any AVAsynchronousKeyValueLoading = asset
            var formats: [AVMetadataFormat]
            if let trackID {
                guard let track = try await asset.loadTrack(withTrackID: CMPersistentTrackID(trackID)) else {
                    throw ToolError.badArgument(name: "trackID", reason: "the asset has no track \(trackID)")
                }
                source = track
                formats = try await track.load(.availableMetadataFormats)
            } else {
                formats = try await asset.load(.availableMetadataFormats)
            }
            let available = formats.map(\.rawValue)
            if let format {
                guard available.contains(format) else {
                    throw ToolError.badArgument(
                        name: "format", reason: "this asset offers: \(ToolError.candidates(available))")
                }
                formats = [AVMetadataFormat(rawValue: format)]
            }
            var rows: [Value] = []
            for metadataFormat in formats {
                let items: [AVMetadataItem]
                if let track = source as? AVAssetTrack {
                    items = try await track.loadMetadata(for: metadataFormat)
                } else {
                    items = try await asset.loadMetadata(for: metadataFormat)
                }
                for item in items { rows.append(try await metadataRow(item)) }
            }
            return MetadataListing(availableFormats: available, items: rows)
        } catch {
            throw translate(error, path: path.path)
        }
    }

    public func listChapters(_ path: ScopedPath, locale: String?) async throws -> ChapterListing {
        let asset = try asset(path)
        do {
            let locales = try await asset.load(.availableChapterLocales)
            let identifiers = locales.map(\.identifier)
            guard !locales.isEmpty else { return ChapterListing(availableLocales: [], chapters: []) }
            let chosen: Locale
            if let locale {
                guard let match = locales.first(where: { $0.identifier == locale }) else {
                    throw ToolError.badArgument(name: "locale", reason: "this asset offers: \(ToolError.candidates(identifiers))")
                }
                chosen = match
            } else {
                chosen = locales[0]
            }
            let groups = try await asset.loadChapterMetadataGroups(withTitleLocale: chosen, containingItemsWithCommonKeys: [])
            var rows: [Value] = []
            for group in groups {
                var title: String?
                for item in group.items where item.commonKey == .commonKeyTitle {
                    title = try await item.load(.stringValue)
                    break
                }
                var row: [String: Value] = ["timeRange": Self.json(group.timeRange)]
                if let title { row["title"] = .string(title) }
                rows.append(.object(row))
            }
            return ChapterListing(availableLocales: identifiers, chapters: rows)
        } catch {
            throw translate(error, path: path.path)
        }
    }

    public func listMediaSelection(_ path: ScopedPath, mediaCharacteristic: String) async throws -> Value {
        let asset = try asset(path)
        let characteristic: AVMediaCharacteristic
        switch mediaCharacteristic {
        case "audible": characteristic = .audible
        case "legible": characteristic = .legible
        default: characteristic = .visual
        }
        do {
            guard let group = try await asset.loadMediaSelectionGroup(for: characteristic) else {
                return .object(["mediaCharacteristic": .string(mediaCharacteristic), "group": .null])
            }
            func option(_ option: AVMediaSelectionOption) -> Value {
                var fields: [String: Value] = [
                    "displayName": .string(option.displayName), "mediaType": .string(option.mediaType.rawValue),
                    "isPlayable": .bool(option.isPlayable),
                    "mediaSubTypes": .array(option.mediaSubTypes.map { .string(Self.fourCC($0.uint32Value)) }),
                ]
                if let locale = option.locale { fields["locale"] = .string(locale.identifier) }
                if let tag = option.extendedLanguageTag { fields["extendedLanguageTag"] = .string(tag) }
                return .object(fields)
            }
            return .object([
                "mediaCharacteristic": .string(mediaCharacteristic),
                "allowsEmptySelection": .bool(group.allowsEmptySelection),
                "defaultOption": group.defaultOption.map(option) ?? .null,
                "options": .array(group.options.map(option)),
            ])
        } catch {
            throw translate(error, path: path.path)
        }
    }

    public func readCaptions(_ path: ScopedPath, trackID: Int, timeRange: MediaTimeRange?) async throws -> [Value] {
        let asset = try asset(path)
        do {
            guard let track = try await asset.loadTrack(withTrackID: CMPersistentTrackID(trackID)) else {
                throw ToolError.badArgument(name: "trackID", reason: "the asset has no track \(trackID)")
            }
            guard [AVMediaType.text, .closedCaption, .subtitle].contains(track.mediaType) else {
                throw ToolError.badArgument(name: "trackID", reason: "track \(trackID) is \(track.mediaType.rawValue), not a text, closed caption or subtitle track")
            }
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            if let timeRange { reader.timeRange = Self.cmRange(timeRange) }
            let provider = reader.outputCaptionProvider(for: output)
            try reader.start()
            var rows: [Value] = []
            while let group = try await provider.next() {
                for caption in provider.captionsNotPresentInPreviousGroups(in: group) {
                    rows.append(.object(["text": .string(caption.text), "timeRange": Self.json(caption.timeRange)]))
                }
            }
            return rows
        } catch {
            let translated = translate(error, path: path.path)
            if case ToolError.storeFailure(let detail) = translated {
                throw ToolError.storeFailure(detail + ". Only caption-capable tracks (WebVTT, CEA-608) can be read as captions; a QuickTime text track cannot.")
            }
            throw translated
        }
    }
}
