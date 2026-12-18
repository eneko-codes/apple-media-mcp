import AVFAudio
import AVFoundation
import Foundation

extension SystemMediaStore {

    static func formatID(_ name: String) -> AudioFormatID {
        switch name {
        case "mpeg4AAC": return kAudioFormatMPEG4AAC
        case "mpeg4AAC_HE": return kAudioFormatMPEG4AAC_HE
        case "appleLossless": return kAudioFormatAppleLossless
        case "flac": return kAudioFormatFLAC
        case "opus": return kAudioFormatOpus
        default: return kAudioFormatLinearPCM
        }
    }

    static func outputSettings(_ request: AudioConversionRequest, source: AVAudioFormat) -> [String: Any] {
        var settings: [String: Any] = [
            AVFormatIDKey: formatID(request.formatID),
            AVSampleRateKey: request.sampleRate ?? source.sampleRate,
            AVNumberOfChannelsKey: request.numberOfChannels ?? Int(source.channelCount),
        ]
        if request.formatID == "linearPCM" {
            settings[AVLinearPCMBitDepthKey] = request.linearPCMBitDepth ?? 16
            settings[AVLinearPCMIsFloatKey] = request.linearPCMIsFloat ?? false
            settings[AVLinearPCMIsBigEndianKey] = false
            settings[AVLinearPCMIsNonInterleaved] = false
        }
        if let bitRate = request.bitRate { settings[AVEncoderBitRateKey] = bitRate }
        switch request.bitRateStrategy {
        case "constant": settings[AVEncoderBitRateStrategyKey] = AVAudioBitRateStrategy_Constant
        case "longTermAverage": settings[AVEncoderBitRateStrategyKey] = AVAudioBitRateStrategy_LongTermAverage
        case "variableConstrained": settings[AVEncoderBitRateStrategyKey] = AVAudioBitRateStrategy_VariableConstrained
        case "variable": settings[AVEncoderBitRateStrategyKey] = AVAudioBitRateStrategy_Variable
        default: break
        }
        return settings
    }

    static func algorithm(_ name: String?) -> String? {
        switch name {
        case "normal": return AVSampleRateConverterAlgorithm_Normal
        case "mastering": return AVSampleRateConverterAlgorithm_Mastering
        case "minimumPhase": return AVSampleRateConverterAlgorithm_MinimumPhase
        default: return nil
        }
    }

    func openAudio(_ path: ScopedPath) throws -> AVAudioFile {
        try requireFile(path.path)
        do {
            return try AVAudioFile(forReading: URL(fileURLWithPath: path.path))
        } catch {
            throw translate(error, path: path.path)
        }
    }

    public func prepareAudioConversion(_ path: ScopedPath, output: WriteScopedPath, request: AudioConversionRequest)
        async throws -> PreparedJob
    {
        let input = try openAudio(path)
        let settings = Self.outputSettings(request, source: input.processingFormat)
        let channels = request.numberOfChannels ?? Int(input.processingFormat.channelCount)
        guard (1...8).contains(channels) else {
            throw ToolError.badArgument(name: "AVNumberOfChannelsKey", reason: "the source has \(channels) channels; 1 to 8 are supported")
        }
        let box = Unchecked(input)
        let boxedSettings = Unchecked(settings)
        return PreparedJob(output: output) { reporter in
            guard !self.itemExists(output.path) else { throw ToolError.outputExists(path: output.path) }
            reporter.claimOutput()
            do {
                let integerDepth = request.linearPCMBitDepth ?? 16
                let destination = try AVAudioFile(
                    forWriting: URL(fileURLWithPath: output.path), settings: boxedSettings.value,
                    commonFormat: request.dither ? (integerDepth <= 16 ? .pcmFormatInt16 : .pcmFormatInt32) : .pcmFormatFloat32,
                    interleaved: request.dither)
                guard let converter = AVAudioConverter(from: box.value.processingFormat, to: destination.processingFormat) else {
                    throw ToolError.badArgument(name: "AVFormatIDKey", reason: "AVFoundation cannot convert this source to those settings")
                }
                converter.downmix = request.downmix
                converter.dither = request.dither
                if let algorithm = Self.algorithm(request.sampleRateConverterAlgorithm) {
                    converter.sampleRateConverterAlgorithm = algorithm
                }
                try Self.pump(converter: converter, from: box.value, to: destination, reporter: reporter)
                destination.close()
            } catch {
                throw self.translate(error, path: output.path, writing: true)
            }
            reporter.report(1)
            return try Self.verifiedResult(output.path)
        }
    }

    static func pump(
        converter: AVAudioConverter, from source: AVAudioFile, to destination: AVAudioFile, reporter: JobReporter
    ) throws {
        let chunk: AVAudioFrameCount = 16_384
        guard let inputBuffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: chunk),
            let outputBuffer = AVAudioPCMBuffer(pcmFormat: destination.processingFormat, frameCapacity: chunk * 4)
        else { throw ToolError.storeFailure("could not allocate audio buffers") }
        let total = Swift.max(source.length, 1)
        var finished = false
        var readError: Error?
        while !finished {
            try Task.checkCancellation()
            var conversionError: NSError?
            let status = converter.convert(to: outputBuffer, error: &conversionError) { _, inputStatus in
                if source.framePosition >= source.length {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                do {
                    inputBuffer.frameLength = 0
                    try source.read(into: inputBuffer, frameCount: chunk)
                } catch {
                    readError = error
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                inputStatus.pointee = inputBuffer.frameLength == 0 ? .endOfStream : .haveData
                return inputBuffer.frameLength == 0 ? nil : inputBuffer
            }
            if let readError { throw readError }
            if status == .error { throw conversionError ?? ToolError.storeFailure("the conversion failed") }
            if outputBuffer.frameLength > 0 { try destination.write(from: outputBuffer) }
            if status == .endOfStream { finished = true }
            reporter.report(Double(source.framePosition) / Double(total))
        }
    }

    static func reverbPreset(_ name: String) -> AVAudioUnitReverbPreset {
        let table: [String: AVAudioUnitReverbPreset] = [
            "smallRoom": .smallRoom, "mediumRoom": .mediumRoom, "largeRoom": .largeRoom,
            "mediumHall": .mediumHall, "largeHall": .largeHall, "plate": .plate,
            "mediumChamber": .mediumChamber, "largeChamber": .largeChamber, "cathedral": .cathedral,
            "largeRoom2": .largeRoom2, "mediumHall2": .mediumHall2, "mediumHall3": .mediumHall3,
            "largeHall2": .largeHall2,
        ]
        return table[name] ?? .mediumHall
    }

    static func distortionPreset(_ name: String) -> AVAudioUnitDistortionPreset {
        let table: [String: AVAudioUnitDistortionPreset] = [
            "drumsBitBrush": .drumsBitBrush, "drumsBufferBeats": .drumsBufferBeats, "drumsLoFi": .drumsLoFi,
            "multiBrokenSpeaker": .multiBrokenSpeaker, "multiCellphoneConcert": .multiCellphoneConcert,
            "multiDecimated1": .multiDecimated1, "multiDecimated2": .multiDecimated2,
            "multiDecimated3": .multiDecimated3, "multiDecimated4": .multiDecimated4,
            "multiDistortedFunk": .multiDistortedFunk, "multiDistortedCubed": .multiDistortedCubed,
            "multiDistortedSquared": .multiDistortedSquared, "multiEcho1": .multiEcho1, "multiEcho2": .multiEcho2,
            "multiEchoTight1": .multiEchoTight1, "multiEchoTight2": .multiEchoTight2,
            "multiEverythingIsBroken": .multiEverythingIsBroken, "speechAlienChatter": .speechAlienChatter,
            "speechCosmicInterference": .speechCosmicInterference, "speechGoldenPi": .speechGoldenPi,
            "speechRadioTower": .speechRadioTower, "speechWaves": .speechWaves,
        ]
        return table[name] ?? .drumsBitBrush
    }

    static func filterType(_ name: String) -> AVAudioUnitEQFilterType {
        let table: [String: AVAudioUnitEQFilterType] = [
            "parametric": .parametric, "lowPass": .lowPass, "highPass": .highPass,
            "resonantLowPass": .resonantLowPass, "resonantHighPass": .resonantHighPass,
            "bandPass": .bandPass, "bandStop": .bandStop, "lowShelf": .lowShelf, "highShelf": .highShelf,
            "resonantLowShelf": .resonantLowShelf, "resonantHighShelf": .resonantHighShelf,
        ]
        return table[name] ?? .parametric
    }

    static func nodes(for effects: [AudioEffect]) -> (nodes: [AVAudioNode], speedFactor: Double) {
        var speed = 1.0
        let nodes: [AVAudioNode] = effects.map { effect in
            switch effect {
            case .timePitch(let rate, let pitch):
                let node = AVAudioUnitTimePitch()
                node.rate = Float(rate)
                node.pitch = Float(pitch)
                speed *= rate
                return node
            case .varispeed(let rate):
                let node = AVAudioUnitVarispeed()
                node.rate = Float(rate)
                speed *= rate
                return node
            case .equalizer(let bands, let globalGain):
                let node = AVAudioUnitEQ(numberOfBands: bands.count)
                node.globalGain = Float(globalGain)
                for (index, band) in bands.enumerated() {
                    let parameters = node.bands[index]
                    parameters.filterType = filterType(band.filterType)
                    parameters.frequency = Float(band.frequency)
                    parameters.bandwidth = Float(band.bandwidth)
                    parameters.gain = Float(band.gain)
                    parameters.bypass = false
                }
                return node
            case .reverb(let preset, let mix):
                let node = AVAudioUnitReverb()
                node.loadFactoryPreset(reverbPreset(preset))
                node.wetDryMix = Float(mix)
                return node
            case .delay(let time, let feedback, let cutoff, let mix):
                let node = AVAudioUnitDelay()
                node.delayTime = time
                node.feedback = Float(feedback)
                node.lowPassCutoff = Float(cutoff)
                node.wetDryMix = Float(mix)
                return node
            case .distortion(let preset, let preGain, let mix):
                let node = AVAudioUnitDistortion()
                node.loadFactoryPreset(distortionPreset(preset))
                node.preGain = Float(preGain)
                node.wetDryMix = Float(mix)
                return node
            }
        }
        return (nodes, speed)
    }

    public func prepareAudioRender(_ path: ScopedPath, output: WriteScopedPath, request: AudioRenderRequest)
        async throws -> PreparedJob
    {
        let input = try openAudio(path)
        let settings = Self.outputSettings(request.outputSettings, source: input.processingFormat)
        let sampleRate = settings[AVSampleRateKey] as? Double ?? input.processingFormat.sampleRate
        let channels = settings[AVNumberOfChannelsKey] as? Int ?? Int(input.processingFormat.channelCount)
        guard let renderFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: AVAudioChannelCount(channels)) else {
            throw ToolError.badArgument(name: "AVNumberOfChannelsKey", reason: "AVFoundation has no standard format with \(channels) channels")
        }
        let box = Unchecked(input)
        let boxedSettings = Unchecked(settings)
        return PreparedJob(output: output) { reporter in
            guard !self.itemExists(output.path) else { throw ToolError.outputExists(path: output.path) }
            reporter.claimOutput()
            do {
                let engine = AVAudioEngine()
                let player = AVAudioPlayerNode()
                let (chain, speed) = Self.nodes(for: request.effects)
                try engine.enableManualRenderingMode(.offline, format: renderFormat, maximumFrameCount: 4096)
                engine.attach(player)
                for node in chain { engine.attach(node) }
                var previous: AVAudioNode = player
                var previousFormat = box.value.processingFormat
                for node in chain {
                    try engine.connectNode(previous, to: node, format: previousFormat)
                    previous = node
                    previousFormat = renderFormat
                }
                try engine.connectNode(previous, to: engine.mainMixerNode, format: previousFormat)
                player.scheduleFile(box.value, at: nil) {}
                engine.prepare()
                try engine.start()
                try player.playAudio()
                let seconds = Double(box.value.length) / box.value.processingFormat.sampleRate / speed + request.tailSeconds
                let wantedFrames = Swift.max((seconds * sampleRate).rounded(.up), 1)
                guard wantedFrames <= Double(AVAudioFrameCount.max) else {
                    throw ToolError.badArgument(
                        name: "effects", reason: "the output would hold \(Int(Swift.min(wantedFrames, 1e15))) frames; at most \(AVAudioFrameCount.max) can be rendered in one file")
                }
                let totalFrames = AVAudioFrameCount(wantedFrames)
                let destination = try AVAudioFile(
                    forWriting: URL(fileURLWithPath: output.path), settings: boxedSettings.value,
                    commonFormat: .pcmFormatFloat32, interleaved: false)
                guard let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: engine.manualRenderingMaximumFrameCount) else {
                    throw ToolError.storeFailure("could not allocate a render buffer")
                }
                var rendered: AVAudioFrameCount = 0
                while rendered < totalFrames {
                    try Task.checkCancellation()
                    let wanted = Swift.min(buffer.frameCapacity, totalFrames - rendered)
                    let status = try engine.renderOffline(wanted, to: buffer)
                    switch status {
                    case .success:
                        try destination.write(from: buffer)
                        rendered += buffer.frameLength
                    case .insufficientDataFromInputNode:
                        buffer.frameLength = 0
                        rendered = totalFrames
                    case .cannotDoInCurrentContext:
                        try await Task.sleep(for: .milliseconds(5))
                    default:
                        throw ToolError.storeFailure("AVAudioEngine could not render offline (status \(status.rawValue))")
                    }
                    reporter.report(Double(rendered) / Double(totalFrames))
                }
                engine.stop()
                destination.close()
            } catch {
                throw self.translate(error, path: output.path, writing: true)
            }
            reporter.report(1)
            return try Self.verifiedResult(output.path)
        }
    }

    static func playbackJSON(_ player: AVAudioPlayer) -> Value {
        .object([
            "isPlaying": .bool(player.isPlaying), "currentTime": .double(player.currentTime),
            "duration": .double(player.duration), "volume": .double(Double(player.volume)),
            "numberOfChannels": .int(player.numberOfChannels), "url": .string(player.url?.path ?? ""),
        ])
    }

    public func playAudio(_ path: ScopedPath, request: PlaybackRequest) async throws -> Value {
        try requireFile(path.path)
        do {
            let player = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path.path))
            if let start = request.currentTime, start >= player.duration {
                throw ToolError.badArgument(name: "currentTime", reason: "the file lasts \(player.duration) seconds")
            }
            player.enableRate = true
            player.volume = Float(request.volume)
            player.pan = Float(request.pan)
            player.rate = Float(request.rate)
            player.numberOfLoops = request.numberOfLoops
            if let start = request.currentTime { player.currentTime = start }
            guard player.prepareToPlay(), player.play() else {
                throw ToolError.storeFailure("AVAudioPlayer could not start playback")
            }
            playback.replace(with: player)
            return Self.playbackJSON(player)
        } catch {
            throw translate(error, path: path.path)
        }
    }

    public func controlPlayback(_ control: PlaybackControl) async throws -> Value {
        guard let player = playback.current() else { throw ToolError.notPlaying }
        switch control.action {
        case .pause: player.pause()
        case .stop:
            player.stop()
            _ = playback.unload()
        case .play:
            guard player.play() else { throw ToolError.storeFailure("AVAudioPlayer could not resume playback") }
        case .status: break
        case .setVolume: player.setVolume(Float(control.volume ?? 1), fadeDuration: control.fadeDuration)
        case .setCurrentTime:
            guard let time = control.currentTime, time < player.duration else {
                throw ToolError.badArgument(name: "currentTime", reason: "the file lasts \(player.duration) seconds")
            }
            player.currentTime = time
        }
        return Self.playbackJSON(player)
    }
}
