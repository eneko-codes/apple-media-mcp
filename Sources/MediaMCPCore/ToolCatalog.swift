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

    private static func integer(
        _ description: String, minimum: Int, maximum: Int, default def: Int? = nil
    ) -> Value {
        var fields: [String: Value] = [
            "type": .string("integer"), "description": .string(description),
            "minimum": .int(minimum), "maximum": .int(maximum),
        ]
        if let def { fields["default"] = .int(def) }
        return .object(fields)
    }

    private static func number(
        _ description: String, minimum: Double? = nil, maximum: Double? = nil, default def: Double? = nil
    ) -> Value {
        var fields: [String: Value] = ["type": .string("number"), "description": .string(description)]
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
            "timescale": integer("Units per second.", minimum: 1, maximum: Int(Int32.max)),
        ], required: ["value", "timescale"],
        description: "A CMTime: seconds = value / timescale.")

    private static let timeRangeShape = shape(
        ["start": timeShape, "duration": timeShape], required: ["start", "duration"],
        description: "A CMTimeRange.")

    private static let metadataShape = shape(
        [
            "identifier": string("Metadata identifier in the form keySpace/key."),
            "value": .object(["description": .string("Text, or a number for a numeric item.")]),
            "extendedLanguageTag": string("BCP 47 language tag of the item."),
        ], required: ["identifier", "value"])

    private static let pathHelp = "Absolute path, or one starting with ~."

    private static let outputHelp = "Path in ~/Downloads of the new file to write."

    private static let readOnly = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)
    private static let writesNewFile = Tool.Annotations(
        readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false)
    private static let removesPartialFile = Tool.Annotations(
        readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false)
    private static let audible = Tool.Annotations(
        readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false)

    private static func limit(_ things: String, _ range: ClosedRange<Int>, _ fallback: Int) -> Value {
        integer("Number of \(things) to return.", minimum: range.lowerBound, maximum: range.upperBound, default: fallback)
    }

    private static func offset(_ things: String) -> Value {
        integer("Number of \(things) to skip.", minimum: offsetRange.lowerBound, maximum: offsetRange.upperBound, default: 0)
    }

    private static func wholeItem(_ things: String, field: String) -> [String: Value] {
        [
            "item": integer("Number from 1 of the one of the \(things) whose \(field) to read whole.", minimum: 1, maximum: offsetRange.upperBound),
            "character_offset": integer("Characters of the \(field) to skip.", minimum: characterOffsetRange.lowerBound, maximum: characterOffsetRange.upperBound, default: 0),
            "max_characters": integer("Characters of the \(field) to return.", minimum: windowRange.lowerBound, maximum: windowRange.upperBound, default: defaultWindow),
        ]
    }

    private static var metadataProperties: [String: Value] {
        [
            "metadata": array(
                "Metadata items that replace the source's; omitted keeps the source's.",
                items: metadataShape, maximum: metadataEntryLimit)
        ]
    }

    private static var exportProperties: [String: Value] {
        var properties: [String: Value] = [
            "presetName": string("Export preset name."),
            "outputFileType": string("File type raw value to write."),
            "metadataItemFilter": choice("Metadata filter; forSharing removes private metadata.", ["forSharing"]),
            "fileLengthLimit": integer("Largest size of the output in bytes.", minimum: 1, maximum: Int.max),
            "shouldOptimizeForNetworkUse": boolean("Put the movie header first.", default: false),
            "canPerformMultiplePassesOverSourceMediaData": boolean("Allow slower, better encoding with several passes.", default: false),
            "audioTrackGroupHandling": choice("Whether to keep alternate audio tracks.", audioTrackGroupHandlings),
        ]
        properties.merge(metadataProperties) { first, _ in first }
        return properties
    }

    static let status = Tool(
        name: statusName, title: "Media scope and capabilities",
        description: "Reports the folders this server reads and writes and the media types and export presets this Mac supports.",
        inputSchema: object(properties: [:]), annotations: readOnly, effect: .read, on: "folder")

    static let getAsset = Tool(
        name: getAssetName, title: "Get an asset and its tracks",
        description: "Loads one audio or video file and lists its properties and tracks.",
        inputSchema: object(
            properties: [
                "url": string("File to load. \(pathHelp)"),
                "limit": limit("tracks", trackLimitRange, defaultTrackLimit),
                "offset": offset("tracks"),
            ], required: ["url"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let listMetadata = Tool(
        name: listMetadataName, title: "List an asset's metadata",
        description: "Lists the metadata items of one media file or of one of its tracks.",
        inputSchema: object(
            properties: [
                "url": string("File to read. \(pathHelp)"),
                "format": string("Metadata format raw value."),
                "trackID": integer("Track ID whose metadata to read instead of the file's.", minimum: trackIDRange.lowerBound, maximum: trackIDRange.upperBound),
                "limit": limit("items", metadataLimitRange, defaultMetadataLimit),
                "offset": offset("items"),
            ].merging(wholeItem("metadata items", field: "value")) { first, _ in first }, required: ["url"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let listChapters = Tool(
        name: listChaptersName, title: "List an asset's chapters",
        description: "Lists the chapters of one media file for a locale.",
        inputSchema: object(
            properties: [
                "url": string("File to read. \(pathHelp)"),
                "locale": string("Locale identifier of the chapter titles; omitted, the first one."),
                "limit": limit("chapters", chapterLimitRange, defaultChapterLimit),
                "offset": offset("chapters"),
            ].merging(wholeItem("chapters", field: "title")) { first, _ in first }, required: ["url"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let listMediaSelection = Tool(
        name: listMediaSelectionName, title: "List audio, subtitle and visual options",
        description: "Lists the alternate audio, subtitle or video options of one media file.",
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
        description: "Reads the captions of one caption track of a media file.",
        inputSchema: object(
            properties: [
                "url": string("File to read. \(pathHelp)"),
                "trackID": integer("Track ID of the caption track.", minimum: trackIDRange.lowerBound, maximum: trackIDRange.upperBound),
                "timeRange": timeRangeShape,
                "limit": limit("captions", captionLimitRange, defaultCaptionLimit),
                "offset": offset("captions"),
            ].merging(wholeItem("captions", field: "text")) { first, _ in first }, required: ["url", "trackID"]),
        annotations: readOnly, effect: .read, on: "media file")

    private static func imageProperties() -> [String: Value] {
        [
            "maximumSize": shape(
                [
                    "width": number("Largest width in pixels.", minimum: imageSizeRange.lowerBound, maximum: imageSizeRange.upperBound),
                    "height": number("Largest height in pixels.", minimum: imageSizeRange.lowerBound, maximum: imageSizeRange.upperBound),
                ], required: ["width", "height"],
                description: "Largest size of the image; its aspect ratio is kept."),
            "appliesPreferredTrackTransform": boolean("Rotate the image as the track is displayed.", default: true),
            "apertureMode": choice("Aperture mode.", apertureModes),
            "requestedTimeToleranceBefore": shape(["value": integer("Numerator.", minimum: 0, maximum: Int.max), "timescale": integer("Units per second.", minimum: 1, maximum: Int(Int32.max))], required: ["value", "timescale"], description: "Time the frame may lie before the requested time."),
            "requestedTimeToleranceAfter": timeShape,
            "dynamicRangePolicy": choice("Whether to convert HDR to SDR or keep the source's range.", dynamicRangePolicies),
        ]
    }

    static let generateImage = Tool(
        name: generateImageName, title: "Generate one frame as an image",
        description: "Decodes the video frame at one time into an image to look at.",
        inputSchema: object(
            properties: [
                "url": string("Video file. \(pathHelp)"),
                "time": timeShape,
            ].merging(imageProperties()) { first, _ in first }, required: ["url", "time"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let saveImages = Tool(
        name: saveImagesName, title: "Save frames as image files",
        description: "Decodes video frames at the given times and saves each as a new image file in a folder under Downloads.",
        inputSchema: object(
            properties: [
                "url": string("Video file. \(pathHelp)"),
                "times": array("Times to decode, in the order they are numbered.", items: timeShape, maximum: imageBatchLimit),
                "outputDirectory": string("Folder in ~/Downloads for the image files; created when missing."),
                "format": choice("Image file format.", imageFormats),
            ].merging(imageProperties()) { first, _ in first }, required: ["url", "times", "outputDirectory"]),
        annotations: writesNewFile, effect: .create, on: "image file")

    static let listExportPresets = Tool(
        name: listExportPresetsName, title: "List export presets for an asset",
        description: "Lists the export presets with their compatibility with one media file.",
        inputSchema: object(
            properties: [
                "url": string("File to check. \(pathHelp)"),
                "presetName": string("Preset to describe in detail."),
                "outputFileType": string("File type raw value to test compatibility with."),
                "limit": limit("presets", presetLimitRange, defaultPresetLimit),
                "offset": offset("presets"),
            ], required: ["url"]),
        annotations: readOnly, effect: .read, on: "media file")

    static let exportAsset = Tool(
        name: exportAssetName, title: "Export an asset to a new file",
        description: "Starts a job that exports a media file, or part of it, to a new file in Downloads.",
        inputSchema: object(
            properties: exportProperties.merging([
                "url": string("File to export. \(pathHelp)"),
                "outputURL": string(outputHelp),
                "timeRange": timeRangeShape,
            ]) { first, _ in first }, required: ["url", "outputURL", "presetName", "outputFileType"]),
        annotations: writesNewFile, effect: .create, on: "export job")

    static let exportComposition = Tool(
        name: exportCompositionName, title: "Compose several files and export",
        description: "Starts a job that joins, retimes and mixes segments of media files into a new file in Downloads.",
        inputSchema: object(
            properties: exportProperties.merging([
                "outputURL": string(outputHelp),
                "segments": array(
                    "Segments to place, in the order inserted.",
                    items: shape(
                        [
                            "url": string("Source file. \(pathHelp)"),
                            "timeRange": timeRangeShape,
                            "at": timeShape,
                        ], required: ["url", "timeRange", "at"]),
                    maximum: segmentLimit),
                "scaleTimeRanges": array(
                    "Ranges to retime so they play over the given duration.",
                    items: shape(["timeRange": timeRangeShape, "duration": timeShape], required: ["timeRange", "duration"]),
                    maximum: editLimit),
                "inputParameters": array(
                    "Volume settings per audio track.",
                    items: shape(
                        [
                            "audioTrackIndex": integer("Audio track of the composition, counted from 0.", minimum: 0, maximum: 1000),
                            "volumes": array("Volume points.", items: shape(["at": timeShape, "volume": number("Volume.", minimum: 0, maximum: 100)], required: ["at", "volume"]), maximum: editLimit),
                            "volumeRamps": array("Volume ramps.", items: shape(["fromStartVolume": number("Start volume.", minimum: 0, maximum: 100), "toEndVolume": number("End volume.", minimum: 0, maximum: 100), "timeRange": timeRangeShape], required: ["fromStartVolume", "toEndVolume", "timeRange"]), maximum: editLimit),
                            "audioTimePitchAlgorithm": choice("Pitch algorithm for this track.", audioTimePitchAlgorithms),
                        ], required: ["audioTrackIndex"]),
                    maximum: editLimit),
                "videoComposition": shape(
                    [
                        "renderSize": shape(["width": number("Pixels.", minimum: 1, maximum: 16384), "height": number("Pixels.", minimum: 1, maximum: 16384)], required: ["width", "height"], description: "Size of the output frame in pixels."),
                        "frameDuration": timeShape,
                        "colorPrimaries": choice("Color primaries.", colorPrimaries),
                        "colorTransferFunction": choice("Color transfer function.", colorTransferFunctions),
                        "colorYCbCrMatrix": choice("Color YCbCr matrix.", colorYCbCrMatrices),
                        "layerInstructions": array(
                            "One per video track to show, first on top.",
                            items: shape(
                                [
                                    "videoTrackIndex": integer("Video track of the composition, counted from 0.", minimum: 0, maximum: 1000),
                                    "cropRectangles": array("Crop rectangles over time.", items: shape(["at": timeShape, "rectangle": shape(["x": number("x"), "y": number("y"), "width": number("width"), "height": number("height")], required: ["x", "y", "width", "height"], description: "Crop rectangle in pixels of the source track.")], required: ["at", "rectangle"]), maximum: editLimit),
                                    "transforms": array("Transforms over time.", items: shape(["at": timeShape, "transform": shape(["a": number("a"), "b": number("b"), "c": number("c"), "d": number("d"), "tx": number("tx"), "ty": number("ty")], required: ["a", "b", "c", "d", "tx", "ty"], description: "Affine transform: a, b, c, d matrix and tx, ty translation in pixels.")], required: ["at", "transform"]), maximum: editLimit),
                                    "opacities": array("Opacities over time.", items: shape(["at": timeShape, "opacity": number("Opacity.", minimum: 0, maximum: 1)], required: ["at", "opacity"]), maximum: editLimit),
                                ], required: ["videoTrackIndex"]),
                            maximum: 16),
                    ], required: ["renderSize", "frameDuration", "layerInstructions"],
                    description: "Video layout: output size, frame duration, colors and layer instructions."),
            ]) { first, _ in first }, required: ["outputURL", "segments", "presetName", "outputFileType"]),
        annotations: writesNewFile, effect: .create, on: "export job")

    static let updateMovie = Tool(
        name: updateMovieName, title: "Rewrite a movie's metadata and track settings",
        description: "Starts a job that copies a QuickTime movie to a new file in Downloads with changed metadata and track settings.",
        inputSchema: object(
            properties: metadataProperties.merging([
                "url": string("Movie to copy. \(pathHelp)"),
                "outputURL": string(outputHelp),
                "tracks": array(
                    "Changes per track.",
                    items: shape(
                        [
                            "trackID": integer("Track ID.", minimum: 1, maximum: trackIDRange.upperBound),
                            "metadata": array("Replaces the track's metadata.", items: metadataShape, maximum: metadataEntryLimit),
                            "preferredTransform": shape(["a": number("a"), "b": number("b"), "c": number("c"), "d": number("d"), "tx": number("tx"), "ty": number("ty")], required: ["a", "b", "c", "d", "tx", "ty"], description: "Affine transform: a, b, c, d matrix and tx, ty translation in pixels."),
                            "isEnabled": boolean("Whether the track is enabled.", default: true),
                            "alternateGroupID": integer("Tracks of one group are alternates; 0 is none.", minimum: 0, maximum: 65535),
                            "extendedLanguageTag": string("BCP 47 language tag."),
                            "associations": array("Track associations.", items: shape(["toTrackID": integer("The associated track.", minimum: 1, maximum: trackIDRange.upperBound), "type": choice("Association type.", trackAssociationTypes)], required: ["toTrackID", "type"]), maximum: 16),
                        ], required: ["trackID"]),
                    maximum: trackUpdateLimit),
            ]) { first, _ in first }, required: ["url", "outputURL"]),
        annotations: writesNewFile, effect: .create, on: "export job")

    static let writeCaptions = Tool(
        name: writeCaptionsName, title: "Write a Scenarist closed caption file",
        description: "Writes captions to a new Scenarist closed caption file in Downloads.",
        inputSchema: object(
            properties: [
                "outputURL": string(outputHelp),
                "fileType": choice("Caption file type.", captionFileTypes),
                "captions": array("Captions in start order.", items: shape(["text": string("Caption text."), "timeRange": timeRangeShape], required: ["text", "timeRange"]), maximum: captionEntryLimit),
            ], required: ["outputURL", "fileType", "captions"]),
        annotations: writesNewFile, effect: .create, on: "caption file")

    private static var audioOutputProperties: [String: Value] {
        var properties = audioFormatProperties
        properties["AVSampleRateConverterAlgorithmKey"] = choice("Sample rate converter algorithm.", sampleRateConverterAlgorithms)
        properties["downmix"] = boolean("Mix channels down when reducing channels.", default: false)
        properties["dither"] = boolean("Dither when writing 16-bit linearPCM.", default: false)
        return properties
    }

    private static var audioFormatProperties: [String: Value] {
        [
            "AVFormatIDKey": choice("Output audio format; the container follows the extension of outputURL.", audioFormatIDs),
            "AVSampleRateKey": number("Output sample rate in Hz; omitted, the source's.", minimum: 8000, maximum: 384000),
            "AVNumberOfChannelsKey": integer("Output channel count; omitted, the source's.", minimum: 1, maximum: 8),
            "AVLinearPCMBitDepthKey": .object(["type": .string("integer"), "description": .string("Bit depth for linearPCM."), "enum": .array([8, 16, 24, 32].map { .int($0) })]),
            "AVLinearPCMIsFloatKey": boolean("Floating point samples, for 32-bit linearPCM.", default: false),
            "AVEncoderBitRateKey": integer("Bit rate in bits per second for a compressed format.", minimum: 8000, maximum: 3_000_000),
            "AVEncoderBitRateStrategyKey": choice("Bit rate strategy for a compressed format.", bitRateStrategies),
        ]
    }

    static let convertAudio = Tool(
        name: convertAudioName, title: "Convert an audio file",
        description: "Starts a job that converts an audio file to another format in a new file in Downloads.",
        inputSchema: object(
            properties: audioOutputProperties.merging([
                "url": string("Audio file. \(pathHelp)"),
                "outputURL": string(outputHelp),
            ]) { first, _ in first }, required: ["url", "outputURL", "AVFormatIDKey"]),
        annotations: writesNewFile, effect: .create, on: "export job")

    static let renderAudio = Tool(
        name: renderAudioName, title: "Render audio through effects",
        description: "Starts a job that renders an audio file through effects into a new file in Downloads.",
        inputSchema: object(
            properties: audioFormatProperties.merging([
                "url": string("Audio file. \(pathHelp)"),
                "outputURL": string(outputHelp),
                "tailSeconds": number("Seconds added after the source ends.", minimum: 0, maximum: 60, default: 0),
                "effects": array(
                    "Effects in signal order.",
                    items: .object([
                        "type": .string("object"),
                        "description": .string("One effect of the given type."),
                        "properties": .object([
                            "type": choice("The effect.", ["timePitch", "varispeed", "equalizer", "reverb", "delay", "distortion"]),
                            "rate": number("Speed factor of timePitch or varispeed.", minimum: timePitchRateRange.lowerBound, maximum: timePitchRateRange.upperBound),
                            "pitch": number("Cents.", minimum: pitchRange.lowerBound, maximum: pitchRange.upperBound),
                            "globalGain": number("Equalizer global gain in dB.", minimum: gainRange.lowerBound, maximum: gainRange.upperBound),
                            "bands": array("Equalizer bands.", items: shape(["filterType": choice("Filter type.", equalizerFilterTypes), "frequency": number("Hz.", minimum: 20, maximum: 20000), "bandwidth": number("Octaves.", minimum: 0.05, maximum: 5), "gain": number("dB.", minimum: gainRange.lowerBound, maximum: gainRange.upperBound)], required: ["filterType", "frequency", "bandwidth", "gain"]), maximum: equalizerBandLimit),
                            "preset": string("Reverb or distortion preset."),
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
        description: "Lists the export jobs started since this server began, or reports one job.",
        inputSchema: object(
            properties: [
                "exportID": string("Export ID of one job: the path of its output file."),
                "limit": limit("jobs", exportLimitRange, defaultExportLimit),
                "offset": offset("jobs"),
                "character_offset": integer("Characters of the failure reason to skip.", minimum: characterOffsetRange.lowerBound, maximum: characterOffsetRange.upperBound, default: 0),
                "max_characters": integer("Characters of the failure reason to return.", minimum: windowRange.lowerBound, maximum: windowRange.upperBound, default: defaultWindow),
            ]),
        annotations: readOnly, effect: .read, on: "export job")

    static let cancelExport = Tool(
        name: cancelExportName, title: "Cancel an export job",
        description: "Cancels a running export job and deletes the partial file it was writing.",
        inputSchema: object(
            properties: [
                "exportID": string("Export ID of the job: the path of its output file."),
                "expected_name": string("File name of the job's output file."),
                "confirm": boolean("Must be true to delete the partial output file.", default: false),
            ], required: ["exportID", "expected_name", "confirm"]),
        annotations: removesPartialFile, effect: .update, on: "export job")

    static let playAudio = Tool(
        name: playAudioName, title: "Play an audio file aloud",
        description: "Plays an audio file aloud on this Mac.",
        inputSchema: object(
            properties: [
                "url": string("Audio file. \(pathHelp)"),
                "volume": number("Volume.", minimum: volumeRange.lowerBound, maximum: volumeRange.upperBound, default: 1),
                "pan": number("Pan, negative to the left and positive to the right.", minimum: panRange.lowerBound, maximum: panRange.upperBound, default: 0),
                "rate": number("Playback rate.", minimum: rateRange.lowerBound, maximum: rateRange.upperBound, default: 1),
                "numberOfLoops": integer("Extra repeats; -1 repeats until stopped.", minimum: loopsRange.lowerBound, maximum: loopsRange.upperBound, default: 0),
                "currentTime": number("Start position in seconds.", minimum: positionRange.lowerBound, maximum: positionRange.upperBound),
            ], required: ["url"]),
        annotations: audible, effect: .update, on: "audio playback")

    static let controlPlayback = Tool(
        name: controlPlaybackName, title: "Control audio playback",
        description: "Pauses, resumes, stops, seeks or changes the volume of the audio being played.",
        inputSchema: object(
            properties: [
                "action": choice("What to do.", playbackActions),
                "volume": number("New volume, for setVolume.", minimum: volumeRange.lowerBound, maximum: volumeRange.upperBound),
                "fadeDuration": number("Seconds over which the volume changes, for setVolume.", minimum: fadeDurationRange.lowerBound, maximum: fadeDurationRange.upperBound, default: 0),
                "currentTime": number("Position in seconds, for setCurrentTime.", minimum: positionRange.lowerBound, maximum: positionRange.upperBound),
            ], required: ["action"]),
        annotations: audible, effect: .update, on: "audio playback")
}
