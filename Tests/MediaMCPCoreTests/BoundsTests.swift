import Foundation
import Testing

@testable import MediaMCPCore

@Suite("Bounds")
struct BoundsTests {

    private func tools(_ store: FakeMediaStore) -> MediaTools {
        MediaTools(store: store)
    }

    @Test("Every listing stays inside a result however wide its rows and however many exist")
    func listingsFit() async {
        let store = FakeMediaStore()
        store.rowCount = 500
        let source: Value = .string("/media/a.mov")
        let calls: [(String, [String: Value])] = [
            ("media_get_asset", ["url": source, "limit": .int(100)]),
            ("media_list_metadata", ["url": source, "limit": .int(100)]),
            ("media_list_chapters", ["url": source, "limit": .int(80)]),
            ("media_read_captions", ["url": source, "trackID": .int(1), "limit": .int(50)]),
            ("media_list_export_presets", ["url": source, "limit": .int(100)]),
        ]
        for (name, arguments) in calls {
            let output = await tools(store).handle(ToolCall(name: name, arguments: arguments))
            #expect(!output.isError, "\(name)")
            #expect(output.text.utf16.count <= ToolStandard.longestResult, "\(name) is \(output.text.utf16.count) long")
            #expect(!output.text.contains("Cut at \(ToolStandard.longestResult)"), "\(name) relied on the guard")
        }
    }

    @Test("A long value is clipped, numbered, and the result names the call that reads it whole")
    func clipping() async {
        let store = FakeMediaStore()
        let output = await tools(store).handle(ToolCall(name: "media_list_metadata", arguments: ["url": .string("/media/a.mov")]))
        #expect(output.text.contains("value is clipped to \(ToolCatalog.metadataValueWidth) characters in each row. Read one in full with media_list_metadata with item="))
        #expect(output.text.contains("\"item\":1") && output.text.contains("\"item\":3"))
        let chapters = await tools(store).handle(ToolCall(name: "media_list_chapters", arguments: ["url": .string("/media/a.mov")]))
        #expect(chapters.text.contains("title is clipped to \(ToolCatalog.chapterTitleWidth) characters in each row. Read one in full with media_list_chapters with item="))
        let captions = await tools(store).handle(ToolCall(name: "media_read_captions", arguments: ["url": .string("/media/a.mov"), "trackID": .int(1)]))
        #expect(captions.text.contains("text is clipped to \(ToolCatalog.captionTextWidth) characters in each row. Read one in full with media_read_captions with item="))
    }

    @Test("A page says where it sits and where the next one starts")
    func paging() async {
        let store = FakeMediaStore()
        store.rowCount = 120
        store.fieldWidth = 4
        let output = await tools(store).handle(ToolCall(name: "media_list_export_presets", arguments: ["url": .string("/media/a.mov")]))
        #expect(output.text.hasPrefix("Showing 1–\(ToolCatalog.defaultPresetLimit) of 120 presets. Pass offset=\(ToolCatalog.defaultPresetLimit)"))
        let last = await tools(store).handle(ToolCall(name: "media_list_export_presets", arguments: ["url": .string("/media/a.mov"), "offset": .int(100), "limit": .int(100)]))
        #expect(last.text.contains("That is all."))
    }

    @Test("The second page starts where the first one ended")
    func secondPage() async {
        let store = FakeMediaStore()
        store.rowCount = 60
        store.fieldWidth = 2
        func names(_ text: String) -> [String] { text.split(separator: "\n").filter { $0.contains("Preset") }.map { String($0) } }
        let first = await tools(store).handle(ToolCall(name: "media_list_export_presets", arguments: ["url": .string("/media/a.mov"), "limit": .int(25)]))
        let second = await tools(store).handle(ToolCall(name: "media_list_export_presets", arguments: ["url": .string("/media/a.mov"), "limit": .int(25), "offset": .int(25)]))
        #expect(names(first.text).last?.contains("Preset24") == true)
        #expect(names(second.text).first?.contains("Preset25") == true)
        #expect(second.text.hasPrefix("Showing 26–50 of 60 presets. Pass offset=50"))
    }

    @Test("A number outside its range is moved and reported")
    func clamping() async {
        let output = await tools(FakeMediaStore()).handle(ToolCall(name: "media_list_chapters", arguments: ["url": .string("/media/a.mov"), "limit": .int(0), "offset": .int(-5)]))
        #expect(output.text.contains("limit=0 is outside 1–80; 1 was used."))
        #expect(output.text.contains("offset=-5 is outside"))
    }

    @Test("Every tool description and the instructions quote the constants they state")
    func constantsQuoted() {
        #expect(MediaMCPServer.instructions.contains("\(Int(ToolCatalog.callTimeout.components.seconds)) seconds"))
        let listed = ToolCatalog.all().first { $0.name == "media_get_asset" }?.description ?? ""
        #expect(listed.contains("\(ToolCatalog.defaultTrackLimit) tracks"))
        let images = ToolCatalog.all().first { $0.name == "media_get_video_frame" }?.description ?? ""
        #expect(images.contains("\(ToolCatalog.largestImageBytes) bytes"))
        #expect(images.contains("\(Int(ToolCatalog.imageSizeRange.upperBound)) pixels"))
    }

    @Test("The time a call may take stays inside the standard's limit")
    func timeLimits() {
        #expect(ToolCatalog.callTimeout < ToolStandard.timeLimit)
        #expect(ToolCatalog.imageBatchTimeout < ToolCatalog.callTimeout)
    }
}
