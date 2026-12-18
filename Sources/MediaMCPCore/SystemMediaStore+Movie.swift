import AVFoundation
import CoreMedia
import Foundation

extension SystemMediaStore {

    static func association(_ name: String) -> AVAssetTrack.AssociationType {
        switch name {
        case "audioFallback": return .audioFallback
        case "chapterList": return .chapterList
        case "forcedSubtitlesOnly": return .forcedSubtitlesOnly
        case "selectionFollower": return .selectionFollower
        case "timecode": return .timecode
        default: return .metadataReferent
        }
    }

    public func prepareMovieUpdate(_ path: ScopedPath, output: WriteScopedPath, request: MovieUpdateRequest)
        async throws -> PreparedJob
    {
        try requireFile(path.path)
        let source = AVMovie(url: URL(fileURLWithPath: path.path))
        let sourceTracks: [AVMovieTrack]
        let duration: CMTime
        do {
            let (readable, protected) = try await source.load(.isReadable, .hasProtectedContent)
            if protected { throw ToolError.protectedContent(path: path.path) }
            guard readable else { throw ToolError.notMedia(path: path.path, detail: "AVFoundation reports isReadable false") }
            sourceTracks = try await source.load(.tracks)
            duration = try await source.load(.duration)
        } catch {
            throw translate(error, path: path.path)
        }
        let known = Set(sourceTracks.map { Int($0.trackID) })
        for update in request.tracks {
            guard known.contains(update.trackID) else {
                throw ToolError.badArgument(name: "tracks.trackID", reason: "the movie has tracks \(ToolError.candidates(known.sorted().map(String.init))), not \(update.trackID)")
            }
            for association in update.associations where !known.contains(association.toTrackID) {
                throw ToolError.badArgument(name: "tracks.associations.toTrackID", reason: "the movie has no track \(association.toTrackID)")
            }
        }
        let movieMetadata = Unchecked(try request.metadata.map { try Self.metadataItems($0) })
        let trackMetadata = Unchecked(try request.tracks.map { try $0.metadata.map { try Self.metadataItems($0, argument: "tracks.metadata") } })
        let box = Unchecked(source)
        let destination = URL(fileURLWithPath: output.path)
        let sourceOrder = sourceTracks.map { Int($0.trackID) }
        return PreparedJob(output: output) { reporter in
            guard !self.itemExists(output.path) else { throw ToolError.outputExists(path: output.path) }
            reporter.claimOutput()
            do {
                let movie = try AVMutableMovie(settingsFrom: box.value, options: nil)
                movie.defaultMediaDataStorage = AVMediaDataStorage(url: destination, options: nil)
                try movie.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: box.value, at: .zero, copySampleData: true)
                try Task.checkCancellation()
                reporter.report(0.8)
                let created = try await movie.load(.tracks)
                guard created.count == sourceOrder.count else {
                    throw ToolError.storeFailure("the copy has \(created.count) tracks where the source has \(sourceOrder.count)")
                }
                var byID: [Int: AVMutableMovieTrack] = [:]
                for (id, track) in zip(sourceOrder, created) { byID[id] = track }
                if let items = movieMetadata.value { movie.metadata = items }
                for (index, update) in request.tracks.enumerated() {
                    guard let track = byID[update.trackID] else { continue }
                    if let items = trackMetadata.value[index] { track.metadata = items }
                    if let t = update.preferredTransform {
                        track.preferredTransform = CGAffineTransform(a: t.a, b: t.b, c: t.c, d: t.d, tx: t.tx, ty: t.ty)
                    }
                    if let enabled = update.isEnabled { track.isEnabled = enabled }
                    if let group = update.alternateGroupID { track.alternateGroupID = group }
                    if let tag = update.extendedLanguageTag { track.extendedLanguageTag = tag }
                    for association in update.associations {
                        guard let target = byID[association.toTrackID] else { continue }
                        track.addTrackAssociation(to: target, type: Self.association(association.type))
                    }
                }
                try movie.writeHeader(to: destination, fileType: .mov, options: .addMovieHeaderToDestination)
            } catch {
                throw self.translate(error, path: output.path, writing: true)
            }
            reporter.report(1)
            return try Self.verifiedResult(output.path)
        }
    }

    public func writeCaptions(output: WriteScopedPath, request: CaptionWriteRequest) async throws -> Value {
        guard !itemExists(output.path) else { throw ToolError.outputExists(path: output.path) }
        guard URL(fileURLWithPath: output.path).pathExtension.lowercased() == "scc" else {
            throw ToolError.badArgument(name: "outputURL", reason: "an SCC file must end in .scc")
        }
        var format: CMFormatDescription?
        let created = CMFormatDescriptionCreate(
            allocator: nil, mediaType: kCMMediaType_ClosedCaption,
            mediaSubType: kCMClosedCaptionFormatType_CEA608, extensions: nil, formatDescriptionOut: &format)
        guard created == noErr, let format else {
            throw ToolError.storeFailure("CoreMedia could not describe CEA-608 data (status \(created))")
        }
        var writerStarted = false
        do {
            let writer = try AVAssetWriter(outputURL: URL(fileURLWithPath: output.path), fileType: .SCC)
            let input = AVAssetWriterInput(mediaType: .closedCaption, outputSettings: nil, sourceFormatHint: format)
            let receiver = writer.inputCaptionReceiver(for: input)
            try writer.start()
            writerStarted = true
            writer.startSession(atSourceTime: .zero)
            for caption in request.captions {
                try await receiver.append(AVCaption(caption.text, timeRange: Self.cmRange(caption.timeRange)))
            }
            receiver.finish()
            await writer.finishWriting()
            if let error = writer.error { throw error }
        } catch {
            if writerStarted { removeFile(output.path) }
            throw translate(error, path: output.path, writing: true)
        }
        guard Self.fileLength(output.path) > 0 else {
            removeFile(output.path)
            throw ToolError.storeFailure(
                "AVAssetWriter produced no caption data for these captions; CEA-608 carries few characters a second, so shorten the text or lengthen the captions")
        }
        var verified = try Self.verifiedResult(output.path)
        if case .object(var fields) = verified {
            fields["captions"] = .int(request.captions.count)
            verified = .object(fields)
        }
        return verified
    }
}
