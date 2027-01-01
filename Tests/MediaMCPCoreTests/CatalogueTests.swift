import Foundation
import Testing

@testable import MediaMCPCore

@Suite("Catalogue")
struct CatalogueTests {

    @Test("There are twenty tools with unique names, titles and descriptions")
    func wellFormed() {
        let tools = ToolCatalog.all()
        #expect(tools.count == 20)
        #expect(Set(tools.map(\.name)).count == tools.count)
        for tool in tools {
            #expect(tool.description?.isEmpty == false, "\(tool.name)")
            #expect(tool.title?.isEmpty == false, "\(tool.name)")
            #expect(tool.name.hasPrefix("media_"))
        }
    }

    @Test("Every description is inside the limit")
    func descriptionLengths() {
        #expect(ToolStandard.overlongDescriptions(ToolCatalog.all()).isEmpty)
    }

    @Test("No property declares a union type")
    func noUnionTypes() {
        func walk(_ value: Value, _ place: String) {
            guard case .object(let fields) = value else { return }
            if case .array = fields["type"] { Issue.record("\(place) declares a union type") }
            for (key, child) in fields { walk(child, place + "." + key) }
        }
        for tool in ToolCatalog.all() { walk(tool.inputSchema, tool.name) }
    }

    @Test("A tool is read only exactly when it writes no file, makes no sound and chooses no folder")
    func annotations() {
        let silentReaders: Set<String> = [
            "media_status", "media_get_asset", "media_list_metadata", "media_list_chapters", "media_list_media_selection",
            "media_read_captions", "media_get_video_frame", "media_list_export_presets", "media_get_export",
        ]
        for tool in ToolCatalog.all() {
            #expect(tool.annotations.readOnlyHint == silentReaders.contains(tool.name), "\(tool.name)")
            let writes = ToolCatalog.argumentNames(of: tool.name).contains { $0 == "outputURL" || $0 == "outputDirectory" }
            if writes { #expect(tool.annotations.readOnlyHint == false, "\(tool.name)") }
        }
    }

    @Test("Every advertised tool is reachable through dispatch")
    func everyToolDispatches() async {
        let tools = FolderChoosing(
            MediaTools(store: FakeMediaStore()), server: "invented-mcp",
            folders: ChosenFolders(paths: [], canWrite: true), ask: { _ in .cancelled })
        for tool in ToolCatalog.all() {
            let result = await tools.handle(.init(name: tool.name, arguments: [:]))
            #expect(!result.text.contains("is not a tool of this server"), "\(tool.name)")
        }
    }

    @Test("Captions are written as SCC only")
    func captionFileTypes() {
        #expect(ToolCatalog.captionFileTypes == ["SCC"])
    }

    @Test("A tool the catalogue does not list is refused")
    func unknownTool() async {
        let output = await MediaTools(store: FakeMediaStore()).handle(.init(name: "media_delete", arguments: [:]))
        #expect(output.isError)
    }

    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    @Test("manifest.json lists exactly the tools the catalogue advertises")
    func manifestMatchesCatalogue() throws {
        let data = try Data(contentsOf: root.appending(path: "extension/manifest.json"))
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try #require(manifest["tools"] as? [[String: Any]])
        #expect(entries.compactMap { $0["name"] as? String } == ToolCatalog.all().map(\.name))
        for entry in entries { #expect((entry["description"] as? String)?.isEmpty == false) }
    }

    @Test("Manifest, Info.plist and source agree on the version")
    func versions() throws {
        let data = try Data(contentsOf: root.appending(path: "extension/manifest.json"))
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let plist = try #require(
            PropertyListSerialization.propertyList(from: Data(contentsOf: root.appending(path: "Resources/Info.plist")), format: nil) as? [String: Any])
        #expect(manifest["version"] as? String == MediaMCPServer.version)
        #expect(plist["CFBundleShortVersionString"] as? String == MediaMCPServer.version)
        #expect(plist["CFBundleIdentifier"] as? String == "codes.eneko.apple-media-mcp")
    }

    @Test("The package declares no third-party dependency")
    func noDependencies() throws {
        let package = try String(contentsOf: root.appending(path: "Package.swift"), encoding: .utf8)
        #expect(!package.contains(".package("))
        #expect(!package.contains(".product("))
    }

    @Test("No source file calls an API AVFoundation deprecated")
    func noDeprecatedCalls() throws {
        let banned = ["exportAsynchronously", "AVMutableVideoComposition", "audiovisualTypes()", "AVAssetReaderOutputCaptionAdaptor", "AVAssetWriterInputCaptionAdaptor", ".cancelExport()", "copyCGImage", ".startReading()", ".startWriting()"]
        let files = try #require(FileManager.default.enumerator(at: root.appending(path: "Sources"), includingPropertiesForKeys: nil))
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for name in banned { #expect(!text.contains(name), "\(file.lastPathComponent) uses \(name)") }
        }
    }
}
