import Foundation
import Testing

@testable import MediaMCPCore

@Suite("Whole items, jobs and refused quantities")
struct HardeningTests {

    private let source: Value = .string("/media/a.mov")

    private func tools(_ store: FakeMediaStore = FakeMediaStore(), jobs: ExportJobs? = nil) -> MediaTools {
        MediaTools(store: store, jobs: jobs)
    }

    private func settled(_ tools: MediaTools) async {
        while true {
            let report = await call(tools, "media_get_export", [:])
            let running = ["exporting", "pending", "waiting"].contains { report.text.contains("\"state\":\"\($0)\"") }
            if !running { return }
            await Task.yield()
        }
    }

    private func call(_ tools: MediaTools, _ name: String, _ arguments: [String: Value]) async -> ToolOutput {
        await tools.handle(ToolCall(name: name, arguments: arguments))
    }

    private let readers: [(tool: String, field: String, extra: [String: Value])] = [
        ("media_list_metadata", "value", [:]),
        ("media_list_chapters", "title", [:]),
        ("media_read_captions", "text", ["trackID": .int(1)]),
    ]

    @Test("item returns one clipped value whole, and its windows follow one another")
    func wholeItem() async {
        let store = FakeMediaStore()
        store.fieldWidth = 25_000
        for reader in readers {
            var arguments = reader.extra
            arguments["url"] = source
            arguments["item"] = .int(2)
            let first = await call(tools(store), reader.tool, arguments)
            #expect(!first.isError, "\(reader.tool)")
            #expect(first.text.hasPrefix("\(reader.field): characters 1–\(ToolCatalog.defaultWindow) of 25000. Pass character_offset=\(ToolCatalog.defaultWindow) for the rest."), "\(reader.tool)")
            #expect(first.text.contains("item 2 of 3"))
            #expect(!first.text.contains("\"item\":"))
            arguments["character_offset"] = .int(ToolCatalog.defaultWindow)
            arguments["max_characters"] = .int(15_000)
            let last = await call(tools(store), reader.tool, arguments)
            #expect(last.text.hasPrefix("\(reader.field): characters 10001–25000 of 25000. That is all."), "\(reader.tool)")
            #expect(first.text.utf16.count < ToolStandard.longestResult && last.text.utf16.count < ToolStandard.longestResult)
        }
    }

    @Test("A value that fits is returned whole with no notice")
    func wholeFits() async {
        let store = FakeMediaStore()
        store.fieldWidth = 500
        let output = await call(tools(store), "media_list_metadata", ["url": source, "item": .int(1)])
        #expect(output.text.contains(String(repeating: "w", count: 500)))
        #expect(!output.text.contains("character_offset"))
    }

    @Test("item is refused past the listing, with limit or offset, and the window arguments need it")
    func itemRefusals() async {
        let store = FakeMediaStore()
        for reader in readers {
            var base = reader.extra
            base["url"] = source
            func with(_ extra: [String: Value]) async -> ToolOutput {
                await call(tools(store), reader.tool, base.merging(extra) { $1 })
            }
            #expect(await with(["item": .int(4)]).text.contains("the listing holds 3"))
            #expect(await with(["item": .int(0)]).isError)
            #expect(await with(["item": .int(1), "limit": .int(5)]).text.contains("does not apply together with item"))
            #expect(await with(["item": .int(1), "offset": .int(1)]).isError)
            #expect(await with(["character_offset": .int(5)]).text.contains("needs item"))
            #expect(await with(["max_characters": .int(5)]).text.contains("needs item"))
        }
    }

    @Test("A window outside its range is moved and reported")
    func windowMoves() async {
        let store = FakeMediaStore()
        store.fieldWidth = 30_000
        let output = await call(tools(store), "media_list_metadata", ["url": source, "item": .int(1), "max_characters": .int(1_000_000), "character_offset": .int(-4)])
        #expect(output.text.contains("max_characters=1000000 is outside 1–\(ToolCatalog.windowRange.upperBound); \(ToolCatalog.windowRange.upperBound) was used."))
        #expect(output.text.contains("character_offset=-4 is outside 0–"))
    }

    @Test("A long job failure is read whole through exportID and its window")
    func jobErrorWindow() async throws {
        let store = FakeMediaStore()
        store.jobFailure = String(repeating: "e", count: 3000)
        let tools = tools(store)
        _ = await call(tools, "media_convert_audio", ["url": source, "outputURL": .string("/out/a.wav"), "AVFormatIDKey": .string("linearPCM")])
        await settled(tools)
        let id = "/out/a.wav"
        let whole = await call(tools, "media_get_export", ["exportID": .string(id), "max_characters": .int(1000)])
        #expect(whole.text.contains("error: characters 1–1000 of"))
        #expect(whole.text.contains("Pass character_offset=1000 for the rest."))
        let rest = await call(tools, "media_get_export", ["exportID": .string(id), "character_offset": .int(2000)])
        #expect(rest.text.contains("That is all."))
        #expect(await call(tools, "media_get_export", ["character_offset": .int(5)]).isError)
        #expect(await call(tools, "media_get_export", ["exportID": .string(id), "limit": .int(5)]).isError)
    }

    @Test("A job keeps at most the retained number, replacing finished ones and refusing when all run")
    func boundedJobs() async throws {
        let finished = FakeMediaStore()
        let quick = tools(finished)
        let first = "/out/f0.wav"
        for index in 0..<(ExportJobs.retained + 1) {
            let started = await call(quick, "media_convert_audio", ["url": source, "outputURL": .string("/out/f\(index).wav"), "AVFormatIDKey": .string("linearPCM")])
            #expect(!started.isError, Comment(rawValue: started.text))
            await settled(quick)
        }
        let all = await call(quick, "media_get_export", ["limit": .int(100)])
        #expect(all.text.contains("of \(ExportJobs.retained) exports") || all.text.contains("exports, newest first"))
        #expect(!all.text.contains(first))
        #expect(await call(quick, "media_get_export", ["exportID": .string(first)]).text.contains("No export job has the exportID"))

        let running = FakeMediaStore()
        running.holdJobs = true
        let slow = tools(running)
        var ids: [String] = []
        for index in 0..<ExportJobs.retained {
            _ = await call(slow, "media_convert_audio", ["url": source, "outputURL": .string("/out/s\(index).wav"), "AVFormatIDKey": .string("linearPCM")])
            ids.append("/out/s\(index).wav")
        }
        let refused = await call(slow, "media_convert_audio", ["url": source, "outputURL": .string("/out/over.wav"), "AVFormatIDKey": .string("linearPCM")])
        #expect(refused.isError && refused.text.contains("jobs are running at once"))
        for id in ids { _ = await call(slow, "media_cancel_export", ["exportID": .string(id), "confirm": true, "expected_name": .string((id as NSString).lastPathComponent)]) }
        let after = await call(slow, "media_convert_audio", ["url": source, "outputURL": .string("/out/over.wav"), "AVFormatIDKey": .string("linearPCM")])
        #expect(!after.isError)
    }

    @Test("A job whose work fails with another error because it was cancelled reports cancelled and removes its output")
    func cancelledByOtherError() async throws {
        let removed = Removals()
        let jobs = ExportJobs(removePartialOutput: { removed.add($0) })
        let scope = PathScope(store: FakeMediaStore())
        let output = try scope.resolveForWrite("/out/c.mov")
        let id = try jobs.start(tool: "t", job: PreparedJob(output: output) { reporter in
            reporter.claimOutput()
            do { try await Task.sleep(for: .seconds(3600)) } catch { throw ToolError.storeFailure("AVFoundation stopped: -11800") }
            return .null
        })
        let snapshot = try await jobs.cancel(id, expectedName: "c.mov")
        #expect(snapshot.state == .cancelled)
        #expect(removed.paths == ["/out/c.mov"])
    }

    @Test("Quantities of a tool that writes are refused with their range")
    func writeQuantitiesRefused() async {
        let store = FakeMediaStore()
        let render = await call(tools(store), "media_render_audio", [
            "url": source, "outputURL": .string("/out/r.wav"), "AVFormatIDKey": .string("linearPCM"), "tailSeconds": .int(61),
            "effects": .array([.object(["type": .string("delay")])]),
        ])
        #expect(render.isError && render.text.contains("tailSeconds") && render.text.contains("0.0 to 60.0"))
        let images = await call(tools(store), "media_save_video_frames", [
            "url": source, "times": .array([time(0)]), "outputDirectory": .string("/out/f"),
            "maximumSize": .object(["width": .int(2000), "height": .int(100)]),
        ])
        #expect(images.isError && images.text.contains("maximumSize.width") && images.text.contains("1.0 to 1568.0"))
        #expect(store.touched == 0)
        let tool = ToolCatalog.all().first { $0.name == "media_render_audio" }
        let schema = Format.compact(tool?.inputSchema ?? .null)
        #expect(schema.contains("a value outside it is refused"))
        #expect(!schema.contains("moved to the nearest"))
    }

    @Test("Every tool that writes says in its schema that a value outside a range is refused")
    func writeSchemasSayRefused() {
        for name in ["media_export_asset", "media_export_composition", "media_update_movie", "media_convert_audio", "media_render_audio", "media_write_captions", "media_save_video_frames"] {
            let schema = Format.compact(ToolCatalog.all().first { $0.name == name }?.inputSchema ?? .null)
            #expect(!schema.contains("moved to the nearest"), "\(name)")
        }
        let reads = Format.compact(ToolCatalog.all().first { $0.name == "media_list_metadata" }?.inputSchema ?? .null)
        #expect(reads.contains("moved to the nearest"))
    }

    @Test("Captions may not overlap, lack a duration or end beyond what an SCC time code holds")
    func captionRefusals() async {
        let store = FakeMediaStore()
        func write(_ captions: [Value]) async -> ToolOutput {
            await call(tools(store), "media_write_captions", ["outputURL": .string("/out/\(UUID().uuidString).scc"), "fileType": .string("SCC"), "captions": .array(captions)])
        }
        func caption(_ start: Int, _ duration: Int) -> Value { .object(["text": .string("a"), "timeRange": range(start, duration)]) }
        #expect(await write([caption(0, 5), caption(1, 1)]).text.contains("may not overlap"))
        #expect(await write([caption(0, 0)]).text.contains("longer than zero"))
        #expect(await write([caption(ToolCatalog.captionSecondsLimit, 1)]).text.contains("must end by"))
        #expect(!(await write([caption(0, 1), caption(1, 1)])).isError)
        #expect(!(await write([caption(0, ToolCatalog.captionSecondsLimit)])).isError)
    }

    @Test("A volume point strictly inside a ramp is refused, one at its start or end is not")
    func volumeInsideRamp() async {
        let store = FakeMediaStore()
        func compose(volumeAt: Int) async -> ToolOutput {
            await call(tools(store), "media_export_composition", [
                "outputURL": .string("/out/\(UUID().uuidString).mov"), "presetName": .string("AVAssetExportPreset640x480"), "outputFileType": .string("com.apple.quicktime-movie"),
                "segments": .array([.object(["url": source, "timeRange": range(0, 4), "at": time(0)])]),
                "inputParameters": .array([.object(["audioTrackIndex": .int(0),
                    "volumes": .array([.object(["at": time(volumeAt), "volume": .int(1)])]),
                    "volumeRamps": .array([.object(["fromStartVolume": .int(0), "toEndVolume": .int(1), "timeRange": range(1, 2)])])])]),
            ])
        }
        #expect(await compose(volumeAt: 2).text.contains("strictly inside"))
        #expect(!(await compose(volumeAt: 1)).isError)
        #expect(!(await compose(volumeAt: 3)).isError)
        #expect(!(await compose(volumeAt: 0)).isError)
    }

    @Test("A composition longer than the limit and a frame duration below the frame rate limit are refused")
    func compositionLimits() async {
        let store = FakeMediaStore()
        func compose(at: Value, video: Value? = nil) async -> ToolOutput {
            var arguments: [String: Value] = [
                "outputURL": .string("/out/\(UUID().uuidString).mov"), "presetName": .string("AVAssetExportPreset640x480"), "outputFileType": .string("com.apple.quicktime-movie"),
                "segments": .array([.object(["url": source, "timeRange": range(0, 4), "at": at])]),
            ]
            if let video { arguments["videoComposition"] = video }
            return await call(tools(store), "media_export_composition", arguments)
        }
        #expect(await compose(at: time(ToolCatalog.compositionSecondsLimit, 1)).text.contains("at most \(ToolCatalog.compositionSecondsLimit) seconds"))
        func video(_ duration: Value) -> Value {
            .object(["renderSize": .object(["width": .int(64), "height": .int(64)]), "frameDuration": duration, "layerInstructions": .array([.object(["videoTrackIndex": .int(0)])])])
        }
        #expect(await compose(at: time(0), video: video(time(1, 2000))).text.contains("at least 1/\(ToolCatalog.frameRateLimit)"))
        #expect(!(await compose(at: time(0), video: video(time(1, ToolCatalog.frameRateLimit)))).isError)
    }
}
