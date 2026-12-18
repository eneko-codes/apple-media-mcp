import AVFoundation
import Foundation

enum Fixtures {

    private actor Cache {
        private var generation: Task<URL, Error>?

        func folder(creating make: @escaping @Sendable (URL) async throws -> Void) async throws -> URL {
            if let generation { return try await generation.value }
            let created = FileManager.default.temporaryDirectory.appending(
                path: "apple-media-mcp-tests", directoryHint: .isDirectory)
            let task = Task<URL, Error> {
                try? FileManager.default.removeItem(at: created)
                try FileManager.default.createDirectory(at: created, withIntermediateDirectories: true)
                try await make(created)
                return created
            }
            generation = task
            return try await task.value
        }
    }

    private static let cache = Cache()

    static let sampleRate = 44_100.0
    static let frameRate: Int32 = 10
    static let seconds = 4
    static let width = 160
    static let height = 96

    static func folder() async throws -> URL {
        try await cache.folder { try await generate(in: $0) }
    }

    static func generate(in folder: URL) async throws {
        let pcm: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
        ]
        let file = try AVAudioFile(forWriting: folder.appending(path: "tone.wav"), settings: pcm)
        try file.write(from: tone(440, seconds: 3))
        file.close()
        try await writeMovie(to: folder.appending(path: "clip.mov"))
        try Data("WEBVTT\n\n00:00:00.000 --> 00:00:01.000\nFirst line\n\n00:00:01.500 --> 00:00:03.000\n\(longCaption)\n".utf8)
            .write(to: folder.appending(path: "captions.vtt"))
    }

    static func tone(_ frequency: Double, seconds: Double, channels: AVAudioChannelCount = 2) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels)!
        let frames = AVAudioFrameCount(sampleRate * seconds)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for channel in 0..<Int(channels) {
            for frame in 0..<Int(frames) {
                buffer.floatChannelData![channel][frame] = Float(sin(2 * .pi * frequency * Double(frame) / sampleRate) * 0.25)
            }
        }
        return buffer
    }

    private static func picture(frame: Int, adaptor: AVAssetWriterInputPixelBufferAdaptor) -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
        let pixels = buffer!
        CVPixelBufferLockBaseAddress(pixels, [])
        defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixels), width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        let colors: [(CGFloat, CGFloat, CGFloat)] = [(1, 0, 0), (0, 1, 0), (0, 0, 1), (1, 1, 1)]
        let color = colors[frame / Int(frameRate) % colors.count]
        context.setFillColor(red: color.0, green: color.1, blue: color.2, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return pixels
    }

    private static func chapterSample(_ title: String, start: Int, format: CMFormatDescription) -> CMSampleBuffer {
        let text = Data(title.utf8)
        var bytes = withUnsafeBytes(of: UInt16(text.count).bigEndian) { Data($0) }
        bytes.append(text)
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: bytes.count, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: bytes.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        _ = bytes.withUnsafeBytes {
            CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: bytes.count)
        }
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 2, timescale: 1), presentationTimeStamp: CMTime(value: CMTimeValue(start), timescale: 1),
            decodeTimeStamp: .invalid)
        var size = bytes.count
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReady(
            allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 1,
            sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
        return sample!
    }

    private static func textFormat() -> CMFormatDescription {
        let description: [UInt8] = [
            0, 0, 0, 60, 0x74, 0x65, 0x78, 0x74, 0, 0, 0, 0, 0, 0, 0, 1,
            0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0,
            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        ]
        var format: CMFormatDescription?
        let status = CMTextFormatDescriptionCreateFromBigEndianTextDescriptionData(
            allocator: nil, bigEndianTextDescriptionData: description, size: description.count, flavor: nil,
            mediaType: kCMMediaType_Text, formatDescriptionOut: &format)
        precondition(status == 0, "text format \(status)")
        return format!
    }

    private static func metadata(_ identifier: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.value = value as NSString
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        item.extendedLanguageTag = "en"
        return item
    }

    static let longCaption = "Second line " + String(repeating: "with a long invented caption ", count: 20)

    static let longComment = String(repeating: "A long invented comment. ", count: 60)

    private static func sample(of buffer: AVAudioPCMBuffer, second: Int) -> CMSampleBuffer {
        let frames = Int(sampleRate)
        let part = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: AVAudioFrameCount(frames))!
        part.frameLength = AVAudioFrameCount(frames)
        for channel in 0..<Int(buffer.format.channelCount) {
            part.floatChannelData![channel].update(from: buffer.floatChannelData![channel] + second * frames, count: frames)
        }
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: CMTimeScale(sampleRate)),
            presentationTimeStamp: CMTime(value: CMTimeValue(second), timescale: 1), decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreate(
            allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil,
            formatDescription: buffer.format.formatDescription, sampleCount: frames, sampleTimingEntryCount: 1,
            sampleTimingArray: &timing, sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &sample)
        CMSampleBufferSetDataBufferFromAudioBufferList(
            sample!, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, bufferList: part.audioBufferList)
        return sample!
    }

    private static func writeMovie(to url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.metadata = [
            metadata(.quickTimeMetadataTitle, "Invented clip"),
            metadata(.quickTimeMetadataComment, longComment),
        ]
        let video = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: video,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            ])
        let soundSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 128_000,
        ]
        let sounds = [("en", 440.0), ("fr", 880.0)].map { tag, frequency in
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: soundSettings)
            input.extendedLanguageTag = tag
            return (input, tone(frequency, seconds: Double(seconds)))
        }
        let chapters = AVAssetWriterInput(mediaType: .text, outputSettings: nil, sourceFormatHint: textFormat())
        chapters.marksOutputTrackAsEnabled = false
        chapters.extendedLanguageTag = "en"
        for input in [video] + sounds.map(\.0) + [chapters] { writer.add(input) }
        video.addTrackAssociation(withTrackOf: chapters, type: AVAssetTrack.AssociationType.chapterList.rawValue)
        writer.add(AVAssetWriterInputGroup(inputs: sounds.map(\.0), defaultInput: sounds[0].0))
        try writer.start()
        writer.startSession(atSourceTime: .zero)

        func waitUntilReady(_ input: AVAssetWriterInput) async throws {
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                try await Task.sleep(for: .milliseconds(5))
            }
        }
        let titles = ["First chapter", String(repeating: "Second chapter with a very long invented title. ", count: 8)]
        var audioSecond = 0
        for second in 0..<seconds {
            if second == 0 {
                for (index, title) in titles.enumerated() {
                    try await waitUntilReady(chapters)
                    precondition(chapters.append(chapterSample(title, start: index * 2, format: textFormat())))
                }
                chapters.markAsFinished()
            }
            while audioSecond < Swift.min(second + 3, seconds) {
                for (input, buffer) in sounds {
                    try await waitUntilReady(input)
                    precondition(input.append(sample(of: buffer, second: audioSecond)))
                }
                audioSecond += 1
                if audioSecond == seconds { sounds.forEach { $0.0.markAsFinished() } }
            }
            for frame in second * Int(frameRate)..<(second + 1) * Int(frameRate) {
                try await waitUntilReady(video)
                precondition(
                    adaptor.append(
                        picture(frame: frame, adaptor: adaptor),
                        withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: frameRate)))
            }
        }
        video.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds), timescale: 1))
        await writer.finishWriting()
        if let error = writer.error { throw error }
    }
}
