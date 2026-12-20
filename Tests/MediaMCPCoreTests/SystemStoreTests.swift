import Foundation
import Testing

@testable import MediaMCPCore

@Suite("System store on generated files")
struct SystemStoreTests {

    private struct Session {
        let folder: URL
        let store: SystemMediaStore
        let tools: MediaTools
        let jobs: ExportJobs

        func path(_ name: String) -> Value { .string(folder.appending(path: name).path) }

        func fresh(_ name: String) -> String {
            folder.appending(path: "\(UUID().uuidString)-\(name)").path
        }

        func call(_ name: String, _ arguments: [String: Value]) async -> ToolOutput {
            await tools.handle(ToolCall(name: name, arguments: arguments))
        }

        func identifier(of started: ToolOutput) -> String {
            let tail = started.text.components(separatedBy: "its exportID is ").dropFirst().first ?? ""
            return String(tail.components(separatedBy: ". Collect").first ?? "")
        }

        func finished(_ started: ToolOutput) async throws -> String {
            #expect(!started.isError, Comment(rawValue: started.text))
            let id = identifier(of: started)
            for _ in 0..<3000 {
                let report = await call("media_get_export", ["exportID": .string(id)])
                let running = ["exporting", "pending", "waiting"].contains { report.text.contains("\"state\":\"\($0)\"") }
                if !running { return report.text }
                try await Task.sleep(for: .milliseconds(20))
            }
            Issue.record("the job did not finish")
            return ""
        }
    }

    private func session() async throws -> Session {
        let folder = try await Fixtures.folder().resolvingSymlinksInPath()
        let store = SystemMediaStore()
        let jobs = ExportJobs(removePartialOutput: { store.removeFile($0) })
        return Session(folder: folder, store: store, tools: MediaTools(store: store, jobs: jobs, log: { _ in }), jobs: jobs)
    }

    private let anyPreset: [String: Value] = [
        "presetName": .string("AVAssetExportPreset640x480"), "outputFileType": .string("com.apple.quicktime-movie"),
    ]

    private func composition(_ session: Session, _ extra: [String: Value], at: Value = time(0), timeRange: Value = range(0, 2)) -> [String: Value] {
        var arguments = anyPreset
        arguments["outputURL"] = .string(session.fresh("c.mov"))
        arguments["segments"] = .array([.object(["url": session.path("clip.mov"), "timeRange": timeRange, "at": at])])
        arguments.merge(extra) { $1 }
        return arguments
    }

    private func audioMix(_ volumes: [Value] = [], ramps: [Value] = []) -> [String: Value] {
        ["inputParameters": .array([.object(["audioTrackIndex": .int(0), "volumes": .array(volumes), "volumeRamps": .array(ramps)])])]
    }

    @Test("The generated movie reads back through every listing")
    func listings() async throws {
        let session = try await session()
        let asset = await session.call("media_get_asset", ["url": session.path("clip.mov")])
        #expect(!asset.isError, Comment(rawValue: asset.text))
        #expect(asset.text.contains("\"mediaType\":\"vide\""))
        let chapters = await session.call("media_list_chapters", ["url": session.path("clip.mov")])
        #expect(chapters.text.contains("First chapter"), Comment(rawValue: chapters.text))
        let selection = await session.call("media_list_media_selection", ["url": session.path("clip.mov"), "mediaCharacteristic": .string("audible")])
        #expect(!selection.isError, Comment(rawValue: selection.text))
        let presets = await session.call("media_list_export_presets", ["url": session.path("clip.mov"), "presetName": .string("AVAssetExportPresetPassthrough"), "limit": .int(100)])
        #expect(presets.text.contains("AVAssetExportPresetPassthrough"), Comment(rawValue: presets.text))
        let status = await session.call("media_status", [:])
        #expect(status.text.contains("AVAssetExportPresetPassthrough"))
    }

    @Test("A clipped metadata value, chapter title and caption are each read whole through item")
    func wholeValues() async throws {
        let session = try await session()
        let metadata = await session.call("media_list_metadata", ["url": session.path("clip.mov")])
        #expect(metadata.text.contains("value is clipped to \(ToolCatalog.metadataValueWidth) characters"), Comment(rawValue: metadata.text))
        var comment = ""
        for position in 1...4 {
            let item = await session.call("media_list_metadata", ["url": session.path("clip.mov"), "item": .int(position)])
            if item.text.contains(Fixtures.longComment) { comment = item.text }
        }
        #expect(!comment.isEmpty, "no item held the whole comment")
        let chapters = await session.call("media_list_chapters", ["url": session.path("clip.mov"), "item": .int(2)])
        #expect(chapters.text.contains(String(repeating: "Second chapter with a very long invented title. ", count: 8)), Comment(rawValue: chapters.text))
        let captions = await session.call("media_read_captions", ["url": session.path("captions.vtt"), "trackID": .int(1), "item": .int(2)])
        #expect(captions.text.contains(Fixtures.longCaption), Comment(rawValue: captions.text))
        let windowed = await session.call("media_read_captions", ["url": session.path("captions.vtt"), "trackID": .int(1), "item": .int(2), "max_characters": .int(100)])
        #expect(windowed.text.hasPrefix("text: characters 1–100 of \(Fixtures.longCaption.count). Pass character_offset=100 for the rest."))
    }

    @Test("Every call that could raise an Objective-C exception is refused or fails cleanly, and the process survives")
    func exceptionsAreRefused() async throws {
        let session = try await session()
        let ramp: Value = .object(["fromStartVolume": .int(0), "toEndVolume": .int(1), "timeRange": range(0, 2)])
        let refused: [(String, String, [String: Value], String)] = [
            ("volume point inside a ramp", "media_export_composition", composition(session, audioMix([.object(["at": time(1), "volume": .int(1)])], ramps: [ramp])), "strictly inside"),
            ("overlapping ramps", "media_export_composition", composition(session, audioMix(ramps: [ramp, .object(["fromStartVolume": .int(0), "toEndVolume": .int(1), "timeRange": range(1, 1)])])), "overlap"),
            ("an audio mix with alternate track handling", "media_export_composition", composition(session, audioMix(ramps: [ramp]).merging(["audioTrackGroupHandling": .string("preserveAlternateTracks")]) { $1 }), "audioTrackGroupHandling"),
            ("an audio track that does not exist", "media_export_composition", composition(session, ["inputParameters": .array([.object(["audioTrackIndex": .int(9)])])]), "audio tracks"),
            ("a video track that does not exist", "media_export_composition", composition(session, ["videoComposition": .object(["renderSize": .object(["width": .int(64), "height": .int(64)]), "frameDuration": time(1, 30), "layerInstructions": .array([.object(["videoTrackIndex": .int(9)])])])]), "video tracks"),
            ("a frame duration below the limit", "media_export_composition", composition(session, ["videoComposition": .object(["renderSize": .object(["width": .int(64), "height": .int(64)]), "frameDuration": time(1, Int(Int32.max)), "layerInstructions": .array([.object(["videoTrackIndex": .int(0)])])])]), "at least 1/"),
            ("a composition that lasts a day and more", "media_export_composition", composition(session, [:], at: time(ToolCatalog.compositionSecondsLimit, 1)), "at most"),
            ("retimings that stretch a composition past the limit", "media_export_composition", composition(session, ["scaleTimeRanges": .array([.object(["timeRange": range(0, 2), "duration": time(80_000)]), .object(["timeRange": range(0, 40_000), "duration": time(ToolCatalog.compositionSecondsLimit)])])]), "at most \(ToolCatalog.compositionSecondsLimit) are allowed"),
            ("a segment beyond its source", "media_export_composition", composition(session, [:], timeRange: range(0, 99)), "must have a duration"),
            ("a metadata identifier with no key", "media_export_asset", ["url": session.path("clip.mov"), "outputURL": .string(session.fresh("m.mov")), "metadata": .array([.object(["identifier": .string("com.apple.quicktime.mdta/"), "value": .string("x")])])].merging(anyPreset) { $1 }, "AVMetadataIdentifier"),
            ("a metadata identifier in no key space", "media_export_asset", ["url": session.path("clip.mov"), "outputURL": .string(session.fresh("m.mov")), "metadata": .array([.object(["identifier": .string("nowhere/key"), "value": .string("x")])])].merging(anyPreset) { $1 }, "AVMetadataIdentifier"),
            ("a language tag that is not BCP 47", "media_export_asset", ["url": session.path("clip.mov"), "outputURL": .string(session.fresh("m.mov")), "metadata": .array([.object(["identifier": .string("mdta/com.apple.quicktime.title"), "value": .string("x"), "extendedLanguageTag": .string("not a tag")])])].merging(anyPreset) { $1 }, "BCP 47"),
            ("a trim outside the asset", "media_export_asset", ["url": session.path("clip.mov"), "outputURL": .string(session.fresh("t.mov")), "timeRange": range(3, 9)].merging(anyPreset) { $1 }, "lie inside"),
            ("an unknown preset", "media_export_asset", ["url": session.path("clip.mov"), "outputURL": .string(session.fresh("t.mov")), "presetName": .string("Nope"), "outputFileType": .string("com.apple.quicktime-movie")], "not a preset"),
            ("a movie track that does not exist", "media_update_movie", ["url": session.path("clip.mov"), "outputURL": .string(session.fresh("u.mov")), "tracks": .array([.object(["trackID": .int(77), "isEnabled": .bool(false)])])], "tracks"),
            ("an association to a track that does not exist", "media_update_movie", ["url": session.path("clip.mov"), "outputURL": .string(session.fresh("u.mov")), "tracks": .array([.object(["trackID": .int(1), "associations": .array([.object(["toTrackID": .int(77), "type": .string("chapterList")])])])])], "no track 77"),
            ("a caption track that does not exist", "media_read_captions", ["url": session.path("clip.mov"), "trackID": .int(999)], "no track 999"),
            ("a track that is not a caption track", "media_read_captions", ["url": session.path("clip.mov"), "trackID": .int(1)], "not a text, closed caption or subtitle track"),
            ("a frame of an audio file", "media_get_video_frame", ["url": session.path("tone.wav"), "time": time(1)], "no video track"),
            ("a caption with no duration", "media_write_captions", ["outputURL": .string(session.fresh("c.scc")), "fileType": .string("SCC"), "captions": .array([.object(["text": .string("a"), "timeRange": range(0, 0)])])], "longer than zero"),
            ("overlapping captions", "media_write_captions", ["outputURL": .string(session.fresh("c.scc")), "fileType": .string("SCC"), "captions": .array([.object(["text": .string("a"), "timeRange": range(0, 5)]), .object(["text": .string("b"), "timeRange": range(1, 1)])])], "overlap"),
            ("a caption beyond the time code", "media_write_captions", ["outputURL": .string(session.fresh("c.scc")), "fileType": .string("SCC"), "captions": .array([.object(["text": .string("a"), "timeRange": range(Int(Int64.max / 4), 1)])])], "must end by"),
            ("more audio channels than a standard format has", "media_render_audio", ["url": session.path("tone.wav"), "outputURL": .string(session.fresh("r.wav")), "AVFormatIDKey": .string("linearPCM"), "AVNumberOfChannelsKey": .int(3), "effects": .array([.object(["type": .string("delay")])])], "no standard format"),
            ("an equalizer band beyond its range", "media_render_audio", ["url": session.path("tone.wav"), "outputURL": .string(session.fresh("r.wav")), "AVFormatIDKey": .string("linearPCM"), "effects": .array([.object(["type": .string("equalizer"), "bands": .array([.object(["filterType": .string("parametric"), "frequency": .int(5), "bandwidth": .int(1), "gain": .int(0)])])])])], "20.0 to 20000.0"),
            ("a time pitch rate beyond its range", "media_render_audio", ["url": session.path("tone.wav"), "outputURL": .string(session.fresh("r.wav")), "AVFormatIDKey": .string("linearPCM"), "effects": .array([.object(["type": .string("timePitch"), "rate": .int(33)])])], "from 0.03125 to 32.0"),
            ("a sample rate beyond its range", "media_convert_audio", ["url": session.path("tone.wav"), "outputURL": .string(session.fresh("a.wav")), "AVFormatIDKey": .string("linearPCM"), "AVSampleRateKey": .int(1)], "8000.0 to 384000.0"),
            ("an opus rate Apple does not offer", "media_convert_audio", ["url": session.path("tone.wav"), "outputURL": .string(session.fresh("a.caf")), "AVFormatIDKey": .string("opus"), "AVSampleRateKey": .int(44100)], "opus"),
            ("playing a file that is not there", "media_play_audio", ["url": session.path("nothere.wav")], "Nothing exists"),
            ("controlling playback before any", "media_control_playback", ["action": .string("pause")], "Nothing has been started"),
        ]
        for (label, tool, arguments, expected) in refused {
            let output = await session.call(tool, arguments)
            #expect(output.isError, "\(label) was not refused: \(output.text.prefix(200))")
            #expect(output.text.contains(expected), "\(label): \(output.text.prefix(300))")
        }
    }

    @Test("A volume point at the start or the end of a ramp is accepted by AVFoundation and exports")
    func volumeAtRampEdges() async throws {
        let session = try await session()
        for edge in [0, 2] {
            let ramp: Value = .object(["fromStartVolume": .int(0), "toEndVolume": .int(1), "timeRange": range(0, 2)])
            let started = await session.call("media_export_composition", composition(session, audioMix([.object(["at": time(edge), "volume": .int(1)])], ramps: [ramp])))
            let report = try await session.finished(started)
            #expect(report.contains("\"state\":\"completed\""), Comment(rawValue: report))
        }
    }

    @Test("Each write tool produces a real file from generated input")
    func writeTools() async throws {
        let session = try await session()
        func expectCompleted(_ started: ToolOutput, _ label: String) async throws {
            let report = try await session.finished(started)
            #expect(report.contains("\"state\":\"completed\""), "\(label): \(report.prefix(400))")
        }
        let passthrough: [String: Value] = ["presetName": .string("AVAssetExportPresetPassthrough"), "outputFileType": .string("com.apple.quicktime-movie")]
        try await expectCompleted(await session.call("media_export_asset", ["url": session.path("clip.mov"), "outputURL": .string(session.fresh("p.mov")), "timeRange": range(1, 2)].merging(passthrough) { $1 }), "passthrough trim")
        try await expectCompleted(await session.call("media_export_composition", composition(session, [
            "scaleTimeRanges": .array([.object(["timeRange": range(0, 2), "duration": time(1)])]),
            "videoComposition": .object(["renderSize": .object(["width": .int(64), "height": .int(48)]), "frameDuration": time(1, 10), "layerInstructions": .array([.object(["videoTrackIndex": .int(0), "opacities": .array([.object(["at": time(0), "opacity": .double(0.5)])])])])]),
        ])), "composition")
        try await expectCompleted(await session.call("media_update_movie", ["url": session.path("clip.mov"), "outputURL": .string(session.fresh("u.mov")), "tracks": .array([.object(["trackID": .int(1), "isEnabled": .bool(true), "alternateGroupID": .int(0)])])]), "update")
        try await expectCompleted(await session.call("media_convert_audio", ["url": session.path("tone.wav"), "outputURL": .string(session.fresh("a.m4a")), "AVFormatIDKey": .string("mpeg4AAC")]), "convert")
        try await expectCompleted(await session.call("media_render_audio", ["url": session.path("tone.wav"), "outputURL": .string(session.fresh("r.wav")), "AVFormatIDKey": .string("linearPCM"), "tailSeconds": .int(1), "effects": .array([.object(["type": .string("reverb"), "preset": .string("plate")]), .object(["type": .string("timePitch"), "rate": .int(2)])])]), "render")
        let scc = await session.call("media_write_captions", ["outputURL": .string(session.fresh("c.scc")), "fileType": .string("SCC"), "captions": .array([.object(["text": .string("Hello"), "timeRange": range(0, 2)])])])
        #expect(!scc.isError, Comment(rawValue: scc.text))
        let frames = await session.call("media_save_video_frames", ["url": session.path("clip.mov"), "times": .array([time(0), time(2)]), "outputDirectory": .string(session.fresh("frames"))])
        #expect(!frames.isError, Comment(rawValue: frames.text))
        let frame = await session.call("media_get_video_frame", ["url": session.path("clip.mov"), "time": time(1)])
        #expect(frame.content.count == 2)
    }

    @Test("A running export is cancelled, reports cancelled and leaves no file")
    func cancelRunning() async throws {
        let session = try await session()
        let output = session.fresh("long.mov")
        let started = await session.call("media_export_composition", composition(session, [:], at: time(ToolCatalog.compositionSecondsLimit - 2, 1)).merging(["outputURL": .string(output)]) { $1 })
        #expect(!started.isError, Comment(rawValue: started.text))
        let id = session.identifier(of: started)
        var running = await session.call("media_get_export", ["exportID": .string(id)])
        while !running.text.contains("\"state\":\"exporting\"") {
            try await Task.sleep(for: .milliseconds(5))
            running = await session.call("media_get_export", ["exportID": .string(id)])
        }
        let cancelled = await session.call("media_cancel_export", ["exportID": .string(id), "confirm": true, "expected_name": .string((output as NSString).lastPathComponent)])
        #expect(cancelled.text.contains("\"state\":\"cancelled\""), Comment(rawValue: cancelled.text))
        #expect(!FileManager.default.fileExists(atPath: output))
    }

    @Test("A failed export reports why and leaves no file")
    func failedLeavesNothing() async throws {
        let session = try await session()
        let output = session.fresh("tiny.mov")
        let started = await session.call("media_export_asset", ["url": session.path("clip.mov"), "outputURL": .string(output), "fileLengthLimit": .int(1), "presetName": .string("AVAssetExportPresetPassthrough"), "outputFileType": .string("com.apple.quicktime-movie")])
        let report = try await session.finished(started)
        #expect(report.contains("\"state\":\"failed\""), Comment(rawValue: report))
        #expect(!FileManager.default.fileExists(atPath: output))
    }

    @Test("A job never deletes a file it did not create")
    func foreignFileIsKept() async throws {
        let session = try await session()
        let scope = PathScope(store: session.store)
        let source = try scope.resolve(session.path("tone.wav").stringValue ?? "")
        for target in ["a.m4a", "b.wav"] {
            let output = try scope.resolveForWrite(session.fresh(target))
            let prepared = try await session.store.prepareAudioConversion(
                source, output: output, request: AudioConversionRequest(formatID: target.hasSuffix("m4a") ? "mpeg4AAC" : "linearPCM", downmix: false, dither: false))
            try Data("someone else's file".utf8).write(to: URL(fileURLWithPath: output.path))
            let id = try session.jobs.start(tool: "t", job: prepared)
            while try session.jobs.snapshots(matching: id).first?.state == .exporting { try await Task.sleep(for: .milliseconds(5)) }
            let snapshot = try #require(try session.jobs.snapshots(matching: id).first)
            guard case .failed(let reason) = snapshot.state else {
                Issue.record("the job did not fail: \(snapshot.state)")
                continue
            }
            #expect(reason.contains("never overwrites"))
            #expect(try String(contentsOfFile: output.path, encoding: .utf8) == "someone else's file")
        }
    }
}
