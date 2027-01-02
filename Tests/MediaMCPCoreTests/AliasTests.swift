import Foundation
import Testing

@testable import MediaMCPCore

@Suite("Finder aliases through the tools")
struct AliasTests {

    private func folder() async throws -> URL {
        try await Fixtures.folder().resolvingSymlinksInPath()
    }

    private func alias(_ name: String, of original: URL, in folder: URL) throws -> String {
        let data = try original.bookmarkData(options: .suitableForBookmarkFile)
        try URL.writeBookmarkData(data, to: folder.appending(path: name))
        return folder.appending(path: name).path
    }

    private func call(_ name: String, _ arguments: [String: Value]) async -> ToolOutput {
        await MediaTools(store: SystemMediaStore(), log: { _ in }).handle(ToolCall(name: name, arguments: arguments))
    }

    @Test("A movie given as an alias or a file URL of one is read, and the result says which original")
    func followsAnAlias() async throws {
        let folder = try await folder()
        let shortcut = try alias("shortcut-\(UUID().uuidString).mov", of: folder.appending(path: "clip.mov"), in: folder)
        for given in [shortcut, URL(fileURLWithPath: shortcut).absoluteString] {
            let result = await call("media_get_asset", ["url": .string(given)])
            #expect(!result.isError, Comment(rawValue: result.text))
            #expect(result.text.contains("is a Finder alias of") && result.text.contains("clip.mov"))
        }
    }

    @Test("An original that is gone or unreadable fails the call and is never named")
    func refusesWithoutNaming() async throws {
        let folder = try await folder()
        let original = folder.appending(path: "private-\(UUID().uuidString).mov")
        try FileManager.default.copyItem(at: folder.appending(path: "clip.mov"), to: original)
        let shortcut = try alias("lost-\(UUID().uuidString).mov", of: original, in: folder)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: original.path)
        let unreadable = await call("media_get_asset", ["url": .string(shortcut)])
        #expect(unreadable.isError && unreadable.text.contains("this server cannot read"))
        #expect(!unreadable.text.contains("private-"))
        try FileManager.default.removeItem(at: original)
        let gone = await call("media_get_asset", ["url": .string(shortcut)])
        #expect(gone.isError && gone.text.contains("original cannot be found"))
        #expect(!gone.text.contains("private-"))
    }

    @Test("A folder alias receives the frames, and an alias at an output name is never written through")
    func writes() async throws {
        let folder = try await folder()
        let target = folder.appending(path: "frames-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        let folderShortcut = try alias("folder-\(UUID().uuidString)", of: target, in: folder)
        let saved = await call(
            "media_save_video_frames",
            [
                "url": .string(folder.appending(path: "clip.mov").path), "outputDirectory": .string(folderShortcut),
                "times": .array([.object(["value": .int(0), "timescale": .int(1)])]),
            ])
        #expect(!saved.isError && saved.text.contains("is a Finder alias of"), Comment(rawValue: saved.text))
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.path).count == 1)

        let shortcut = try alias("output-\(UUID().uuidString).scc", of: folder.appending(path: "clip.mov"), in: folder)
        let before = try Data(contentsOf: folder.appending(path: "clip.mov"))
        let written = await call(
            "media_write_captions",
            [
                "outputURL": .string(shortcut), "fileType": .string("SCC"),
                "captions": .array([
                    .object([
                        "text": .string("invented"),
                        "timeRange": .object([
                            "start": .object(["value": .int(1), "timescale": .int(1)]),
                            "duration": .object(["value": .int(1), "timescale": .int(1)]),
                        ]),
                    ])
                ]),
            ])
        #expect(written.isError && written.text.contains("already exists"), Comment(rawValue: written.text))
        #expect(try Data(contentsOf: folder.appending(path: "clip.mov")) == before)
    }
}
