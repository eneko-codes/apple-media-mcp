import Foundation

public struct CanonicalPath: Sendable, Equatable {
    public let path: String

    public init(path: String) {
        self.path = path
    }
}

public enum FolderState: String, Sendable, Equatable {
    case reachable
    case missing
    case macOSRefused
    case modeRefused
}

public struct MediaTime: Sendable, Equatable {
    public let value: Int64
    public let timescale: Int32

    public init(value: Int64, timescale: Int32) {
        self.value = value
        self.timescale = timescale
    }

    public var seconds: Double { Double(value) / Double(timescale) }

    public var rational: Rational { Rational(numerator: Int128(value), denominator: Int128(timescale)) }

    public var json: Value {
        .object(["value": .int(Int(value)), "timescale": .int(Int(timescale))])
    }
}

public struct Rational: Sendable, Equatable, Comparable {
    public let numerator: Int128
    public let denominator: Int128

    public static func < (first: Rational, second: Rational) -> Bool {
        first.numerator * second.denominator < second.numerator * first.denominator
    }

    public static func == (first: Rational, second: Rational) -> Bool {
        first.numerator * second.denominator == second.numerator * first.denominator
    }

    public static func + (first: Rational, second: Rational) -> Rational {
        Rational(
            numerator: first.numerator * second.denominator + second.numerator * first.denominator,
            denominator: first.denominator * second.denominator)
    }
}

public struct MediaTimeRange: Sendable, Equatable {
    public let start: MediaTime
    public let duration: MediaTime

    public init(start: MediaTime, duration: MediaTime) {
        self.start = start
        self.duration = duration
    }

    public var end: Rational { start.rational + duration.rational }

    public var json: Value {
        .object(["start": start.json, "duration": duration.json])
    }
}

public struct MediaSize: Sendable, Equatable {
    public let width: Double
    public let height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

public struct AffineTransformValues: Sendable, Equatable {
    public let a: Double
    public let b: Double
    public let c: Double
    public let d: Double
    public let tx: Double
    public let ty: Double

    public init(a: Double, b: Double, c: Double, d: Double, tx: Double, ty: Double) {
        self.a = a
        self.b = b
        self.c = c
        self.d = d
        self.tx = tx
        self.ty = ty
    }
}

public struct MediaRectangle: Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public enum MetadataInputValue: Sendable, Equatable {
    case string(String)
    case integer(Int)
    case double(Double)
}

public struct MetadataInput: Sendable, Equatable {
    public let identifier: String
    public let value: MetadataInputValue
    public let extendedLanguageTag: String?

    public init(identifier: String, value: MetadataInputValue, extendedLanguageTag: String? = nil) {
        self.identifier = identifier
        self.value = value
        self.extendedLanguageTag = extendedLanguageTag
    }
}

public struct ImageRequest: Sendable, Equatable {
    public var maximumSize: MediaSize?
    public var appliesPreferredTrackTransform: Bool
    public var apertureMode: String?
    public var requestedTimeToleranceBefore: MediaTime?
    public var requestedTimeToleranceAfter: MediaTime?
    public var dynamicRangePolicy: String?

    public init(
        maximumSize: MediaSize? = nil, appliesPreferredTrackTransform: Bool = true,
        apertureMode: String? = nil, requestedTimeToleranceBefore: MediaTime? = nil,
        requestedTimeToleranceAfter: MediaTime? = nil, dynamicRangePolicy: String? = nil
    ) {
        self.maximumSize = maximumSize
        self.appliesPreferredTrackTransform = appliesPreferredTrackTransform
        self.apertureMode = apertureMode
        self.requestedTimeToleranceBefore = requestedTimeToleranceBefore
        self.requestedTimeToleranceAfter = requestedTimeToleranceAfter
        self.dynamicRangePolicy = dynamicRangePolicy
    }
}

public struct GeneratedImage: Sendable, Equatable {
    public let data: Data
    public let mimeType: String
    public let width: Int
    public let height: Int
    public let actualTime: MediaTime

    public init(data: Data, mimeType: String, width: Int, height: Int, actualTime: MediaTime) {
        self.data = data
        self.mimeType = mimeType
        self.width = width
        self.height = height
        self.actualTime = actualTime
    }
}

public struct ImageBatch: Sendable, Equatable {
    public let written: [Value]
    public let failed: [Value]
    public let notAttempted: Int

    public init(written: [Value], failed: [Value], notAttempted: Int) {
        self.written = written
        self.failed = failed
        self.notAttempted = notAttempted
    }
}

public struct ExportRequest: Sendable, Equatable {
    public var presetName: String
    public var outputFileType: String
    public var timeRange: MediaTimeRange?
    public var metadata: [MetadataInput]?
    public var metadataItemFilterForSharing: Bool
    public var fileLengthLimit: Int?
    public var shouldOptimizeForNetworkUse: Bool
    public var canPerformMultiplePassesOverSourceMediaData: Bool
    public var audioTrackGroupHandling: String?

    public init(
        presetName: String, outputFileType: String, timeRange: MediaTimeRange? = nil,
        metadata: [MetadataInput]? = nil, metadataItemFilterForSharing: Bool = false,
        fileLengthLimit: Int? = nil, shouldOptimizeForNetworkUse: Bool = false,
        canPerformMultiplePassesOverSourceMediaData: Bool = false,
        audioTrackGroupHandling: String? = nil
    ) {
        self.presetName = presetName
        self.outputFileType = outputFileType
        self.timeRange = timeRange
        self.metadata = metadata
        self.metadataItemFilterForSharing = metadataItemFilterForSharing
        self.fileLengthLimit = fileLengthLimit
        self.shouldOptimizeForNetworkUse = shouldOptimizeForNetworkUse
        self.canPerformMultiplePassesOverSourceMediaData = canPerformMultiplePassesOverSourceMediaData
        self.audioTrackGroupHandling = audioTrackGroupHandling
    }
}

public struct CompositionSegment: Sendable, Equatable {
    public let path: ScopedPath
    public let timeRange: MediaTimeRange
    public let at: MediaTime
}

public struct CompositionScale: Sendable, Equatable {
    public let timeRange: MediaTimeRange
    public let duration: MediaTime
}

public struct VolumeSetting: Sendable, Equatable {
    public let at: MediaTime
    public let volume: Double
}

public struct VolumeRamp: Sendable, Equatable {
    public let fromStartVolume: Double
    public let toEndVolume: Double
    public let timeRange: MediaTimeRange
}

public struct AudioTrackParameters: Sendable, Equatable {
    public let audioTrackIndex: Int
    public let volumes: [VolumeSetting]
    public let ramps: [VolumeRamp]
    public let audioTimePitchAlgorithm: String?
}

public struct CropSetting: Sendable, Equatable {
    public let at: MediaTime
    public let rectangle: MediaRectangle
}

public struct TransformSetting: Sendable, Equatable {
    public let at: MediaTime
    public let transform: AffineTransformValues
}

public struct OpacitySetting: Sendable, Equatable {
    public let at: MediaTime
    public let opacity: Double
}

public struct LayerInstruction: Sendable, Equatable {
    public let videoTrackIndex: Int
    public let crops: [CropSetting]
    public let transforms: [TransformSetting]
    public let opacities: [OpacitySetting]
}

public struct VideoCompositionRequest: Sendable, Equatable {
    public let renderSize: MediaSize
    public let frameDuration: MediaTime
    public let colorPrimaries: String?
    public let colorTransferFunction: String?
    public let colorYCbCrMatrix: String?
    public let layerInstructions: [LayerInstruction]
}

public struct CompositionRequest: Sendable, Equatable {
    public let segments: [CompositionSegment]
    public let scales: [CompositionScale]
    public let audioParameters: [AudioTrackParameters]
    public let video: VideoCompositionRequest?
    public let export: ExportRequest
}

public struct TrackAssociationInput: Sendable, Equatable {
    public let toTrackID: Int
    public let type: String
}

public struct MovieTrackUpdate: Sendable, Equatable {
    public let trackID: Int
    public let metadata: [MetadataInput]?
    public let preferredTransform: AffineTransformValues?
    public let isEnabled: Bool?
    public let alternateGroupID: Int?
    public let extendedLanguageTag: String?
    public let associations: [TrackAssociationInput]
}

public struct MovieUpdateRequest: Sendable, Equatable {
    public let metadata: [MetadataInput]?
    public let tracks: [MovieTrackUpdate]
}

public struct CaptionInput: Sendable, Equatable {
    public let text: String
    public let timeRange: MediaTimeRange
}

public struct CaptionWriteRequest: Sendable, Equatable {
    public let fileType: String
    public let captions: [CaptionInput]
}

public struct AudioConversionRequest: Sendable, Equatable {
    public var formatID: String
    public var sampleRate: Double?
    public var numberOfChannels: Int?
    public var linearPCMBitDepth: Int?
    public var linearPCMIsFloat: Bool?
    public var bitRate: Int?
    public var bitRateStrategy: String?
    public var sampleRateConverterAlgorithm: String?
    public var downmix: Bool
    public var dither: Bool
}

public enum AudioEffect: Sendable, Equatable {
    case timePitch(rate: Double, pitch: Double)
    case varispeed(rate: Double)
    case equalizer(bands: [EqualizerBand], globalGain: Double)
    case reverb(preset: String, wetDryMix: Double)
    case delay(delayTime: Double, feedback: Double, lowPassCutoff: Double, wetDryMix: Double)
    case distortion(preset: String, preGain: Double, wetDryMix: Double)
}

public struct EqualizerBand: Sendable, Equatable {
    public let filterType: String
    public let frequency: Double
    public let bandwidth: Double
    public let gain: Double
}

public struct AudioRenderRequest: Sendable, Equatable {
    public let effects: [AudioEffect]
    public let tailSeconds: Double
    public let outputSettings: AudioConversionRequest
}

public struct PlaybackRequest: Sendable, Equatable {
    public let volume: Double
    public let pan: Double
    public let rate: Double
    public let numberOfLoops: Int
    public let currentTime: Double?
}

public enum PlaybackAction: String, Sendable, Equatable {
    case pause
    case stop
    case play
    case status
    case setVolume
    case setCurrentTime
}

public struct PlaybackControl: Sendable, Equatable {
    public let action: PlaybackAction
    public let volume: Double?
    public let fadeDuration: Double
    public let currentTime: Double?
}

public struct PreparedJob: Sendable {
    public let output: WriteScopedPath
    public let work: @Sendable (JobReporter) async throws -> Value

    public init(
        output: WriteScopedPath, work: @escaping @Sendable (JobReporter) async throws -> Value
    ) {
        self.output = output
        self.work = work
    }
}
