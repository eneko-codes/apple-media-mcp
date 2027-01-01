import Foundation
import Testing

@testable import MediaMCPCore

@Suite("What the repository's files grant and say")
struct FolderTests {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func property(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.root.appending(path: path))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test("The entitlements hold the sandbox, the folders the person chooses and the log folder")
    func entitlements() throws {
        let entitlements = try property("Resources/entitlements.plist")
        #expect(
            Set(entitlements.keys) == [
                "com.apple.security.app-sandbox",
                "com.apple.security.files.user-selected.read-write",
                "com.apple.security.files.bookmarks.app-scope",
                "com.apple.security.temporary-exception.files.home-relative-path.read-write",
            ])
        #expect(
            entitlements["com.apple.security.temporary-exception.files.home-relative-path.read-write"] as? [String]
                == ["/Library/Logs/codes.eneko.mcp/"])
    }

    @Test("The manifest has no folder setting and passes the program no arguments")
    func manifestHasNoFolderSettings() throws {
        let data = try Data(contentsOf: Self.root.appending(path: "extension/manifest.json"))
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(manifest["user_config"] == nil)
        let server = try #require(manifest["server"] as? [String: Any])
        let configuration = try #require(server["mcp_config"] as? [String: Any])
        #expect(configuration["args"] == nil)
    }

    @Test("Nothing in the code, scripts or texts names a folder list or a root")
    func noRoots() throws {
        let enumerator = FileManager.default.enumerator(at: Self.root.appending(path: "Sources"), includingPropertiesForKeys: nil)
        let code = (enumerator?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
        let texts = ["README.md", "CLAUDE.md", "extension/manifest.json", "scripts/pack.sh"].map { Self.root.appending(path: $0) }
        for file in code + texts {
            let text = try String(contentsOf: file, encoding: .utf8)
            for word in ["read_roots", "write_roots", "readRoots", "writeRoots", "--read-roots", "Folders Claude may"] {
                #expect(!text.contains(word), "\(file.lastPathComponent): \(word)")
            }
        }
    }

    @Test("A call names the files in its path arguments, nested ones included, by file name and path")
    func objectsOfACall() {
        let arguments: [String: Value] = [
            "url": "/Users/user/Movies/clip.mov", "outputURL": "~/Downloads/clip-small.mov",
            "segments": [["url": "/Users/user/Documents/one.mov"], ["url": "/Users/user/Documents/one.mov"], ["url": "file:///Users/user/Music/two.m4a"]],
            "presetName": "AVAssetExportPresetPassthrough",
        ]
        let objects = MediaTools.files(in: arguments)
        #expect(objects.map(\.name).sorted() == ["clip-small.mov", "clip.mov", "one.mov", "two.m4a"])
        #expect(objects.contains(TouchedObject(name: "clip.mov", identifier: "/Users/user/Movies/clip.mov")))
        #expect(objects.contains(TouchedObject(name: "two.m4a", identifier: "/Users/user/Music/two.m4a")))
        #expect(objects.contains(TouchedObject(name: "clip-small.mov", identifier: UserHome.path + "/Downloads/clip-small.mov")))
    }

    @Test("A failure names the file it was about")
    func failureNamesItsFile() async {
        let store = FakeMediaStore()
        store.reading = .missing
        let tools = MediaTools(store: store, log: { _ in })
        let failed = await tools.handle(ToolCall(name: "media_get_asset", arguments: ["url": "/media/absent.mov"]))
        #expect(failed.isError && failed.objects.map(\.name) == ["absent.mov"] && failed.failure == "ToolError.notFound")
    }

    @Test("A refusal by the sandbox is told from one by the file's own mode")
    func refusalKinds() {
        let sandbox = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError, userInfo: [
            NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM)),
        ])
        let mode = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError, userInfo: [
            NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES)),
        ])
        #expect(SystemMediaStore.refusal(of: sandbox, path: "/p", writing: true) == .macOSRefused(path: "/p", writing: true))
        #expect(SystemMediaStore.refusal(of: mode, path: "/p", writing: true) == .filePermissionRefused(path: "/p", writing: true))
        #expect(SystemMediaStore.refusal(of: NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError), path: "/p", writing: false) == nil)
    }

    @Test("A refusal by macOS names the tool that lets the person choose the folder")
    func refusalTexts() {
        let folders = ChosenFolders(paths: ["/Users/user/Work"], canWrite: true)
        let outside = ToolError.macOSRefusal(path: "/etc/hosts", folders: folders)
        #expect(outside.contains("outside the folders the person chose") && outside.contains("/Users/user/Work"))
        #expect(outside.contains("media_choose_folder"))
        let inside = ToolError.macOSRefusal(path: "/Users/user/Work/a.mov", folders: folders)
        #expect(inside.contains("although the person chose its folder") && !inside.contains("media_choose_folder"))
    }
}
