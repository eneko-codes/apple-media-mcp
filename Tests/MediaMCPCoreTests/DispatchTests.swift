import Foundation
import Testing

@testable import MediaMCPCore

@Suite("Dispatch")
struct DispatchTests {

    private func tools(_ store: FakeMediaStore = FakeMediaStore(), jobs: ExportJobs? = nil) -> MediaTools {
        MediaTools(store: store, jobs: jobs)
    }

    private func call(_ tools: MediaTools, _ name: String, _ arguments: [String: Value]) async -> ToolOutput {
        await tools.handle(ToolCall(name: name, arguments: arguments))
    }

    private func settled(_ tools: MediaTools) async {
        while true {
            let report = await call(tools, "media_get_export", [:])
            let running = ["exporting", "pending", "waiting"].contains { report.text.contains("\"state\":\"\($0)\"") }
            if !running { return }
            await Task.yield()
        }
    }

    private let source: Value = .string("/media/a.mov")

    @Test("An argument a tool does not list is refused before the store is touched")
    func unknownArgument() async {
        let store = FakeMediaStore()
        let output = await call(tools(store), "media_get_asset", ["url": source, "path": .string("x")])
        #expect(output.isError)
        #expect(output.text.contains("Not an argument"))
        #expect(store.touched == 0)
    }

    @Test("A path the sandbox refuses to read is refused before the store is touched, with the tool that chooses it named")
    func readRefused() async {
        let store = FakeMediaStore()
        store.reading = .macOSRefused
        for name in [ToolCatalog.getAssetName, ToolCatalog.listMetadataName, ToolCatalog.listChaptersName, ToolCatalog.generateImageName] {
            var arguments: [String: Value] = ["url": .string("/etc/passwd")]
            if name == ToolCatalog.generateImageName { arguments["time"] = time(0) }
            let output = await call(tools(store), name, arguments)
            #expect(output.isError && output.failure == "ToolError.macOSRefused", "\(name)")
            #expect(output.text.contains("outside the folders the person chose") && output.text.contains("media_choose_folder"))
            #expect(output.objects == [TouchedObject(name: "passwd", identifier: "/etc/passwd")])
        }
        #expect(store.touched == 0)
    }

    @Test("A write the sandbox or the folder's mode refuses, or onto an existing path, is refused before the store is touched")
    func writeGuards() async {
        let store = FakeMediaStore()
        store.existing = ["/out/there.m4a"]
        let base: [String: Value] = [
            "url": source, "presetName": .string("AVAssetExportPresetAppleM4A"),
            "outputFileType": .string("com.apple.m4a-audio"),
        ]
        var refused = base
        refused["outputURL"] = .string("/media/new.m4a")
        var existing = base
        existing["outputURL"] = .string("/out/there.m4a")
        store.creating = .macOSRefused
        let sandbox = await call(tools(store), "media_export_asset", refused)
        #expect(sandbox.isError && sandbox.failure == "ToolError.macOSRefused" && sandbox.text.contains("media_choose_folder"))
        store.creating = .modeRefused
        #expect(await call(tools(store), "media_export_asset", refused).failure == "ToolError.filePermissionRefused")
        #expect(await call(tools(store), "media_export_asset", existing).text.contains("never overwrites"))
        #expect(store.touched == 0)
    }

    @Test("A result and a failure both name the files of the call")
    func objects() async {
        let store = FakeMediaStore()
        let done = await call(tools(store), "media_get_asset", ["url": .string("/media/a.mov")])
        #expect(done.objects == [TouchedObject(name: "a.mov", identifier: "/media/a.mov")])
        let started = await call(tools(store), "media_export_composition", [
            "outputURL": .string("~/Downloads/c.mov"), "presetName": .string("AVAssetExportPreset640x480"),
            "outputFileType": .string("com.apple.quicktime-movie"),
            "segments": .array([.object(["url": .string("/media/one.mov"), "timeRange": range(0, 2), "at": time(0)]), .object(["url": .string("/media/two.mov"), "timeRange": range(0, 2), "at": time(2)])]),
        ])
        #expect(Set(started.objects.map(\.name)) == ["c.mov", "one.mov", "two.mov"])
        store.failure = .notFound(path: "/media/a.mov")
        let failed = await call(tools(store), "media_get_asset", ["url": .string("/media/a.mov")])
        #expect(failed.isError && failed.failure == "ToolError.notFound" && failed.objects.map(\.name) == ["a.mov"])
    }

    @Test("media_get_asset passes the page and notes a limit that was moved")
    func assetPaging() async {
        let store = FakeMediaStore()
        store.rowCount = 5
        store.fieldWidth = 3
        let output = await call(tools(store), "media_get_asset", ["url": source, "limit": .int(2), "offset": .int(1)])
        #expect(!output.isError)
        #expect(output.text.contains("Showing 2–3 of 5 tracks"))
        let moved = await call(tools(store), "media_get_asset", ["url": source, "limit": .int(100_000)])
        #expect(moved.text.contains("limit=100000 is outside 1–100"))
    }

    @Test("media_list_metadata forwards format and trackID")
    func metadataArguments() async {
        let store = FakeMediaStore()
        _ = await call(tools(store), "media_list_metadata", ["url": source, "format": .string("com.apple.quicktime.mdta"), "trackID": .int(2)])
        #expect(store.lastMetadataRequest?.format == "com.apple.quicktime.mdta")
        #expect(store.lastMetadataRequest?.trackID == 2)
    }

    @Test("media_read_captions parses its time range")
    func captionArguments() async {
        let store = FakeMediaStore()
        _ = await call(tools(store), "media_read_captions", ["url": source, "trackID": .int(4), "timeRange": range(1, 2, 1000)])
        #expect(store.lastCaptionRead?.trackID == 4)
        #expect(store.lastCaptionRead?.range == MediaTimeRange(start: MediaTime(value: 1, timescale: 1000), duration: MediaTime(value: 2, timescale: 1000)))
    }

    @Test("A time with a zero timescale or a negative value is refused")
    func badTimes() async {
        let store = FakeMediaStore()
        #expect(await call(tools(store), "media_get_video_frame", ["url": source, "time": time(1, 0)]).isError)
        #expect(await call(tools(store), "media_get_video_frame", ["url": source, "time": time(-1, 1)]).isError)
        #expect(await call(tools(store), "media_get_video_frame", ["url": source, "time": .string("1")]).isError)
        #expect(store.touched == 0)
    }

    @Test("media_get_video_frame answers with text and one image, and fills in a maximum size")
    func imageOutput() async {
        let store = FakeMediaStore()
        let output = await call(tools(store), "media_get_video_frame", ["url": source, "time": time(2)])
        #expect(output.content.count == 2)
        guard case .image(_, let mime) = output.content[1] else {
            Issue.record("no image block")
            return
        }
        #expect(mime == "image/jpeg")
        #expect(store.lastImageRequest?.maximumSize == MediaSize(width: 1568, height: 1568))
        #expect(store.lastImageRequest?.appliesPreferredTrackTransform == true)
    }

    @Test("A maximumSize above 1568 pixels is moved to it and reported")
    func imageSizeLimit() async {
        let store = FakeMediaStore()
        let output = await call(tools(store), "media_get_video_frame", ["url": source, "time": time(0), "maximumSize": .object(["width": .int(4000), "height": .int(100)])])
        #expect(!output.isError)
        #expect(output.text.contains("maximumSize.width=4000.0 is outside 1.0–1568.0; 1568.0 was used."))
        #expect(store.lastImageRequest?.maximumSize == MediaSize(width: 1568, height: 100))
    }

    @Test("media_list_media_selection pages its options")
    func selectionPaging() async {
        let store = FakeMediaStore()
        store.rowCount = 30
        let output = await call(tools(store), "media_list_media_selection", ["url": source, "mediaCharacteristic": .string("audible"), "limit": .int(10), "offset": .int(10)])
        #expect(output.text.contains("Showing 11–20 of 30 options. Pass offset=20 for the next page."))
        #expect(output.text.contains("Option 10") && !output.text.contains("Option 20"))
    }

    @Test("media_save_video_frames says what was not attempted")
    func imageBatch() async {
        let store = FakeMediaStore()
        store.rowCount = 1
        let output = await call(tools(store), "media_save_video_frames", ["url": source, "times": .array([time(0), time(1)]), "outputDirectory": .string("/out/frames"), "format": .string("jpeg")])
        #expect(!output.isError)
        #expect(output.text.contains("Partial"))
        #expect(store.lastImageBatch?.format == "jpeg")
        let tooMany = await call(tools(store), "media_save_video_frames", ["url": source, "times": .array(Array(repeating: time(0), count: 101)), "outputDirectory": .string("/out/frames")])
        #expect(tooMany.isError)
    }

    @Test("An export starts a job that media_get_export reports as completed")
    func exportJob() async throws {
        let store = FakeMediaStore()
        let tools = tools(store)
        let started = await call(tools, "media_export_asset", [
            "url": source, "outputURL": .string("/out/a.m4a"), "presetName": .string("AVAssetExportPresetAppleM4A"),
            "outputFileType": .string("com.apple.m4a-audio"), "timeRange": range(1, 2),
            "metadata": .array([.object(["identifier": .string("mdta/com.apple.quicktime.title"), "value": .string("T")])]),
            "metadataItemFilter": .string("forSharing"), "fileLengthLimit": .int(5000),
        ])
        #expect(!started.isError)
        let request = try #require(store.lastExport?.request)
        #expect(request.presetName == "AVAssetExportPresetAppleM4A")
        #expect(request.timeRange?.duration.value == 2)
        #expect(request.metadata?.count == 1)
        #expect(request.metadataItemFilterForSharing)
        #expect(request.fileLengthLimit == 5000)
        await settled(tools)
        let report = await call(tools, "media_get_export", [:])
        #expect(report.text.contains("\"state\":\"completed\""))
        #expect(report.text.contains("/out/a.m4a"))
    }

    @Test("A running job reports exporting with progress and can be cancelled")
    func cancel() async throws {
        let store = FakeMediaStore()
        store.holdJobs = true
        let removed = Removals()
        let tools = tools(store, jobs: ExportJobs(removePartialOutput: { removed.add($0) }))
        let started = await call(tools, "media_export_asset", [
            "url": source, "outputURL": .string("/out/long.mov"), "presetName": .string("AVAssetExportPresetPassthrough"),
            "outputFileType": .string("com.apple.quicktime-movie"),
        ])
        let id = "/out/long.mov"
        #expect(started.text.contains("its exportID is /out/long.mov."))
        var running = await call(tools, "media_get_export", ["exportID": .string(id)])
        while !running.text.contains("\"progress\":0.25") {
            await Task.yield()
            running = await call(tools, "media_get_export", ["exportID": .string(id)])
        }
        #expect(running.text.contains("\"state\":\"exporting\""))
        let clash = await call(tools, "media_export_asset", [
            "url": source, "outputURL": .string("/out/long.mov"), "presetName": .string("AVAssetExportPresetPassthrough"),
            "outputFileType": .string("com.apple.quicktime-movie"),
        ])
        #expect(clash.text.contains("still running"))
        let unconfirmed = await call(tools, "media_cancel_export", ["exportID": .string(id), "expected_name": "long.mov"])
        #expect(unconfirmed.isError && unconfirmed.text.contains("confirm"))
        #expect(removed.paths.isEmpty)
        let wrong = await call(tools, "media_cancel_export", ["exportID": .string(id), "confirm": true, "expected_name": "short.mov"])
        #expect(wrong.isError && wrong.failure == "ToolError.nameMismatch")
        #expect(wrong.text.contains("'long.mov', not 'short.mov'"))
        #expect(removed.paths.isEmpty)
        let stillRunning = await call(tools, "media_get_export", ["exportID": .string(id)])
        #expect(stillRunning.text.contains("\"state\":\"exporting\""))
        let cancelled = await call(tools, "media_cancel_export", ["exportID": .string(id), "confirm": true, "expected_name": " LONG.mov "])
        #expect(cancelled.text.contains("\"state\":\"cancelled\""))
        #expect(removed.paths == ["/out/long.mov"])
    }

    @Test("A failed job keeps its reason and removes the partial file")
    func failedJob() async throws {
        let store = FakeMediaStore()
        store.jobFailure = "disk full"
        let removed = Removals()
        let tools = tools(store, jobs: ExportJobs(removePartialOutput: { removed.add($0) }))
        _ = await call(tools, "media_convert_audio", [
            "url": source, "outputURL": .string("/out/a.wav"), "AVFormatIDKey": .string("linearPCM"),
        ])
        await settled(tools)
        let report = await call(tools, "media_get_export", [:])
        #expect(report.text.contains("\"state\":\"failed\""))
        #expect(report.text.contains("disk full"))
        #expect(removed.paths == ["/out/a.wav"])
    }

    @Test("A job that failed before it claimed its output does not remove what is there")
    func unclaimedOutputIsKept() async throws {
        let removed = Removals()
        let jobs = ExportJobs(removePartialOutput: { removed.add($0) })
        let scope = PathScope(store: FakeMediaStore())
        let output = try scope.resolveForWrite("/out/theirs.mov")
        let id = try jobs.start(tool: "t", job: PreparedJob(output: output) { _ in throw ToolError.outputExists(path: output.path) })
        while try jobs.snapshots(matching: id).first?.state == .exporting { await Task.yield() }
        #expect(try jobs.snapshots(matching: id).first?.state != .exporting)
        #expect(removed.paths.isEmpty)
    }

    @Test("A long job error is clipped with its notice")
    func longJobError() async throws {
        let store = FakeMediaStore()
        store.jobFailure = String(repeating: "e", count: 3000)
        let tools = tools(store)
        _ = await call(tools, "media_convert_audio", ["url": source, "outputURL": .string("/out/a.wav"), "AVFormatIDKey": .string("linearPCM")])
        await settled(tools)
        let report = await call(tools, "media_get_export", [:])
        #expect(report.text.contains("error is clipped to \(ToolCatalog.jobErrorWidth) characters in each row. Read one in full with media_get_export with exportID"))
    }

    @Test("An unknown export id is an error")
    func unknownExport() async {
        #expect(await call(tools(), "media_get_export", ["exportID": .string("nope")]).isError)
        #expect(await call(tools(), "media_cancel_export", ["exportID": .string("nope"), "confirm": true, "expected_name": "nope"]).isError)
    }

    @Test("Audio output settings must suit the container")
    func audioSettings() async {
        let store = FakeMediaStore()
        func convert(_ output: String, _ extra: [String: Value]) async -> ToolOutput {
            var arguments: [String: Value] = ["url": source, "outputURL": .string(output)]
            arguments.merge(extra) { _, new in new }
            return await call(tools(store), "media_convert_audio", arguments)
        }
        #expect(await convert("/out/a.wav", ["AVFormatIDKey": .string("mpeg4AAC")]).isError)
        #expect(await convert("/out/a.m4a", ["AVFormatIDKey": .string("flac")]).isError)
        #expect(await convert("/out/a.mp3", ["AVFormatIDKey": .string("linearPCM")]).isError)
        #expect(await convert("/out/a.m4a", ["AVFormatIDKey": .string("mpeg4AAC"), "AVLinearPCMBitDepthKey": .int(16)]).isError)
        #expect(await convert("/out/a.wav", ["AVFormatIDKey": .string("linearPCM"), "AVEncoderBitRateKey": .int(64000)]).isError)
        #expect(await convert("/out/a.wav", ["AVFormatIDKey": .string("linearPCM"), "AVLinearPCMBitDepthKey": .int(20)]).isError)
        #expect(await convert("/out/a.wav", ["AVFormatIDKey": .string("linearPCM"), "AVLinearPCMBitDepthKey": .int(24), "dither": .bool(true)]).isError)
        #expect(await convert("/out/a.caf", ["AVFormatIDKey": .string("opus")]).isError)
        #expect(await convert("/out/a.caf", ["AVFormatIDKey": .string("opus"), "AVSampleRateKey": .int(44100)]).isError)
        #expect(store.touched == 0)
        let accepted = await convert("/out/a.caf", ["AVFormatIDKey": .string("opus"), "AVSampleRateKey": .int(48000)])
        #expect(!accepted.isError)
        #expect(store.lastConversion?.formatID == "opus")
        let pcm = await convert("/out/b.aiff", ["AVFormatIDKey": .string("linearPCM"), "AVLinearPCMBitDepthKey": .int(16), "dither": .bool(true), "downmix": .bool(true), "AVSampleRateConverterAlgorithmKey": .string("mastering")])
        #expect(!pcm.isError, Comment(rawValue: pcm.text))
        #expect(store.lastConversion?.dither == true && store.lastConversion?.downmix == true)
        #expect(store.lastConversion?.sampleRateConverterAlgorithm == "mastering")
    }

    @Test("media_render_audio parses every effect and refuses values out of range")
    func renderEffects() async {
        let store = FakeMediaStore()
        let effects: [Value] = [
            .object(["type": .string("timePitch"), "rate": .double(2), "pitch": .int(-300)]),
            .object(["type": .string("varispeed"), "rate": .double(0.5)]),
            .object(["type": .string("equalizer"), "globalGain": .int(3), "bands": .array([.object(["filterType": .string("lowPass"), "frequency": .int(1000), "bandwidth": .double(0.5), "gain": .int(0)])])]),
            .object(["type": .string("reverb"), "preset": .string("cathedral"), "wetDryMix": .int(40)]),
            .object(["type": .string("delay"), "delayTime": .double(0.3)]),
            .object(["type": .string("distortion"), "preset": .string("multiEcho1")]),
        ]
        let output = await call(tools(store), "media_render_audio", [
            "url": source, "outputURL": .string("/out/r.wav"), "AVFormatIDKey": .string("linearPCM"),
            "tailSeconds": .int(2), "effects": .array(effects),
        ])
        #expect(!output.isError)
        #expect(store.lastRender?.effects.count == 6)
        #expect(store.lastRender?.tailSeconds == 2)
        for bad: Value in [
            .object(["type": .string("timePitch"), "rate": .int(100)]),
            .object(["type": .string("varispeed"), "rate": .int(10)]),
            .object(["type": .string("reverb"), "preset": .string("nope")]),
            .object(["type": .string("delay"), "color": .string("red")]),
            .object(["type": .string("echo")]),
        ] {
            let refused = await call(tools(store), "media_render_audio", [
                "url": source, "outputURL": .string("/out/r2.wav"), "AVFormatIDKey": .string("linearPCM"), "effects": .array([bad]),
            ])
            #expect(refused.isError)
        }
    }

    @Test("media_export_composition parses segments, retiming, audio mix and video layers")
    func composition() async throws {
        let store = FakeMediaStore()
        var arguments: [String: Value] = [
            "outputURL": .string("/out/c.mov"), "presetName": .string("AVAssetExportPreset640x480"), "outputFileType": .string("com.apple.quicktime-movie"),
            "segments": .array([.object(["url": source, "timeRange": range(0, 2), "at": time(0)])]),
            "scaleTimeRanges": .array([.object(["timeRange": range(0, 2), "duration": time(1)])]),
            "inputParameters": .array([.object(["audioTrackIndex": .int(0), "volumes": .array([.object(["at": time(0), "volume": .double(0.5)])]), "volumeRamps": .array([.object(["fromStartVolume": .int(0), "toEndVolume": .int(1), "timeRange": range(0, 1)])]), "audioTimePitchAlgorithm": .string("spectral")])]),
            "videoComposition": .object([
                "renderSize": .object(["width": .int(320), "height": .int(240)]), "frameDuration": time(1, 30),
                "colorPrimaries": .string("ITU_R_709_2"),
                "layerInstructions": .array([.object(["videoTrackIndex": .int(0), "opacities": .array([.object(["at": time(0), "opacity": .double(0.5)])]), "cropRectangles": .array([.object(["at": time(0), "rectangle": .object(["x": .int(0), "y": .int(0), "width": .int(10), "height": .int(10)])])]), "transforms": .array([.object(["at": time(0), "transform": .object(["a": .int(1), "b": .int(0), "c": .int(0), "d": .int(1), "tx": .int(5), "ty": .int(5)])])])])]),
            ]),
        ]
        let output = await call(tools(store), "media_export_composition", arguments)
        #expect(!output.isError, Comment(rawValue: output.text))
        let request = try #require(store.lastComposition)
        #expect(request.segments.count == 1 && request.scales.count == 1)
        #expect(request.audioParameters.first?.ramps.count == 1)
        #expect(request.video?.layerInstructions.first?.opacities.first?.opacity == 0.5)
        #expect(request.video?.frameDuration == MediaTime(value: 1, timescale: 30))

        arguments["outputURL"] = .string("/out/c2.mov")
        arguments["audioTrackGroupHandling"] = .string("preserveAlternateTracks")
        let clash = await call(tools(store), "media_export_composition", arguments)
        #expect(clash.isError && clash.text.contains("audioTrackGroupHandling"))
    }

    @Test("Overlapping volume ramps are refused")
    func compositionRefusals() async {
        let store = FakeMediaStore()
        let overlapping: Value = .array([.object(["audioTrackIndex": .int(0), "volumeRamps": .array([
            .object(["fromStartVolume": .int(0), "toEndVolume": .int(1), "timeRange": range(0, 2)]),
            .object(["fromStartVolume": .int(0), "toEndVolume": .int(1), "timeRange": range(1, 2)]),
        ])])])
        let base: [String: Value] = [
            "outputURL": .string("/out/c.mov"), "presetName": .string("AVAssetExportPreset640x480"), "outputFileType": .string("com.apple.quicktime-movie"),
            "segments": .array([.object(["url": source, "timeRange": range(0, 2), "at": time(0)])]),
        ]
        var withRamps = base
        withRamps["inputParameters"] = overlapping
        #expect(await call(tools(store), "media_export_composition", withRamps).text.contains("overlap"))
        #expect(store.touched == 0)
    }

    @Test("media_update_movie parses track edits and refuses a repeated track")
    func movieUpdate() async throws {
        let store = FakeMediaStore()
        let track: Value = .object([
            "trackID": .int(1), "isEnabled": .bool(false), "alternateGroupID": .int(3), "extendedLanguageTag": .string("fr"),
            "preferredTransform": .object(["a": .int(0), "b": .int(1), "c": .int(-1), "d": .int(0), "tx": .int(0), "ty": .int(0)]),
            "associations": .array([.object(["toTrackID": .int(4), "type": .string("chapterList")])]),
        ])
        let output = await call(tools(store), "media_update_movie", ["url": source, "outputURL": .string("/out/u.mov"), "tracks": .array([track])])
        #expect(!output.isError, Comment(rawValue: output.text))
        let update = try #require(store.lastMovieUpdate)
        #expect(update.metadata == nil)
        #expect(update.tracks.first?.associations.first?.type == "chapterList")
        #expect(update.tracks.first?.preferredTransform?.b == 1)
        let repeated = await call(tools(store), "media_update_movie", ["url": source, "outputURL": .string("/out/u2.mov"), "tracks": .array([track, track])])
        #expect(repeated.isError)
    }

    @Test("media_write_captions needs start order and a .scc path")
    func captions() async {
        let store = FakeMediaStore()
        func caption(_ text: String, _ start: Int) -> Value { .object(["text": .string(text), "timeRange": range(start, 1)]) }
        let ok = await call(tools(store), "media_write_captions", ["outputURL": .string("/out/c.scc"), "fileType": .string("SCC"), "captions": .array([caption("a", 0), caption("b", 1)])])
        #expect(!ok.isError)
        #expect(store.lastCaptions?.captions.count == 2)
        let unordered = await call(tools(store), "media_write_captions", ["outputURL": .string("/out/d.scc"), "fileType": .string("SCC"), "captions": .array([caption("a", 5), caption("b", 1)])])
        #expect(unordered.isError)
        let wrongType = await call(tools(store), "media_write_captions", ["outputURL": .string("/out/e.scc"), "fileType": .string("appleiTT"), "captions": .array([caption("a", 0)])])
        #expect(wrongType.isError)
    }

    @Test("Playback tools validate their ranges and route to the store")
    func playback() async {
        let store = FakeMediaStore()
        let played = await call(tools(store), "media_play_audio", ["url": source, "volume": .double(0.5), "pan": .int(-1), "rate": .double(1.5), "numberOfLoops": .int(2), "currentTime": .double(3)])
        #expect(!played.isError)
        #expect(store.lastPlayback == PlaybackRequest(volume: 0.5, pan: -1, rate: 1.5, numberOfLoops: 2, currentTime: 3))
        let moved = await call(tools(store), "media_play_audio", ["url": source, "volume": .int(5)])
        #expect(moved.text.contains("volume=5.0 is outside"))
        let early = await call(tools(store), "media_play_audio", ["url": source, "currentTime": .int(-1)])
        #expect(early.text.contains("currentTime=-1.0 is outside 0.0–1000000.0; 0.0 was used."))
        let fade = await call(tools(store), "media_control_playback", ["action": .string("setVolume"), "volume": .double(0.2), "fadeDuration": .int(2)])
        #expect(!fade.isError)
        #expect(store.lastControl == PlaybackControl(action: .setVolume, volume: 0.2, fadeDuration: 2, currentTime: nil))
        #expect(await call(tools(store), "media_control_playback", ["action": .string("setVolume")]).isError)
        #expect(await call(tools(store), "media_control_playback", ["action": .string("explode")]).isError)
    }

    @Test("Playback receipts name the file, and the control call finds its object in the result")
    func playbackNames() async {
        let store = FakeMediaStore()
        let played = await call(tools(store), "media_play_audio", ["url": .string("/media/rain.wav")])
        #expect(played.text.hasPrefix("Playing rain.wav aloud."))
        #expect(played.objects == [TouchedObject(name: "rain.wav", identifier: "/media/rain.wav")])
        let paused = await call(tools(store), "media_control_playback", ["action": .string("pause")])
        #expect(paused.text.hasPrefix("Playback of rain.wav: pause."))
        #expect(paused.objects == [TouchedObject(name: "rain.wav", identifier: "/media/rain.wav")])
    }

    @Test("A playback call that outlasts the time limit says how to look before repeating it")
    func playbackTimeout() async {
        let store = FakeMediaStore()
        store.holdCalls = true
        let slow = MediaTools(store: store, timeout: .milliseconds(100), log: { _ in })
        let output = await slow.handle(ToolCall(name: "media_play_audio", arguments: ["url": source]))
        store.callGate.release()
        #expect(output.isError && output.failure == "ToolError.timedOutPlayback")
        #expect(output.text.contains("media_control_playback action=status") && !output.text.contains("output path"))
    }

    @Test("A call that outlasts the time limit is abandoned with an error")
    func timeout() async {
        let store = FakeMediaStore()
        store.holdCalls = true
        let slow = MediaTools(store: store, timeout: .milliseconds(100), log: { _ in })
        let output = await slow.handle(ToolCall(name: "media_get_asset", arguments: ["url": source]))
        store.callGate.release()
        #expect(output.isError)
        #expect(output.text.contains("did not finish"))
    }
}

final class Removals: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []

    func add(_ path: String) {
        lock.lock()
        stored.append(path)
        lock.unlock()
    }

    var paths: [String] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
}
