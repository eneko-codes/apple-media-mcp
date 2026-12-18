import AVFoundation
import CoreMedia
import Foundation

extension SystemMediaStore {

    static func metadataItems(_ inputs: [MetadataInput], argument: String = "metadata") throws -> [AVMetadataItem] {
        try inputs.enumerated().map { index, input in
            let identifier = AVMetadataIdentifier(rawValue: input.identifier)
            guard input.identifier.split(separator: "/", maxSplits: 1).count == 2,
                AVMetadataItem.keySpace(forIdentifier: identifier) != nil,
                AVMetadataItem.key(forIdentifier: identifier) != nil
            else {
                throw ToolError.badArgument(
                    name: "\(argument)[\(index)].identifier",
                    reason: "'\(ToolStandard.echo(input.identifier))' is not an AVMetadataIdentifier of the form keySpace/key that AVFoundation can resolve")
            }
            if let tag = input.extendedLanguageTag {
                let valid =
                    tag.range(of: "^[A-Za-z]{2,8}(-[A-Za-z0-9]{1,8}){0,6}$", options: .regularExpression) != nil
                guard valid else {
                    throw ToolError.badArgument(
                        name: "\(argument)[\(index)].extendedLanguageTag", reason: "a BCP 47 tag such as en or es-ES was expected")
                }
            }
            let item = AVMutableMetadataItem()
            item.identifier = identifier
            switch input.value {
            case .string(let text):
                item.value = text as NSString
                item.dataType = kCMMetadataBaseDataType_UTF8 as String
            case .integer(let number):
                item.value = NSNumber(value: number)
                item.dataType = kCMMetadataBaseDataType_SInt64 as String
            case .double(let number):
                item.value = NSNumber(value: number)
                item.dataType = kCMMetadataBaseDataType_Float64 as String
            }
            item.extendedLanguageTag = input.extendedLanguageTag
            return item
        }
    }

    static func fileLength(_ path: String) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: path)[.size]) as? NSNumber)?.intValue ?? 0
    }

    static func verifiedResult(_ output: String) throws -> Value {
        let bytes = fileLength(output)
        guard bytes > 0 else {
            throw ToolError.storeFailure("the job finished but no file was written at the output path")
        }
        return .object(["outputURL": .string(output), "bytes": .int(bytes)])
    }

    private func configure(
        _ session: AVAssetExportSession, request: ExportRequest, hasAudioMix: Bool
    ) throws {
        if let metadata = request.metadata { session.metadata = try Self.metadataItems(metadata) }
        if request.metadataItemFilterForSharing { session.metadataItemFilter = .forSharing() }
        if let limit = request.fileLengthLimit { session.fileLengthLimit = Int64(limit) }
        session.shouldOptimizeForNetworkUse = request.shouldOptimizeForNetworkUse
        session.canPerformMultiplePassesOverSourceMediaData = request.canPerformMultiplePassesOverSourceMediaData
        if request.audioTrackGroupHandling == "preserveAlternateTracks" {
            guard !hasAudioMix else {
                throw ToolError.badArgument(name: "audioTrackGroupHandling", reason: "it cannot be combined with an audio mix")
            }
            session.audioTrackGroupHandling = .preserveAlternateTracks
        }
    }

    private func checkedSession(
        for asset: AVAsset, request: ExportRequest, duration: CMTime, path: String
    ) async throws -> AVAssetExportSession {
        guard Self.exportPresets().contains(request.presetName) else {
            throw ToolError.badArgument(
                name: "presetName", reason: "'\(ToolStandard.echo(request.presetName))' is not a preset of this Mac; media_status lists them")
        }
        let fileType = AVFileType(rawValue: request.outputFileType)
        let compatible = await AVAssetExportSession.compatibility(
            ofExportPreset: request.presetName, with: asset, outputFileType: fileType)
        guard compatible, let session = AVAssetExportSession(asset: asset, presetName: request.presetName) else {
            throw ToolError.badArgument(
                name: "presetName", reason: "'\(ToolStandard.echo(request.presetName))' with file type '\(ToolStandard.echo(request.outputFileType))' cannot export this asset; media_list_export_presets lists what can")
        }
        let types = await session.compatibleFileTypes
        guard types.contains(fileType) else {
            throw ToolError.badArgument(
                name: "outputFileType", reason: "\(ToolStandard.echo(request.presetName)) writes: \(ToolError.candidates(types.map(\.rawValue)))")
        }
        if let range = request.timeRange {
            let cm = Self.cmRange(range)
            guard cm.duration.value > 0, CMTimeRangeContainsTimeRange(CMTimeRange(start: .zero, duration: duration), otherRange: cm) else {
                throw ToolError.badArgument(
                    name: "timeRange", reason: "it must have a duration and lie inside the asset's \(Self.seconds(duration) ?? 0) seconds")
            }
            session.timeRange = cm
        }
        return session
    }

    private func run(
        session: Unchecked<AVAssetExportSession>, output: String, type: AVFileType, reporter: JobReporter
    ) async throws -> Value {
        guard !itemExists(output) else { throw ToolError.outputExists(path: output) }
        reporter.claimOutput()
        let observer = Task {
            for await state in session.value.states(updateInterval: 0.5) {
                switch state {
                case .pending: reporter.setPhase("pending")
                case .waiting: reporter.setPhase("waiting")
                case .exporting(let progress): reporter.report(progress.fractionCompleted)
                @unknown default: break
                }
            }
        }
        defer { observer.cancel() }
        do {
            try await session.value.export(to: URL(fileURLWithPath: output), as: type)
        } catch {
            throw translate(error, path: output, writing: true)
        }
        reporter.report(1)
        return try Self.verifiedResult(output)
    }

    public func prepareExport(_ path: ScopedPath, output: WriteScopedPath, request: ExportRequest)
        async throws -> PreparedJob
    {
        let asset = try await readableAsset(path)
        let box: Unchecked<AVAssetExportSession>
        do {
            let (exportable, duration) = try await asset.load(.isExportable, .duration)
            guard exportable else {
                throw ToolError.protectedContent(path: path.path)
            }
            let session = try await checkedSession(for: asset, request: request, duration: duration, path: path.path)
            try configure(session, request: request, hasAudioMix: false)
            box = Unchecked(session)
        } catch {
            throw translate(error, path: path.path)
        }
        let type = AVFileType(rawValue: request.outputFileType)
        return PreparedJob(output: output) { reporter in
            try await run(session: box, output: output.path, type: type, reporter: reporter)
        }
    }

    public func prepareCompositionExport(output: WriteScopedPath, request: CompositionRequest)
        async throws -> PreparedJob
    {
        let composition = AVMutableComposition()
        var assets: [String: AVURLAsset] = [:]
        do {
            for (index, segment) in request.segments.enumerated() {
                let asset: AVURLAsset
                if let known = assets[segment.path.path] {
                    asset = known
                } else {
                    asset = try await readableAsset(segment.path)
                    assets[segment.path.path] = asset
                }
                let (composable, duration) = try await asset.load(.isComposable, .duration)
                guard composable else {
                    throw ToolError.badArgument(name: "segments[\(index)].url", reason: "AVFoundation reports isComposable false for it")
                }
                let range = Self.cmRange(segment.timeRange)
                guard range.duration.value > 0,
                    CMTimeRangeContainsTimeRange(CMTimeRange(start: .zero, duration: duration), otherRange: range)
                else {
                    throw ToolError.badArgument(
                        name: "segments[\(index)].timeRange", reason: "it must have a duration and lie inside the source's \(Self.seconds(duration) ?? 0) seconds")
                }
                try await composition.insertTimeRange(range, of: asset, at: Self.cmTime(segment.at))
            }
            for (index, scale) in request.scales.enumerated() {
                let range = Self.cmRange(scale.timeRange)
                guard range.duration.value > 0, scale.duration.value > 0,
                    CMTimeRangeContainsTimeRange(CMTimeRange(start: .zero, duration: composition.duration), otherRange: range)
                else {
                    throw ToolError.badArgument(name: "scaleTimeRanges[\(index)]", reason: "the range and the new duration must be longer than zero and the range must lie inside the composition")
                }
                composition.scaleTimeRange(range, toDuration: Self.cmTime(scale.duration))
            }
            let final = composition.duration
            guard CMTimeCompare(final, CMTime(value: CMTimeValue(ToolCatalog.compositionSecondsLimit), timescale: 1)) <= 0 else {
                throw ToolError.badArgument(
                    name: "scaleTimeRanges",
                    reason: "the composition would last \(Self.seconds(final) ?? 0) seconds; at most \(ToolCatalog.compositionSecondsLimit) are allowed")
            }
            let audioTracks = try await composition.loadTracks(withMediaType: .audio)
            let videoTracks = try await composition.loadTracks(withMediaType: .video)
            let mix = try Self.audioMix(request.audioParameters, tracks: audioTracks, duration: final)
            let videoComposition = try await Self.videoComposition(request.video, tracks: videoTracks, composition: composition)
            let session = try await checkedSession(for: composition, request: request.export, duration: final, path: output.path)
            try configure(session, request: request.export, hasAudioMix: mix != nil)
            session.audioMix = mix
            session.videoComposition = videoComposition
            let box = Unchecked(session)
            let type = AVFileType(rawValue: request.export.outputFileType)
            return PreparedJob(output: output) { reporter in
                try await run(session: box, output: output.path, type: type, reporter: reporter)
            }
        } catch {
            throw translate(error, path: output.path, writing: true)
        }
    }

    static func audioMix(_ parameters: [AudioTrackParameters], tracks: [AVAssetTrack], duration: CMTime) throws
        -> AVAudioMix?
    {
        guard !parameters.isEmpty else { return nil }
        var inputs: [AVAudioMixInputParameters] = []
        let wholeRange = CMTimeRange(start: .zero, duration: duration)
        for entry in parameters {
            guard entry.audioTrackIndex < tracks.count else {
                throw ToolError.badArgument(name: "inputParameters.audioTrackIndex", reason: "the composition has \(tracks.count) audio tracks")
            }
            let setting = AVMutableAudioMixInputParameters(track: tracks[entry.audioTrackIndex])
            for volume in entry.volumes {
                let time = cmTime(volume.at)
                guard CMTimeCompare(time, duration) <= 0 else {
                    throw ToolError.badArgument(name: "volumes.at", reason: "it lies after the end of the composition")
                }
                setting.setVolume(Float(volume.volume), at: time)
            }
            for ramp in entry.ramps {
                let range = cmRange(ramp.timeRange)
                guard range.duration.value > 0, CMTimeRangeContainsTimeRange(wholeRange, otherRange: range) else {
                    throw ToolError.badArgument(name: "volumeRamps.timeRange", reason: "it must have a duration and lie inside the composition")
                }
                setting.setVolumeRamp(fromStartVolume: Float(ramp.fromStartVolume), toEndVolume: Float(ramp.toEndVolume), timeRange: range)
            }
            switch entry.audioTimePitchAlgorithm {
            case "timeDomain": setting.audioTimePitchAlgorithm = .timeDomain
            case "spectral": setting.audioTimePitchAlgorithm = .spectral
            case "varispeed": setting.audioTimePitchAlgorithm = .varispeed
            default: break
            }
            inputs.append(setting)
        }
        let mix = AVMutableAudioMix()
        mix.inputParameters = inputs
        return mix
    }

    static func videoComposition(
        _ request: VideoCompositionRequest?, tracks: [AVAssetTrack], composition: AVMutableComposition
    ) async throws -> AVVideoComposition? {
        guard let request else { return nil }
        let duration = composition.duration
        var configuration = AVVideoComposition.Configuration()
        configuration.renderSize = CGSize(width: request.renderSize.width, height: request.renderSize.height)
        configuration.frameDuration = cmTime(request.frameDuration)
        if let value = request.colorPrimaries { configuration.colorPrimaries = colorPrimaries(value) }
        if let value = request.colorTransferFunction { configuration.colorTransferFunction = transferFunction(value) }
        if let value = request.colorYCbCrMatrix { configuration.colorYCbCrMatrix = yCbCrMatrix(value) }
        var layers: [AVVideoCompositionLayerInstruction] = []
        for layer in request.layerInstructions {
            guard layer.videoTrackIndex < tracks.count else {
                throw ToolError.badArgument(name: "layerInstructions.videoTrackIndex", reason: "the composition has \(tracks.count) video tracks")
            }
            var layerConfiguration = AVVideoCompositionLayerInstruction.Configuration(assetTrack: tracks[layer.videoTrackIndex])
            for crop in layer.crops {
                try requireInside(crop.at, duration, "cropRectangles.at")
                layerConfiguration.setCropRectangle(
                    CGRect(x: crop.rectangle.x, y: crop.rectangle.y, width: crop.rectangle.width, height: crop.rectangle.height), at: cmTime(crop.at))
            }
            for entry in layer.transforms {
                try requireInside(entry.at, duration, "transforms.at")
                let t = entry.transform
                layerConfiguration.setTransform(CGAffineTransform(a: t.a, b: t.b, c: t.c, d: t.d, tx: t.tx, ty: t.ty), at: cmTime(entry.at))
            }
            for entry in layer.opacities {
                try requireInside(entry.at, duration, "opacities.at")
                layerConfiguration.setOpacity(Float(entry.opacity), at: cmTime(entry.at))
            }
            layers.append(AVVideoCompositionLayerInstruction(configuration: layerConfiguration))
        }
        var instruction = AVVideoCompositionInstruction.Configuration()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
        instruction.layerInstructions = layers
        configuration.instructions = [AVVideoCompositionInstruction(configuration: instruction)]
        let result = AVVideoComposition(configuration: configuration)
        let allTracks = try await composition.load(.tracks)
        let valid = result.isValid(for: allTracks, assetDuration: duration, timeRange: CMTimeRange(start: .zero, duration: duration), validationDelegate: nil)
        guard valid else {
            throw ToolError.badArgument(name: "videoComposition", reason: "AVFoundation reports it invalid for this composition: check frameDuration, renderSize and the track indexes")
        }
        return result
    }

    private static func requireInside(_ time: MediaTime, _ duration: CMTime, _ name: String) throws {
        guard CMTimeCompare(cmTime(time), duration) <= 0 else {
            throw ToolError.badArgument(name: name, reason: "it lies after the end of the composition")
        }
    }

    static func colorPrimaries(_ name: String) -> String {
        switch name {
        case "ITU_R_2020": return AVVideoColorPrimaries_ITU_R_2020
        case "P3_D65": return AVVideoColorPrimaries_P3_D65
        case "SMPTE_C": return AVVideoColorPrimaries_SMPTE_C
        case "EBU_3213": return AVVideoColorPrimaries_EBU_3213
        default: return AVVideoColorPrimaries_ITU_R_709_2
        }
    }

    static func transferFunction(_ name: String) -> String {
        switch name {
        case "ITU_R_2100_HLG": return AVVideoTransferFunction_ITU_R_2100_HLG
        case "SMPTE_ST_2084_PQ": return AVVideoTransferFunction_SMPTE_ST_2084_PQ
        case "Linear": return AVVideoTransferFunction_Linear
        default: return AVVideoTransferFunction_ITU_R_709_2
        }
    }

    static func yCbCrMatrix(_ name: String) -> String {
        switch name {
        case "ITU_R_601_4": return AVVideoYCbCrMatrix_ITU_R_601_4
        case "ITU_R_2020": return AVVideoYCbCrMatrix_ITU_R_2020
        default: return AVVideoYCbCrMatrix_ITU_R_709_2
        }
    }

    public func listExportPresets(_ path: ScopedPath, presetName: String?, outputFileType: String?)
        async throws -> ExportPresetListing
    {
        let asset = try await readableAsset(path)
        let fileType = outputFileType.map { AVFileType(rawValue: $0) }
        var detail: Value?
        if let presetName {
            guard Self.exportPresets().contains(presetName) else {
                throw ToolError.badArgument(name: "presetName", reason: "'\(ToolStandard.echo(presetName))' is not a preset of this Mac; media_status lists them")
            }
            var fields: [String: Value] = ["presetName": .string(presetName)]
            if let session = AVAssetExportSession(asset: asset, presetName: presetName) {
                let types = await session.compatibleFileTypes
                fields["compatibleFileTypes"] = .array(types.map { .string($0.rawValue) })
                if let fileType, types.contains(fileType) {
                    if let bytes = try? await session.estimatedOutputFileLengthInBytes {
                        fields["estimatedOutputFileLengthInBytes"] = .int(Int(bytes))
                    }
                }
            } else {
                fields["compatibleFileTypes"] = .array([])
            }
            detail = .object(fields)
        }
        var rows: [Value] = []
        for preset in Self.exportPresets() {
            let compatible = await AVAssetExportSession.compatibility(ofExportPreset: preset, with: asset, outputFileType: fileType)
            rows.append(.object(["presetName": .string(preset), "isCompatible": .bool(compatible)]))
        }
        return ExportPresetListing(presets: rows, detail: detail)
    }
}
