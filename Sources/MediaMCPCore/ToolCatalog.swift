import Foundation

public enum ToolCatalog {

    public static let statusName = "media_status"
    public static let getAssetName = "media_get_asset"
    public static let listMetadataName = "media_list_metadata"
    public static let listChaptersName = "media_list_chapters"
    public static let listMediaSelectionName = "media_list_media_selection"
    public static let readCaptionsName = "media_read_captions"
    public static let generateImageName = "media_get_video_frame"
    public static let saveImagesName = "media_save_video_frames"
    public static let listExportPresetsName = "media_list_export_presets"
    public static let exportAssetName = "media_export_asset"
    public static let exportCompositionName = "media_export_composition"
    public static let updateMovieName = "media_update_movie"
    public static let writeCaptionsName = "media_write_captions"
    public static let convertAudioName = "media_convert_audio"
    public static let renderAudioName = "media_render_audio"
    public static let getExportName = "media_get_export"
    public static let cancelExportName = "media_cancel_export"
    public static let playAudioName = "media_play_audio"
    public static let controlPlaybackName = "media_control_playback"

    public static let offsetRange = 0...10_000_000
    public static let trackIDRange = 0...Int(Int32.max)
    public static let coordinateRange = -10_000_000.0...10_000_000.0

    public static let trackLimitRange = 1...100
    public static let defaultTrackLimit = 20
    public static let metadataLimitRange = 1...100
    public static let defaultMetadataLimit = 25
    public static let chapterLimitRange = 1...80
    public static let defaultChapterLimit = 25
    public static let captionLimitRange = 1...50
    public static let defaultCaptionLimit = 25
    public static let presetLimitRange = 1...100
    public static let defaultPresetLimit = 25
    public static let exportLimitRange = 1...100
    public static let defaultExportLimit = 20

    public static let characterOffsetRange = 0...10_000_000
    public static let windowRange = 1...20_000
    public static let defaultWindow = 10_000

    public static let metadataValueWidth = 200
    public static let captionTextWidth = 300
    public static let chapterTitleWidth = 200
    public static let jobErrorWidth = 800

    public static let imageSizeRange = 1.0...1568.0
    public static let defaultImageSide = 1568.0
    public static let largestImageBytes = 1_500_000
    public static let imageBatchLimit = 100
    public static let imageFormats = ["png", "jpeg", "heic"]

    public static let compositionSecondsLimit = 86_400
    public static let captionSecondsLimit = 359_999
    public static let frameRateLimit = 1000

    public static let metadataEntryLimit = 100
    public static let segmentLimit = 50
    public static let editLimit = 100
    public static let captionEntryLimit = 5_000
    public static let effectLimit = 16
    public static let equalizerBandLimit = 16
    public static let trackUpdateLimit = 64

    public static let callTimeout = Duration.seconds(100)
    public static let imageBatchTimeout = Duration.seconds(80)

    public static let apertureModes = ["cleanAperture", "productionAperture", "encodedPixels"]
    public static let dynamicRangePolicies = ["forceSDR", "matchSource"]
    public static let audioTimePitchAlgorithms = ["timeDomain", "spectral", "varispeed"]
    public static let audioTrackGroupHandlings = ["none", "preserveAlternateTracks"]
    public static let mediaCharacteristics = ["audible", "legible", "visual"]
    public static let colorPrimaries = ["ITU_R_709_2", "ITU_R_2020", "P3_D65", "SMPTE_C", "EBU_3213"]
    public static let colorTransferFunctions = ["ITU_R_709_2", "ITU_R_2100_HLG", "SMPTE_ST_2084_PQ", "Linear"]
    public static let colorYCbCrMatrices = ["ITU_R_709_2", "ITU_R_601_4", "ITU_R_2020"]
    public static let captionFileTypes = ["SCC"]
    public static let trackAssociationTypes = [
        "audioFallback", "chapterList", "forcedSubtitlesOnly", "selectionFollower", "timecode",
        "metadataReferent",
    ]
    public static let audioFormatIDs = [
        "linearPCM", "mpeg4AAC", "mpeg4AAC_HE", "appleLossless", "flac", "opus",
    ]
    public static let audioFileExtensions = ["wav", "aif", "aiff", "caf", "m4a", "flac"]
    public static let bitRateStrategies = ["constant", "longTermAverage", "variableConstrained", "variable"]
    public static let sampleRateConverterAlgorithms = ["normal", "mastering", "minimumPhase"]
    public static let reverbPresets = [
        "smallRoom", "mediumRoom", "largeRoom", "mediumHall", "largeHall", "plate", "mediumChamber",
        "largeChamber", "cathedral", "largeRoom2", "mediumHall2", "mediumHall3", "largeHall2",
    ]
    public static let distortionPresets = [
        "drumsBitBrush", "drumsBufferBeats", "drumsLoFi", "multiBrokenSpeaker", "multiCellphoneConcert",
        "multiDecimated1", "multiDecimated2", "multiDecimated3", "multiDecimated4", "multiDistortedFunk",
        "multiDistortedCubed", "multiDistortedSquared", "multiEcho1", "multiEcho2", "multiEchoTight1",
        "multiEchoTight2", "multiEverythingIsBroken", "speechAlienChatter", "speechCosmicInterference",
        "speechGoldenPi", "speechRadioTower", "speechWaves",
    ]
    public static let equalizerFilterTypes = [
        "parametric", "lowPass", "highPass", "resonantLowPass", "resonantHighPass", "bandPass",
        "bandStop", "lowShelf", "highShelf", "resonantLowShelf", "resonantHighShelf",
    ]
    public static let playbackActions = ["pause", "stop", "play", "status", "setVolume", "setCurrentTime"]
    public static let positionRange = 0.0...1_000_000.0
    public static let timePitchRateRange = (1.0 / 32)...32.0
    public static let varispeedRateRange = 0.25...4.0
    public static let pitchRange = -2400.0...2400.0
    public static let gainRange = -96.0...24.0
    public static let fadeDurationRange = 0.0...60.0
    public static let rateRange = 0.5...2.0
    public static let volumeRange = 0.0...1.0
    public static let panRange = -1.0...1.0
    public static let loopsRange = -1...100

    static func argumentNames(of name: String) -> [String] {
        guard let tool = all().first(where: { $0.name == name }),
            case .object(let schema) = tool.inputSchema,
            case .object(let properties)? = schema["properties"]
        else { return [] }
        return properties.keys.sorted()
    }

    public static func all() -> [Tool] {
        [
            status, getAsset, listMetadata, listChapters, listMediaSelection, readCaptions,
            generateImage, saveImages, listExportPresets, exportAsset, exportComposition,
            updateMovie, writeCaptions, convertAudio, renderAudio, getExport, cancelExport,
            playAudio, controlPlayback,
        ]
    }

    private static func object(properties: [String: Value], required: [String] = []) -> Value {
        var schema: [String: Value] = [
            "type": .string("object"), "properties": .object(properties),
            "additionalProperties": .bool(false),
        ]
        if !required.isEmpty { schema["required"] = .array(required.map { .string($0) }) }
        return .object(schema)
    }

    private static func string(_ description: String) -> Value {
        .object(["type": .string("string"), "description": .string(description)])
    }

    private static func boolean(_ description: String, default def: Bool) -> Value {
        .object(["type": .string("boolean"), "description": .string(description), "default": .bool(def)])
    }

    private static func rangeSentence(_ low: String, _ high: String, moves: Bool) -> String {
        moves
            ? " From \(low) to \(high); a value outside it is moved to the nearest and the result says so."
            : " From \(low) to \(high); a value outside it is refused."
    }

    private static func integer(
        _ description: String, minimum: Int, maximum: Int, default def: Int? = nil, moves: Bool = false
    ) -> Value {
        let stated = maximum >= Int.max / 2 ? description : description + rangeSentence("\(minimum)", "\(maximum)", moves: moves)
        var fields: [String: Value] = [
            "type": .string("integer"), "description": .string(stated),
            "minimum": .int(minimum), "maximum": .int(maximum),
        ]
        if let def { fields["default"] = .int(def) }
        return .object(fields)
    }

    private static func number(
        _ description: String, minimum: Double? = nil, maximum: Double? = nil, default def: Double? = nil, moves: Bool = false
    ) -> Value {
        var stated = description
        if let minimum, let maximum { stated += rangeSentence("\(minimum)", "\(maximum)", moves: moves) }
        var fields: [String: Value] = ["type": .string("number"), "description": .string(stated)]
        if let minimum { fields["minimum"] = .double(minimum) }
        if let maximum { fields["maximum"] = .double(maximum) }
        if let def { fields["default"] = .double(def) }
        return .object(fields)
    }

    private static func choice(_ description: String, _ values: [String]) -> Value {
        .object([
            "type": .string("string"), "description": .string(description),
            "enum": .array(values.map { .string($0) }),
        ])
    }

    private static func array(_ description: String, items: Value, maximum: Int) -> Value {
        .object([
            "type": .string("array"), "description": .string(description), "items": items,
            "maxItems": .int(maximum),
        ])
    }

    private static func shape(_ properties: [String: Value], required: [String], description: String? = nil)
        -> Value
    {
        var schema = object(properties: properties, required: required)
        if let description, case .object(var fields) = schema {
            fields["description"] = .string(description)
            schema = .object(fields)
        }
        return schema
    }

    private static let timeShape = shape(
        [
            "value": integer("Numerator of the time.", minimum: 0, maximum: Int.max),
            "timescale": integer("Units per second, as CMTime.timescale.", minimum: 1, maximum: Int(Int32.max)),
        ], required: ["value", "timescale"],
        description: "A CMTime: seconds = value / timescale.")

    private static let timeRangeShape = shape(
        ["start": timeShape, "duration": timeShape], required: ["start", "duration"],
        description: "A CMTimeRange.")

    private static let metadataShape = shape(
        [
            "identifier": string("An AVMetadataIdentifier such as \"com.apple.quicktime.mdta/com.apple.quicktime.title\"; it must have the form keySpace/key and Apple's key space for it must be known."),
            "value": .object(["description": .string("Text, or a number for a numeric item.")]),
            "extendedLanguageTag": string("BCP 47 tag of the item, such as en or es-ES."),
        ], required: ["identifier", "value"])

    private static let pathHelp = """
        Absolute path of a file inside ~/Desktop, ~/Documents, ~/Downloads, ~/Movies, ~/Music or \
        ~/Code, or one starting with ~, such as ~/Movies/clip.mov (a file:// URL is accepted too).
        """

    private static let outputHelp = """
        File path (not a web address) of the NEW file this call writes, inside ~/Downloads, the only \
        folder this server can create files in, such as ~/Downloads/clip-small.mp4. Nothing may exist \
        there: this server never overwrites.
        """

    private static let readOnly = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)
    private static let writesNewFile = Tool.Annotations(
        readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false)
    private static let removesPartialFile = Tool.Annotations(
        readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false)
    private static let audible = Tool.Annotations(
        readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false)

    private static func limit(_ things: String, _ range: ClosedRange<Int>, _ fallback: Int) -> Value {
        integer("How many \(things) to return.", minimum: range.lowerBound, maximum: range.upperBound, default: fallback, moves: true)
    }

    private static func offset(_ things: String) -> Value {
        integer("How many \(things) to skip, to reach the next page.", minimum: offsetRange.lowerBound, maximum: offsetRange.upperBound, default: 0, moves: true)
    }

    private static func wholeItem(_ things: String, field: String) -> [String: Value] {
        [
            "item": integer("Position of one of the \(things) to read whole, counting from 1: the item number each row carries. Its \(field) comes back in windows. It cannot be combined with limit or offset.", minimum: 1, maximum: offsetRange.upperBound),
            "character_offset": integer("With item: how many characters of the \(field) to skip, to reach the next window.", minimum: characterOffsetRange.lowerBound, maximum: characterOffsetRange.upperBound, default: 0, moves: true),
            "max_characters": integer("With item: how many characters of the \(field) one window holds.", minimum: windowRange.lowerBound, maximum: windowRange.upperBound, default: defaultWindow, moves: true),
        ]
    }

    private static var metadataProperties: [String: Value] {
        [
            "metadata": array(
                "The metadata items to write, replacing the source's: when this is omitted the source's items are carried over, when it is given only these are written, so list every item to keep.",
                items: metadataShape, maximum: metadataEntryLimit)
        ]
    }

    private static var exportProperties: [String: Value] {
        var properties: [String: Value] = [
            "presetName": string("An AVAssetExportSession preset from media_list_export_presets, such as AVAssetExportPresetHighestQuality or AVAssetExportPresetAppleM4A. AVAssetExportPresetPassthrough keeps the encoded media."),
            "outputFileType": string("An AVFileType raw value from media_list_export_presets for that preset, such as com.apple.quicktime-movie or com.apple.m4a-audio."),
            "metadataItemFilter": choice("forSharing removes the metadata AVFoundation considers private, as AVMetadataItemFilter.forSharing().", ["forSharing"]),
            "fileLengthLimit": integer("The most bytes the output may take (AVAssetExportSession.fileLengthLimit).", minimum: 1, maximum: Int.max),
            "shouldOptimizeForNetworkUse": boolean("Put the movie header first (AVAssetExportSession.shouldOptimizeForNetworkUse).", default: false),
            "canPerformMultiplePassesOverSourceMediaData": boolean("Allow slower, better encoding with several passes.", default: false),
            "audioTrackGroupHandling": choice("none, or preserveAlternateTracks to keep alternate audio tracks by passthrough. It cannot be combined with an audio mix.", audioTrackGroupHandlings),
        ]
        properties.merge(metadataProperties) { first, _ in first }
        return properties
    }

    static let status = Tool(
        name: statusName, title: "Media scope and capabilities",
        description: """
            Reports the folders this server reads, the one it creates files in, and the program's path, and reads the content types of AVURLAsset.audiovisualContentTypes, the movie types of AVMovie.movieTypes() and the presets of AVAssetExportSession.allExportPresets(). It opens no folder and reads no media file, so it shows no macOS permission dialog and cannot tell whether macOS lets the server into a folder.

            Returns a header naming ~/Desktop, ~/Documents, ~/Code, ~/Movies and ~/Music (read) and ~/Downloads (read and new files), the program's path and process ID, one row per folder with its path, its access and whether macOS asks for permission, the steps in System Settings to grant a refused folder, then one JSON object holding audiovisualContentTypes, movieTypes, exportPresets and audioFileExtensions, each sorted by name. A listed type does not guarantee that every codec inside it decodes.
            """,
        inputSchema: object(properties: [:]), annotations: readOnly, effect: .read, on: "folder")

    static let getAsset = Tool(
        name: getAssetName, title: "Get an asset and its tracks",
        description: """
            Loads one audio or video file as an AVURLAsset and its tracks as AVAssetTrack. It changes nothing.

            Returns the asset (duration, isPlayable, isExportable, isReadable, isComposable, hasProtectedContent, trackGroups) and \(defaultTrackLimit) tracks to a page in track order. A track holds trackID, mediaType, formatDescriptions, naturalSize, preferredTransform, nominalFrameRate, estimatedDataRate, mediaCharacteristics (HDR and stereo multiview video appear here), extendedLanguageTag, timeRange, isEnabled, isPlayable and isDecodable.
            """,
        inputSchema: object(
            properties: [
                "url": string("File to load. \(pathHelp)"),
                "limit": limit("tracks", trackLimitRange, defaultTrackLimit),
                "offset": offset("tracks"),
            ], required: ["url"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let listMetadata = Tool(
        name: listMetadataName, title: "List an asset's metadata",
        description: """
            Reads the AVMetadataItem rows of one file, or of one of its tracks. It changes nothing.

            Returns the formats the asset offers (availableMetadataFormats), then \(defaultMetadataLimit) items to a page in the order AVFoundation lists them, formats in the order offered. An item holds identifier, keySpace, key, extendedLanguageTag, dataType, time, duration and the value as text, number or date; a binary value shows its size.
            """,
        inputSchema: object(
            properties: [
                "url": string("File to read. \(pathHelp)"),
                "format": string("An AVMetadataFormat raw value from the availableMetadataFormats the result lists, such as com.apple.quicktime.mdta."),
                "trackID": integer("Read the metadata of this track (AVAssetTrack.trackID) instead of the asset's.", minimum: trackIDRange.lowerBound, maximum: trackIDRange.upperBound),
                "limit": limit("items", metadataLimitRange, defaultMetadataLimit),
                "offset": offset("items"),
            ].merging(wholeItem("metadata items", field: "value")) { first, _ in first }, required: ["url"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let listChapters = Tool(
        name: listChaptersName, title: "List an asset's chapters",
        description: """
            Reads the chapters of one file with loadChapterMetadataGroups(withTitleLocale:). It changes nothing.

            Returns the chapter locales the asset offers (availableChapterLocales), then \(defaultChapterLimit) chapters to a page in timeline order, each as timeRange and title.
            """,
        inputSchema: object(
            properties: [
                "url": string("File to read. \(pathHelp)"),
                "locale": string("A locale identifier from availableChapterLocales, such as en or es-ES. Omit for the first locale."),
                "limit": limit("chapters", chapterLimitRange, defaultChapterLimit),
                "offset": offset("chapters"),
            ].merging(wholeItem("chapters", field: "title")) { first, _ in first }, required: ["url"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let listMediaSelection = Tool(
        name: listMediaSelectionName, title: "List audio, subtitle and visual options",
        description: """
            Loads the AVMediaSelectionGroup of one media characteristic of a file. audible holds the alternate audio languages, legible the subtitles and captions, visual the alternate video. It changes nothing.

            Returns allowsEmptySelection, the defaultOption and \(defaultMetadataLimit) options to a page in the group's order. An option holds displayName, locale, extendedLanguageTag, mediaType, mediaSubTypes and isPlayable. A file with no such group returns group null.
            """,
        inputSchema: object(
            properties: [
                "url": string("File to read. \(pathHelp)"),
                "mediaCharacteristic": choice("The group to load.", mediaCharacteristics),
                "limit": limit("options", metadataLimitRange, defaultMetadataLimit),
                "offset": offset("options"),
            ], required: ["url", "mediaCharacteristic"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let readCaptions = Tool(
        name: readCaptionsName, title: "Read captions",
        description: """
            Reads the captions of one caption track with AVAssetReader.outputCaptionProvider(for:). It changes nothing.

            Returns \(defaultCaptionLimit) captions to a page in time order, each as text and timeRange.

            Refuses a track that is not a text, closed caption or subtitle track, and a caption track whose format AVAssetReader cannot read as captions, such as a QuickTime text track.
            """,
        inputSchema: object(
            properties: [
                "url": string("File to read. \(pathHelp)"),
                "trackID": integer("The caption track's trackID, from media_get_asset.", minimum: trackIDRange.lowerBound, maximum: trackIDRange.upperBound),
                "timeRange": timeRangeShape,
                "limit": limit("captions", captionLimitRange, defaultCaptionLimit),
                "offset": offset("captions"),
            ].merging(wholeItem("captions", field: "text")) { first, _ in first }, required: ["url", "trackID"]),
        annotations: readOnly, effect: .read, on: "media file")

    private static func imageProperties(moves: Bool) -> [String: Value] {
        [
            "maximumSize": shape(
                [
                    "width": number("Largest width in pixels.", minimum: imageSizeRange.lowerBound, maximum: imageSizeRange.upperBound, moves: moves),
                    "height": number("Largest height in pixels.", minimum: imageSizeRange.lowerBound, maximum: imageSizeRange.upperBound, moves: moves),
                ], required: ["width", "height"],
                description: "AVAssetImageGenerator.maximumSize; the image keeps its aspect ratio inside it."),
            "appliesPreferredTrackTransform": boolean("Rotate the image as the track says it is displayed.", default: true),
            "apertureMode": choice("AVAssetImageGenerator.apertureMode.", apertureModes),
            "requestedTimeToleranceBefore": shape(["value": integer("Numerator.", minimum: 0, maximum: Int.max), "timescale": integer("Units per second.", minimum: 1, maximum: Int(Int32.max))], required: ["value", "timescale"], description: "CMTime; default zero, the exact frame. A tolerance lets AVFoundation take a nearby frame."),
            "requestedTimeToleranceAfter": timeShape,
            "dynamicRangePolicy": choice("forceSDR converts HDR to SDR; matchSource keeps the source's range.", dynamicRangePolicies),
        ]
    }

    static let generateImage = Tool(
        name: generateImageName, title: "Generate one frame as an image",
        description: """
            Decodes the video frame at one time with AVAssetImageGenerator.image(at:). It changes nothing and saves no file: the image exists only in this result, for the model to look at.

            Returns text with the frame's size and actualTime, and one JPEG image of at most \(Int(imageSizeRange.upperBound)) pixels on its long side and \(largestImageBytes) bytes.

            Refuses a file with no video track.
            """,
        inputSchema: object(
            properties: [
                "url": string("Video file. \(pathHelp)"),
                "time": timeShape,
            ].merging(imageProperties(moves: true)) { first, _ in first }, required: ["url", "time"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let saveImages = Tool(
        name: saveImagesName, title: "Save frames as image files",
        description: """
            Decodes up to \(imageBatchLimit) frames with AVAssetImageGenerator.images(for:) and writes each as a new image file frame-0001.<ext>, frame-0002.<ext>... inside outputDirectory, which it creates when missing. It overwrites nothing and cannot undo the files it wrote. It stops starting frames after \(Int(imageBatchTimeout.components.seconds)) seconds.

            Returns the path, requestedTime, actualTime, width, height and bytes of each file written, in the order of times, then the frames that failed with the reason.

            Refuses a call when any of the file names already exists.
            """,
        inputSchema: object(
            properties: [
                "url": string("Video file. \(pathHelp)"),
                "times": array("The times to decode, in the order they are numbered.", items: timeShape, maximum: imageBatchLimit),
                "outputDirectory": string("Folder to put the images in, created when missing, inside ~/Downloads, such as ~/Downloads/frames. Nothing may exist at any of the file names it will write."),
                "format": choice("Image file format.", imageFormats),
            ].merging(imageProperties(moves: false)) { first, _ in first }, required: ["url", "times", "outputDirectory"]),
        annotations: writesNewFile, effect: .create, on: "image file")

    static let listExportPresets = Tool(
        name: listExportPresetsName, title: "List export presets for an asset",
        description: """
            Asks AVAssetExportSession.compatibility(ofExportPreset:with:outputFileType:) for every preset on this Mac against one file. It changes nothing.

            Returns \(defaultPresetLimit) presets to a page sorted by name, each as presetName and isCompatible. With presetName it first returns that preset's compatibleFileTypes and, when outputFileType is one of them, estimatedOutputFileLengthInBytes.
            """,
        inputSchema: object(
            properties: [
                "url": string("File to check. \(pathHelp)"),
                "presetName": string("One preset to describe in detail."),
                "outputFileType": string("An AVFileType raw value to test compatibility against."),
                "limit": limit("presets", presetLimitRange, defaultPresetLimit),
                "offset": offset("presets"),
            ], required: ["url"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let exportAsset = Tool(
        name: exportAssetName, title: "Export an asset to a new file",
        description: """
            Exports one file, or a timeRange of it, with AVAssetExportSession.export(to:as:): transcode, trim, extract audio with AVAssetExportPresetAppleM4A, or change the container. It starts a job that runs inside this server process, writes one new file at outputURL, never touches the source, and removes the partial file if the job fails or is cancelled. A finished file cannot be undone by any tool. The call ends when the job has started, not when it has finished.

            Returns an export id at once. The preset and file type are checked against the asset before the job starts.
            """,
        inputSchema: object(
            properties: exportProperties.merging([
                "url": string("File to export. \(pathHelp)"),
                "outputURL": string(outputHelp),
                "timeRange": timeRangeShape,
            ]) { first, _ in first }, required: ["url", "outputURL", "presetName", "outputFileType"]),
        annotations: writesNewFile, effect: .create, on: "export job")

    static let exportComposition = Tool(
        name: exportCompositionName, title: "Compose several files and export",
        description: """
            Builds an AVMutableComposition from segments (every track of each source range, placed with insertTimeRange(_:of:at:)), retimes ranges (scaleTimeRange), sets audio volumes and ramps (AVMutableAudioMixInputParameters) and video layers (AVVideoComposition.Configuration: renderSize, frameDuration, colors, crop, transform, opacity), and exports it. It starts a job that runs inside this server process, writes one new file at outputURL, never touches a source, and removes the partial file if the job fails or is cancelled. A finished file cannot be undone by any tool. The call ends when the job has started, not when it has finished.

            Returns an export id at once. Refuses overlapping ramps on one track, a volume point strictly inside a ramp of its track, an audio mix combined with audioTrackGroupHandling, a composition longer than \(compositionSecondsLimit) seconds and a frameDuration shorter than 1/\(frameRateLimit) of a second.
            """,
        inputSchema: object(
            properties: exportProperties.merging([
                "outputURL": string(outputHelp),
                "segments": array(
                    "Pieces to place, in the order they are inserted.",
                    items: shape(
                        [
                            "url": string("Source file. \(pathHelp)"),
                            "timeRange": timeRangeShape,
                            "at": timeShape,
                        ], required: ["url", "timeRange", "at"]),
                    maximum: segmentLimit),
                "scaleTimeRanges": array(
                    "Retimings applied after all segments are placed: the range plays over the given duration.",
                    items: shape(["timeRange": timeRangeShape, "duration": timeShape], required: ["timeRange", "duration"]),
                    maximum: editLimit),
                "inputParameters": array(
                    "Audio mix parameters per audio track.",
                    items: shape(
                        [
                            "audioTrackIndex": integer("Which audio track of the composition, counted from 0 in the order the segments created them.", minimum: 0, maximum: 1000),
                            "volumes": array("setVolume(_:at:) points.", items: shape(["at": timeShape, "volume": number("Volume.", minimum: 0, maximum: 100)], required: ["at", "volume"]), maximum: editLimit),
                            "volumeRamps": array("setVolumeRamp calls.", items: shape(["fromStartVolume": number("Start volume.", minimum: 0, maximum: 100), "toEndVolume": number("End volume.", minimum: 0, maximum: 100), "timeRange": timeRangeShape], required: ["fromStartVolume", "toEndVolume", "timeRange"]), maximum: editLimit),
                            "audioTimePitchAlgorithm": choice("Pitch algorithm for this track.", audioTimePitchAlgorithms),
                        ], required: ["audioTrackIndex"]),
                    maximum: editLimit),
                "videoComposition": shape(
                    [
                        "renderSize": shape(["width": number("Pixels.", minimum: 1, maximum: 16384), "height": number("Pixels.", minimum: 1, maximum: 16384)], required: ["width", "height"], description: "The size of the output frame in pixels (AVVideoComposition.Configuration.renderSize)."),
                        "frameDuration": timeShape,
                        "colorPrimaries": choice("AVVideoColorPrimaries suffix.", colorPrimaries),
                        "colorTransferFunction": choice("AVVideoTransferFunction suffix.", colorTransferFunctions),
                        "colorYCbCrMatrix": choice("AVVideoYCbCrMatrix suffix.", colorYCbCrMatrices),
                        "layerInstructions": array(
                            "One per video track to show, first on top. One instruction covers the whole composition.",
                            items: shape(
                                [
                                    "videoTrackIndex": integer("Which video track of the composition, counted from 0 in the order the segments created them.", minimum: 0, maximum: 1000),
                                    "cropRectangles": array("setCropRectangle(_:at:).", items: shape(["at": timeShape, "rectangle": shape(["x": number("x"), "y": number("y"), "width": number("width"), "height": number("height")], required: ["x", "y", "width", "height"], description: "A crop rectangle in pixels of the source track: x and y of its origin and its width and height.")], required: ["at", "rectangle"]), maximum: editLimit),
                                    "transforms": array("setTransform(_:at:).", items: shape(["at": timeShape, "transform": shape(["a": number("a"), "b": number("b"), "c": number("c"), "d": number("d"), "tx": number("tx"), "ty": number("ty")], required: ["a", "b", "c", "d", "tx", "ty"], description: "A CGAffineTransform: a, b, c and d are the 2 by 2 matrix and tx, ty the translation in pixels; the identity is a 1, b 0, c 0, d 1, tx 0, ty 0.")], required: ["at", "transform"]), maximum: editLimit),
                                    "opacities": array("setOpacity(_:at:).", items: shape(["at": timeShape, "opacity": number("Opacity.", minimum: 0, maximum: 1)], required: ["at", "opacity"]), maximum: editLimit),
                                ], required: ["videoTrackIndex"]),
                            maximum: 16),
                    ], required: ["renderSize", "frameDuration", "layerInstructions"],
                    description: "Video layout of the composition (AVVideoComposition.Configuration): output size, frame duration, colors and one layer instruction per video track. Omit it for a composition that keeps its tracks as they are."),
            ]) { first, _ in first }, required: ["outputURL", "segments", "presetName", "outputFileType"]),
        annotations: writesNewFile, effect: .create, on: "export job")

    static let updateMovie = Tool(
        name: updateMovieName, title: "Rewrite a movie's metadata and track settings",
        description: """
            Copies a QuickTime movie into a new file with AVMutableMovie, copying the sample data, and changes its metadata and per-track settings without re-encoding: metadata, preferredTransform (lossless rotation), isEnabled, alternateGroupID, extendedLanguageTag and track associations. It starts a job that runs inside this server process, writes one new file at outputURL, never touches the source, and removes the partial file if the job fails or is cancelled. A finished file cannot be undone by any tool. The call ends when the job has started, not when it has finished.

            Returns an export id at once. A metadata array replaces the movie's items; without it the source's items are kept.
            """,
        inputSchema: object(
            properties: metadataProperties.merging([
                "url": string("Movie to copy. \(pathHelp)"),
                "outputURL": string(outputHelp),
                "tracks": array(
                    "Changes per track.",
                    items: shape(
                        [
                            "trackID": integer("AVAssetTrack.trackID.", minimum: 1, maximum: trackIDRange.upperBound),
                            "metadata": array("Replaces the track's metadata.", items: metadataShape, maximum: metadataEntryLimit),
                            "preferredTransform": shape(["a": number("a"), "b": number("b"), "c": number("c"), "d": number("d"), "tx": number("tx"), "ty": number("ty")], required: ["a", "b", "c", "d", "tx", "ty"], description: "A CGAffineTransform: a, b, c and d are the 2 by 2 matrix and tx, ty the translation in pixels; the identity is a 1, b 0, c 0, d 1, tx 0, ty 0."),
                            "isEnabled": boolean("Whether the track plays by default.", default: true),
                            "alternateGroupID": integer("Tracks of one group are alternates; 0 is none.", minimum: 0, maximum: 65535),
                            "extendedLanguageTag": string("BCP 47 tag."),
                            "associations": array("Track associations.", items: shape(["toTrackID": integer("The associated track.", minimum: 1, maximum: trackIDRange.upperBound), "type": choice("AVAssetTrack.AssociationType.", trackAssociationTypes)], required: ["toTrackID", "type"]), maximum: 16),
                        ], required: ["trackID"]),
                    maximum: trackUpdateLimit),
            ]) { first, _ in first }, required: ["url", "outputURL"]),
        annotations: writesNewFile, effect: .create, on: "export job")

    static let writeCaptions = Tool(
        name: writeCaptionsName, title: "Write a Scenarist closed caption file",
        description: """
            Writes a Scenarist closed caption (SCC) file from a list of captions as CEA-608 data, with AVAssetWriter.inputCaptionReceiver(for:). It writes one new file and cannot undo it. AVFoundation chooses the time code. No other caption file is written: AVFileType has no SRT or WebVTT and the iTT writer refuses text input on this Mac.

            Returns the path, size in bytes and number of captions written.

            Refuses captions that overlap, have no duration or end after \(captionSecondsLimit) seconds, and text CEA-608 cannot carry in the time given.
            """,
        inputSchema: object(
            properties: [
                "outputURL": string(outputHelp),
                "fileType": choice("AVFileType to write.", captionFileTypes),
                "captions": array("Captions in start order.", items: shape(["text": string("Caption text."), "timeRange": timeRangeShape], required: ["text", "timeRange"]), maximum: captionEntryLimit),
            ], required: ["outputURL", "fileType", "captions"]),
        annotations: writesNewFile, effect: .create, on: "caption file")

    private static var audioOutputProperties: [String: Value] {
        var properties = audioFormatProperties
        properties["AVSampleRateConverterAlgorithmKey"] = choice("AVSampleRateConverterAlgorithm.", sampleRateConverterAlgorithms)
        properties["downmix"] = boolean("AVAudioConverter.downmix: mix channels down by the standard rules when reducing channels.", default: false)
        properties["dither"] = boolean("AVAudioConverter.dither: dither when writing 16-bit integer linearPCM (the only depth AVAudioConverter dithers).", default: false)
        return properties
    }

    private static var audioFormatProperties: [String: Value] {
        [
            "AVFormatIDKey": choice("The output format: linearPCM, mpeg4AAC, mpeg4AAC_HE, appleLossless, flac or opus. The container follows the extension of outputURL (\(audioFileExtensions.joined(separator: ", "))).", audioFormatIDs),
            "AVSampleRateKey": number("Output sample rate in Hz. Omit to keep the source's.", minimum: 8000, maximum: 384000),
            "AVNumberOfChannelsKey": integer("Output channel count. Omit to keep the source's.", minimum: 1, maximum: 8),
            "AVLinearPCMBitDepthKey": .object(["type": .string("integer"), "description": .string("Bit depth for linearPCM."), "enum": .array([8, 16, 24, 32].map { .int($0) })]),
            "AVLinearPCMIsFloatKey": boolean("Floating point samples, for 32-bit linearPCM.", default: false),
            "AVEncoderBitRateKey": integer("Bit rate in bits per second for a compressed format.", minimum: 8000, maximum: 3_000_000),
            "AVEncoderBitRateStrategyKey": choice("AVAudioBitRateStrategy for a compressed format.", bitRateStrategies),
        ]
    }

    static let convertAudio = Tool(
        name: convertAudioName, title: "Convert an audio file",
        description: """
            Reads an audio file with AVAudioFile and writes it in another format with AVAudioConverter: container (by the extension of outputURL), format, sample rate, channels, bit depth, bit rate and sample rate converter quality. It starts a job that runs inside this server process, writes one new file at outputURL, never touches the source, and removes the partial file if the job fails or is cancelled. A finished file cannot be undone by any tool. The call ends when the job has started, not when it has finished.

            Returns an export id at once.
            """,
        inputSchema: object(
            properties: audioOutputProperties.merging([
                "url": string("Audio file. \(pathHelp)"),
                "outputURL": string(outputHelp),
            ]) { first, _ in first }, required: ["url", "outputURL", "AVFormatIDKey"]),
        annotations: writesNewFile, effect: .create, on: "export job")

    static let renderAudio = Tool(
        name: renderAudioName, title: "Render audio through effects",
        description: """
            Plays an audio file through AVAudioEngine in offline manual-rendering mode, through the effects in the order given, into a new file. Nothing is played aloud. It starts a job that runs inside this server process, writes one new file at outputURL, never touches the source, and removes the partial file if the job fails or is cancelled. A finished file cannot be undone by any tool. The call ends when the job has started, not when it has finished.

            Returns an export id at once. The output length is the source length divided by the product of the timePitch and varispeed rates, plus tailSeconds.
            """,
        inputSchema: object(
            properties: audioFormatProperties.merging([
                "url": string("Audio file. \(pathHelp)"),
                "outputURL": string(outputHelp),
                "tailSeconds": number("Seconds added after the source ends.", minimum: 0, maximum: 60, default: 0),
                "effects": array(
                    "Effects in signal order.",
                    items: .object([
                        "type": .string("object"),
                        "description": .string("One effect. type is timePitch, varispeed, equalizer, reverb, delay or distortion; the other members depend on it: timePitch rate and pitch; varispeed rate; equalizer globalGain and bands [{filterType, frequency, bandwidth, gain}]; reverb preset and wetDryMix; delay delayTime, feedback, lowPassCutoff and wetDryMix; distortion preset, preGain and wetDryMix."),
                        "properties": .object([
                            "type": choice("The effect.", ["timePitch", "varispeed", "equalizer", "reverb", "delay", "distortion"]),
                            "rate": number("Speed factor. timePitch accepts \(timePitchRateRange.lowerBound) to \(timePitchRateRange.upperBound), varispeed \(varispeedRateRange.lowerBound) to \(varispeedRateRange.upperBound); outside its effect's own range a value is refused.", minimum: timePitchRateRange.lowerBound, maximum: timePitchRateRange.upperBound),
                            "pitch": number("Cents.", minimum: pitchRange.lowerBound, maximum: pitchRange.upperBound),
                            "globalGain": number("Equalizer global gain in dB.", minimum: gainRange.lowerBound, maximum: gainRange.upperBound),
                            "bands": array("Equalizer bands.", items: shape(["filterType": choice("AVAudioUnitEQFilterType.", equalizerFilterTypes), "frequency": number("Hz.", minimum: 20, maximum: 20000), "bandwidth": number("Octaves.", minimum: 0.05, maximum: 5), "gain": number("dB.", minimum: gainRange.lowerBound, maximum: gainRange.upperBound)], required: ["filterType", "frequency", "bandwidth", "gain"]), maximum: equalizerBandLimit),
                            "preset": string("Reverb: \(reverbPresets.joined(separator: ", ")). Distortion: \(distortionPresets.joined(separator: ", "))."),
                            "wetDryMix": number("Percent wet.", minimum: 0, maximum: 100),
                            "delayTime": number("Seconds.", minimum: 0, maximum: 2),
                            "feedback": number("Percent.", minimum: -100, maximum: 100),
                            "lowPassCutoff": number("Hz.", minimum: 10, maximum: 20000),
                            "preGain": number("dB.", minimum: -80, maximum: 20),
                        ]),
                        "required": .array([.string("type")]),
                        "additionalProperties": .bool(false),
                    ]), maximum: effectLimit),
            ]) { first, _ in first }, required: ["url", "outputURL", "AVFormatIDKey", "effects"]),
        annotations: writesNewFile, effect: .create, on: "export job")

    static let getExport = Tool(
        name: getExportName, title: "Collect export jobs",
        description: """
            Reads the jobs started by the export, update, convert and render tools in this server process. It changes nothing.

            Returns \(defaultExportLimit) jobs to a page, newest first, or one job with exportID. A job holds exportID, name (the output file's name), tool, outputURL, state (pending, waiting, exporting, completed, failed or cancelled), progress from 0 to 1, seconds since it started and ended, the result (outputURL and bytes) when completed, and the reason when failed. At most \(ExportJobs.retained) jobs are kept: a new one replaces the oldest finished one, and when all are still running a new one is refused. Jobs end with the server process.
            """,
        inputSchema: object(
            properties: [
                "exportID": string("The exportID a job tool returned: the path of the job's output file. With it the one job comes back, and a long failure reason is read in windows with character_offset and max_characters; limit and offset are then refused."),
                "limit": limit("jobs", exportLimitRange, defaultExportLimit),
                "offset": offset("jobs"),
                "character_offset": integer("With exportID: how many characters of the failure reason to skip.", minimum: characterOffsetRange.lowerBound, maximum: characterOffsetRange.upperBound, default: 0, moves: true),
                "max_characters": integer("With exportID: how many characters of the failure reason one window holds.", minimum: windowRange.lowerBound, maximum: windowRange.upperBound, default: defaultWindow, moves: true),
            ]),
        annotations: readOnly, effect: .read, on: "export job")

    static let cancelExport = Tool(
        name: cancelExportName, title: "Cancel an export job",
        description: """
            Cancels a running job with Task.cancel() and waits for it to stop. It deletes the partial output file the job created, and that cannot be undone. A job that already finished is left as it is.

            Returns the job: exportID, name (the output file's name), tool, outputURL, state (cancelled, or completed or failed when it had already ended), progress from 0 to 1, secondsSinceStart, secondsSinceEnd once it has ended, the result (outputURL and bytes) when it had completed, and error when it had failed.

            Refuses, changing nothing, a call without confirm=true, a job whose present name differs from expected_name, and an exportID that no job has: jobs exist only in the running server process, so none survives a restart.
            """,
        inputSchema: object(
            properties: [
                "exportID": string("The exportID media_get_export or the tool that started the job returned: the path of the job's output file."),
                "expected_name": string("The file name of the job's output file as you believe it to be, such as clip-small.mp4. The job is stopped only when its present name is the same, ignoring letter case and surrounding spaces; otherwise nothing is changed and both names are returned."),
                "confirm": boolean("Must be true: stopping the job deletes the partial output file it was writing, which cannot be undone.", default: false),
            ], required: ["exportID", "expected_name", "confirm"]),
        annotations: removesPartialFile, effect: .update, on: "export job")

    static let playAudio = Tool(
        name: playAudioName, title: "Play an audio file aloud",
        description: """
            Plays an audio file through this Mac's speakers with AVAudioPlayer. It is audible to whoever is at the machine. One file plays at a time: a new call stops the one playing. Playback ends when the server process ends.

            Returns a sentence naming the file, then isPlaying, currentTime (seconds), duration (seconds), volume (0 to 1), numberOfChannels and url of the file.

            Refuses a currentTime at or past the file's duration.
            """,
        inputSchema: object(
            properties: [
                "url": string("Audio file. \(pathHelp)"),
                "volume": number("Volume.", minimum: volumeRange.lowerBound, maximum: volumeRange.upperBound, default: 1, moves: true),
                "pan": number("Pan, negative to the left and positive to the right.", minimum: panRange.lowerBound, maximum: panRange.upperBound, default: 0, moves: true),
                "rate": number("Playback rate.", minimum: rateRange.lowerBound, maximum: rateRange.upperBound, default: 1, moves: true),
                "numberOfLoops": integer("Extra repeats; -1 repeats until stopped.", minimum: loopsRange.lowerBound, maximum: loopsRange.upperBound, default: 0, moves: true),
                "currentTime": number("Start position in seconds.", minimum: positionRange.lowerBound, maximum: positionRange.upperBound, moves: true),
            ], required: ["url"]),
        annotations: audible, effect: .update, on: "audio playback")

    static let controlPlayback = Tool(
        name: controlPlaybackName, title: "Control audio playback",
        description: """
            Changes the audio that media_play_audio started: pause, stop and unload, play to resume, status, setVolume with a fade, or setCurrentTime. Volume and position changes are audible.

            Returns a sentence naming the file and the action, then isPlaying, currentTime (seconds), duration (seconds), volume (0 to 1), numberOfChannels and url of the file.

            Refuses when nothing has been started in this server process, and a currentTime at or past the file's duration.
            """,
        inputSchema: object(
            properties: [
                "action": choice("What to do.", playbackActions),
                "volume": number("For setVolume, the new volume.", minimum: volumeRange.lowerBound, maximum: volumeRange.upperBound, moves: true),
                "fadeDuration": number("For setVolume, seconds over which to change.", minimum: fadeDurationRange.lowerBound, maximum: fadeDurationRange.upperBound, default: 0, moves: true),
                "currentTime": number("For setCurrentTime, seconds.", minimum: positionRange.lowerBound, maximum: positionRange.upperBound, moves: true),
            ], required: ["action"]),
        annotations: audible, effect: .update, on: "audio playback")
}
