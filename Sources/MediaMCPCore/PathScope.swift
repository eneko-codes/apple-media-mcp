import Foundation

public struct ScopedPath: Sendable, Equatable, Hashable {
    public let path: String

    fileprivate init(path: String) {
        self.path = path
    }
}

public struct WriteScopedPath: Sendable, Equatable, Hashable {
    public let path: String

    fileprivate init(path: String) {
        self.path = path
    }
}

public struct PathScope: Sendable {
    private let store: any MediaStore

    public init(store: any MediaStore) {
        self.store = store
    }

    private static func normalise(_ path: String) -> String {
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    static func filePath(_ raw: String) -> String {
        guard raw.hasPrefix("file://"), let url = URL(string: raw), url.isFileURL else { return raw }
        return url.path
    }

    private func followingAliases(_ path: String, includingLast: Bool = true) throws -> String {
        let expanded = UserHome.expandingTilde(in: path)
        guard expanded.hasPrefix("/") else { return path }
        do {
            return try FinderAlias.following(
                URL(fileURLWithPath: expanded).standardizedFileURL.path, includingLast: includingLast
            ) { store.probe($0) == .reachable }
        } catch let problem as FinderAlias.Problem {
            throw ToolError.aliasNotFollowed(problem)
        }
    }

    public func resolve(_ raw: String, argument: String = "url") throws -> ScopedPath {
        let trimmed = Self.filePath(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !trimmed.isEmpty else {
            throw ToolError.badArgument(name: argument, reason: "it is empty")
        }
        let path = Self.normalise(try store.canonicalise(try followingAliases(trimmed)).path)
        switch store.probe(path) {
        case .reachable: return ScopedPath(path: path)
        case .missing: throw ToolError.notFound(path: path)
        case .macOSRefused: throw ToolError.macOSRefused(path: path, writing: false)
        case .modeRefused: throw ToolError.filePermissionRefused(path: path, writing: false)
        }
    }

    public func resolveForWrite(
        _ raw: String, argument: String = "outputURL", isFolder: Bool = false
    ) throws -> WriteScopedPath {
        let trimmed = Self.filePath(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !trimmed.isEmpty else {
            throw ToolError.badArgument(name: argument, reason: "it is empty")
        }
        let followed = try followingAliases(trimmed, includingLast: isFolder)
        return WriteScopedPath(path: Self.normalise(try store.canonicalise(followed).path))
    }

    public func requireNew(_ output: WriteScopedPath) throws {
        guard !store.itemExists(output.path) else {
            throw ToolError.outputExists(path: output.path)
        }
        switch store.probeCreation(output.path) {
        case .reachable: return
        case .missing:
            throw ToolError.badArgument(
                name: "outputURL",
                reason: "its folder '\(ToolStandard.echo((output.path as NSString).deletingLastPathComponent))' does not exist")
        case .macOSRefused: throw ToolError.macOSRefused(path: output.path, writing: true)
        case .modeRefused: throw ToolError.filePermissionRefused(path: output.path, writing: true)
        }
    }
}
