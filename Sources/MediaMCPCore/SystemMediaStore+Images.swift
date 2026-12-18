import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension SystemMediaStore {

    private func generator(for asset: AVURLAsset, request: ImageRequest) -> AVAssetImageGenerator {
        let generator = AVAssetImageGenerator(asset: asset)
        if let size = request.maximumSize { generator.maximumSize = CGSize(width: size.width, height: size.height) }
        generator.appliesPreferredTrackTransform = request.appliesPreferredTrackTransform
        switch request.apertureMode {
        case "cleanAperture": generator.apertureMode = .cleanAperture
        case "productionAperture": generator.apertureMode = .productionAperture
        case "encodedPixels": generator.apertureMode = .encodedPixels
        default: break
        }
        generator.requestedTimeToleranceBefore = request.requestedTimeToleranceBefore.map(Self.cmTime) ?? .zero
        generator.requestedTimeToleranceAfter = request.requestedTimeToleranceAfter.map(Self.cmTime) ?? .zero
        switch request.dynamicRangePolicy {
        case "forceSDR": generator.dynamicRangePolicy = .forceSDR
        case "matchSource": generator.dynamicRangePolicy = .matchSource
        default: break
        }
        return generator
    }

    static func encode(_ image: CGImage, format: String, quality: Double) throws -> (Data, String) {
        let type: UTType
        switch format {
        case "png": type = .png
        case "heic": type = .heic
        default: type = .jpeg
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            throw ToolError.storeFailure("Image I/O cannot write \(format) on this Mac")
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ToolError.storeFailure("Image I/O could not encode the frame as \(format)")
        }
        return (data as Data, type.preferredMIMEType ?? "application/octet-stream")
    }

    public func generateImage(_ path: ScopedPath, time: MediaTime, request: ImageRequest) async throws
        -> GeneratedImage
    {
        let asset = try await readableAsset(path)
        do {
            let tracks = try await asset.loadTracks(withMediaType: .video)
            guard !tracks.isEmpty else {
                throw ToolError.badArgument(name: "url", reason: "the file has no video track")
            }
            let generated = try await generator(for: asset, request: request).image(at: Self.cmTime(time))
            var quality = 0.8
            while true {
                let (data, mime) = try Self.encode(generated.image, format: "jpeg", quality: quality)
                if data.count <= ToolCatalog.largestImageBytes {
                    guard let actual = Self.mediaTime(generated.actualTime) else {
                        throw ToolError.storeFailure("AVFoundation reported no actual time for the frame")
                    }
                    return GeneratedImage(
                        data: data, mimeType: mime, width: generated.image.width,
                        height: generated.image.height, actualTime: actual)
                }
                guard quality > 0.2 else {
                    throw ToolError.storeFailure("The frame does not fit \(ToolCatalog.largestImageBytes) bytes: pass a smaller maximumSize")
                }
                quality -= 0.2
            }
        } catch {
            throw translate(error, path: path.path)
        }
    }

    static func mediaTime(_ time: CMTime) -> MediaTime? {
        time.isNumeric && time.timescale > 0 ? MediaTime(value: time.value, timescale: time.timescale) : nil
    }

    public func saveImages(
        _ path: ScopedPath, times: [MediaTime], request: ImageRequest, format: String,
        into folder: WriteScopedPath, deadline: Duration
    ) async throws -> ImageBatch {
        let asset = try await readableAsset(path)
        let directory = URL(fileURLWithPath: folder.path, isDirectory: true)
        let fileExtension = format == "jpeg" ? "jpg" : format
        let names = (1...times.count).map { String(format: "frame-%04d.%@", $0, fileExtension) }
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), !isDirectory.boolValue {
            throw ToolError.outputExists(path: folder.path)
        }
        if let clash = names.first(where: { itemExists(directory.appending(path: $0).path) }) {
            throw ToolError.outputExists(path: directory.appending(path: clash).path)
        }
        do {
            let tracks = try await asset.loadTracks(withMediaType: .video)
            guard !tracks.isEmpty else {
                throw ToolError.badArgument(name: "url", reason: "the file has no video track")
            }
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            } catch {
                throw Self.refusal(of: error, path: directory.path, writing: true) ?? error
            }
            let started = ContinuousClock.now
            var written: [Value] = []
            var failed: [Value] = []
            var processed = 0
            let images = generator(for: asset, request: request).images(for: times.map(Self.cmTime))
            for await result in images {
                if ContinuousClock.now - started > deadline { break }
                try Task.checkCancellation()
                processed += 1
                switch result {
                case .success(let requested, let image, let actual):
                    let (data, _) = try Self.encode(image, format: format, quality: 0.85)
                    let file = directory.appending(path: names[written.count])
                    do {
                        try data.write(to: file, options: .withoutOverwriting)
                    } catch {
                        throw translate(error, path: file.path, writing: true)
                    }
                    written.append(
                        .object([
                            "path": .string(file.path), "requestedTime": Self.json(requested),
                            "actualTime": Self.json(actual), "width": .int(image.width),
                            "height": .int(image.height), "bytes": .int(data.count),
                        ]))
                case .failure(let requested, let error):
                    failed.append(.object(["requestedTime": Self.json(requested), "error": .string(ToolStandard.echo(error.localizedDescription))]))
                }
            }
            return ImageBatch(written: written, failed: failed, notAttempted: times.count - processed)
        } catch {
            throw translate(error, path: path.path)
        }
    }
}
