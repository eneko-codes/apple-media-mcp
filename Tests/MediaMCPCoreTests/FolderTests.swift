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

    @Test("The entitlements hold the sandbox, Movies and Music read-only, Downloads read and write, three read-only folders and the log folder")
    func entitlements() throws {
        let entitlements = try property("Resources/entitlements.plist")
        #expect(
            Set(entitlements.keys) == [
                "com.apple.security.app-sandbox",
                "com.apple.security.assets.movies.read-only",
                "com.apple.security.assets.music.read-only",
                "com.apple.security.files.downloads.read-write",
                "com.apple.security.temporary-exception.files.home-relative-path.read-only",
                "com.apple.security.temporary-exception.files.home-relative-path.read-write",
            ])
        #expect(entitlements["com.apple.security.assets.movies.read-only"] as? Bool == true)
        #expect(entitlements["com.apple.security.assets.music.read-only"] as? Bool == true)
        #expect(entitlements["com.apple.security.files.downloads.read-write"] as? Bool == true)
        #expect(
            entitlements["com.apple.security.temporary-exception.files.home-relative-path.read-only"] as? [String]
                == ["/Desktop/", "/Documents/", "/Code/"])
        #expect(
            entitlements["com.apple.security.temporary-exception.files.home-relative-path.read-write"] as? [String]
                == ["/Library/Logs/codes.eneko.mcp/"])
    }

    @Test("The folders the status tool names are the ones the entitlements grant")
    func entitlementsMatchStatus() throws {
        let entitlements = try property("Resources/entitlements.plist")
        let readOnly = try #require(
            entitlements["com.apple.security.temporary-exception.files.home-relative-path.read-only"] as? [String])
        let named = Folders.reachable(home: "").filter { !$0.canCreateFiles }.map { $0.path + "/" }
        #expect(Set(readOnly + ["/Movies/", "/Music/"]) == Set(named))
        #expect(Folders.reachable(home: "").filter(\.canCreateFiles).map(\.name) == ["Downloads"])
    }

    @Test("Info.plist asks for Desktop, Documents and Downloads and for no volume")
    func usageDescriptions() throws {
        let info = try property("Resources/Info.plist")
        let keys = info.keys.filter { $0.hasSuffix("UsageDescription") }
        #expect(
            Set(keys) == ["NSDesktopFolderUsageDescription", "NSDocumentsFolderUsageDescription", "NSDownloadsFolderUsageDescription"])
        #expect((info["NSDesktopFolderUsageDescription"] as? String)?.contains("create") == false)
        #expect((info["NSDownloadsFolderUsageDescription"] as? String)?.contains("create") == true)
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
            "segments": [["url": "/Users/user/Code/one.mov"], ["url": "/Users/user/Code/one.mov"], ["url": "file:///Users/user/Music/two.m4a"]],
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

    @Test("A refusal says which folder, and which of the two causes")
    func refusalTexts() {
        let home = "/Users/user"
        let outside = ToolError.macOSRefusal(path: "/etc/hosts", writing: false, home: home)
        #expect(outside.contains("outside the folders this server can reach") && outside.contains("~/Movies"))
        let readOnly = ToolError.macOSRefusal(path: "/Users/user/Desktop/new.mov", writing: true, home: home)
        #expect(readOnly.contains("~/Desktop, which this server can only read") && readOnly.contains("inside ~/Downloads"))
        let privacy = ToolError.macOSRefusal(path: "/Users/user/Downloads/a.mov", writing: false, home: home)
        #expect(privacy.contains("Files & Folders → apple-media-mcp and turn on Downloads"))
        let unprotected = ToolError.macOSRefusal(path: "/Users/user/Movies/a.mov", writing: false, home: home)
        #expect(!unprotected.contains("System Settings"))
    }
}
