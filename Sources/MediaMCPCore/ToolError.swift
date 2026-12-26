import Foundation

public enum ToolError: Error, Equatable {
    case outputExists(path: String)
    case outputInUse(path: String)
    case missingArgument(String)
    case badArgument(name: String, reason: String)
    case notFound(path: String)
    case aliasNotFollowed(FinderAlias.Problem)
    case notMedia(path: String, detail: String)
    case protectedContent(path: String)
    case macOSRefused(path: String, writing: Bool)
    case filePermissionRefused(path: String, writing: Bool)
    case storeFailure(String)
    case unknownTool(String)
    case unknownArguments([String], allowed: [String], in: String? = nil)
    case timedOut(seconds: Int, writes: Bool)
    case timedOutPlayback(seconds: Int)
    case unknownExport(String)
    case nameMismatch(expected: String, present: String)
    case notPlaying
    case tooManyJobs(limit: Int)

    public var message: String {
        switch self {
        case .outputExists(let path):
            return """
                Something already exists at '\(ToolStandard.echo(path))'. This server never \
                overwrites: choose a path where nothing exists.
                """

        case .outputInUse(let path):
            return """
                A job that is still running writes to '\(ToolStandard.echo(path))'. Choose another \
                path, or collect or cancel that job with media_get_export and media_cancel_export.
                """

        case .missingArgument(let name):
            return "Missing required argument '\(name)'."

        case .badArgument(let name, let reason):
            return "Argument '\(ToolStandard.echo(name))' is not valid: \(reason)"

        case .notFound(let path):
            return "Nothing exists at '\(ToolStandard.echo(path))'."

        case .aliasNotFollowed(let problem):
            return problem.localizedDescription

        case .notMedia(let path, let detail):
            return """
                '\(ToolStandard.echo(path))' could not be used as media: \(ToolStandard.echo(detail))

                AVFoundation refused it. It may not be an audio or video file, may be truncated, or \
                may be a container this Mac cannot read; media_status lists the types it reads.
                """

        case .protectedContent(let path):
            return """
                '\(ToolStandard.echo(path))' has protected content (DRM). AVFoundation will not read \
                it for this operation: check isReadable, isExportable and isComposable with media_get_asset.
                """

        case .macOSRefused(let path, let writing):
            return Self.macOSRefusal(path: path, writing: writing)

        case .filePermissionRefused(let path, let writing):
            return Self.filePermissionRefusal(path: path, writing: writing)

        case .storeFailure(let detail):
            return "AVFoundation returned an error: \(detail)"

        case .unknownTool(let name):
            return "'\(ToolStandard.echo(name))' is not a tool of this server."

        case .unknownArguments(let unknown, let allowed, let context):
            let names = unknown.prefix(Self.listedCandidates).map { "'\(ToolStandard.echo($0))'" }
                .joined(separator: ", ")
            let more =
                unknown.count > Self.listedCandidates
                ? " and \(unknown.count - Self.listedCandidates) more" : ""
            let place = context.map { " in \($0)" } ?? ""
            let accepted = allowed.isEmpty ? "none" : allowed.joined(separator: ", ")
            return "Not an argument\(place): \(names)\(more). It accepts: \(accepted)."

        case .timedOut(let seconds, let writes):
            let consequence =
                writes
                ? "The change may still have been made: look at the output path before trying again."
                : "This call only reads, so nothing was changed."
            return """
                The call did not finish within \(seconds) seconds and was abandoned. \(consequence)

                Ask for less, or use the job tools for long exports. media_status says whether the server still answers.
                """

        case .timedOutPlayback(let seconds):
            return """
                The call did not finish within \(seconds) seconds and was abandoned. The change may still have been made: \
                read the state with media_control_playback action=status before repeating it.
                """

        case .unknownExport(let id):
            return """
                No export job has the exportID '\(ToolStandard.echo(id))'. A job is named by the path of its output file, \
                lasts as long as this server process, and at most \(ExportJobs.retained) jobs are kept: list them with \
                media_get_export without an exportID.
                """

        case .nameMismatch(let expected, let present):
            return """
                Nothing was changed: the job is named '\(ToolStandard.echo(present))', not '\(ToolStandard.echo(expected))'. \
                Check the exportID, or pass expected_name '\(ToolStandard.echo(present))' if that is the job meant.
                """

        case .tooManyJobs(let limit):
            return """
                \(limit) jobs are running at once, the most this server keeps. Collect or cancel one with \
                media_get_export and media_cancel_export, then start the job again.
                """

        case .notPlaying:
            return "Nothing has been started with media_play_audio in this server process."
        }
    }

    static let listedCandidates = 5

    static func candidates(_ names: [String]) -> String {
        guard !names.isEmpty else { return "none" }
        let shown = names.prefix(listedCandidates).map { ToolStandard.echo($0) }.joined(separator: ", ")
        return names.count > listedCandidates ? shown + " and \(names.count - listedCandidates) more" : shown
    }

    static func macOSRefusal(path: String, writing: Bool, home: String = UserHome.path) -> String {
        let folders = Folders.reachable(home: home)
        let reach = "The App Sandbox, which macOS enforces, decides what this server can reach: it can \(Folders.summary(folders))."
        guard let folder = Folders.containing(path, in: folders) else {
            let advice = writing ? "Give an outputURL inside ~/Downloads." : "Copy the file into one of those folders and pass its new path."
            return "macOS refused access to '\(ToolStandard.echo(path))': it is outside the folders this server can reach. \(reach) \(advice)"
        }
        if writing && !folder.canCreateFiles {
            return """
                macOS refused access to '\(ToolStandard.echo(path))': it is inside \(Folders.shortName(folder)), which this server \
                can only read. \(reach) Give an outputURL inside ~/Downloads.
                """
        }
        guard folder.isProtectedByPrivacy else {
            return """
                macOS refused access to '\(ToolStandard.echo(path))' although it is inside \(Folders.shortName(folder)), which the \
                sandbox allows. The file or its folder may carry a system flag such as Locked in Finder's Get Info, or an access \
                control entry that denies this server.
                """
        }
        return """
            macOS refused access to '\(ToolStandard.echo(path))' although it is inside \(Folders.shortName(folder)), which the \
            sandbox allows. That is macOS's privacy permission, not the file's own permissions: open System Settings → Privacy & \
            Security → Files & Folders → apple-media-mcp and turn on \(folder.name). It takes effect at once.
            """
    }

    static func filePermissionRefusal(path: String, writing: Bool) -> String {
        let doing = writing ? "create a file in its folder" : "read it"
        return """
            The file's own permissions do not let this account \(doing): '\(ToolStandard.echo(path))'. macOS reported an ordinary \
            permission error, not a sandbox or privacy refusal, so System Settings is not the fix. Change the permissions of \
            the \(writing ? "folder" : "file"), for example in Finder's Get Info → Sharing & Permissions.
            """
    }
}
