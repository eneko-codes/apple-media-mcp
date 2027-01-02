import Foundation

public enum MediaMCPServer {

    public static let name = "apple-media-mcp"
    public static let version = "3.0.0"

    public static func run(store: any MediaStore = SystemMediaStore()) async {
        Diagnostics.started(version: version)
        await serveStandardStreams(
            handler: handler(tools: MediaTools(store: store), log: CallLog(server: name).append))
    }

    public static func handler(tools: MediaTools, log: @escaping @Sendable (String) -> Void) -> MCPHandler {
        MCPHandler(
            name: name, version: version,
            catalog: ToolCatalog.all(), tools: FolderChoosing(tools, server: name), log: log)
    }
}
