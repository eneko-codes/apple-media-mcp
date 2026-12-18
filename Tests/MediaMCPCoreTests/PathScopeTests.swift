import Testing

@testable import MediaMCPCore

@Suite("Path scope")
struct PathScopeTests {

    private func scope(_ store: FakeMediaStore = FakeMediaStore()) -> PathScope {
        PathScope(store: store)
    }

    @Test("A path resolves to its canonical form, and a file URL to its path")
    func resolves() throws {
        let store = FakeMediaStore()
        store.resolutions = ["/media/link/a.mov": "/media/real/a.mov"]
        #expect(try scope(store).resolve("/media/a.mov").path == "/media/a.mov")
        #expect(try scope(store).resolve("/media/link/a.mov").path == "/media/real/a.mov")
        #expect(try scope(store).resolve("file:///media/a.mov").path == "/media/a.mov")
    }

    @Test("A refusal by macOS and by the file's mode are told apart when reading")
    func readRefusals() {
        let store = FakeMediaStore()
        store.reading = .macOSRefused
        #expect(throws: ToolError.macOSRefused(path: "/media/a.mov", writing: false)) { try scope(store).resolve("/media/a.mov") }
        store.reading = .modeRefused
        #expect(throws: ToolError.filePermissionRefused(path: "/media/a.mov", writing: false)) { try scope(store).resolve("/media/a.mov") }
        store.reading = .missing
        #expect(throws: ToolError.notFound(path: "/media/a.mov")) { try scope(store).resolve("/media/a.mov") }
    }

    @Test("A new output is refused when something exists there or the sandbox or the folder's mode refuses creating it")
    func writeRefusals() throws {
        let store = FakeMediaStore()
        let output = try scope(store).resolveForWrite("/out/new.mov")
        try scope(store).requireNew(output)
        store.existing = ["/out/new.mov"]
        #expect(throws: ToolError.outputExists(path: "/out/new.mov")) { try scope(store).requireNew(output) }
        store.existing = []
        store.creating = .macOSRefused
        #expect(throws: ToolError.macOSRefused(path: "/out/new.mov", writing: true)) { try scope(store).requireNew(output) }
        store.creating = .modeRefused
        #expect(throws: ToolError.filePermissionRefused(path: "/out/new.mov", writing: true)) { try scope(store).requireNew(output) }
        store.creating = .missing
        #expect(throws: ToolError.self) { try scope(store).requireNew(output) }
    }
}
