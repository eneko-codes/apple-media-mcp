import Foundation

public struct Format: Sendable {
    public init() {}

    static func compact(_ value: Value) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? "null"
    }

    static func block(_ rows: [(String, String?)]) -> String {
        let present = rows.compactMap { label, value -> (String, String)? in
            guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return (label, value)
        }
        guard let width = present.map(\.0.count).max() else { return "" }
        let indent = String(repeating: " ", count: width + 3)
        return present.map { label, value in
            let wrapped = value.split(separator: "\n", omittingEmptySubsequences: false)
                .joined(separator: "\n" + indent)
            return "  \(label.padding(toLength: width, withPad: " ", startingAt: 0)) \(wrapped)"
        }.joined(separator: "\n")
    }

    struct Clipper {
        private(set) var notices: [String] = []
        private var longest: [String: Int] = [:]
        private var order: [String] = []
        private var widths: [String: Int] = [:]

        mutating func clip(_ row: Value, field: String, width: Int) -> Value {
            guard case .object(var fields) = row, case .string(let text)? = fields[field],
                text.count > width
            else { return row }
            if longest[field] == nil { order.append(field) }
            longest[field] = Swift.max(longest[field] ?? 0, text.count)
            widths[field] = width
            fields[field] = .string(String(text.prefix(width)) + "…")
            return .object(fields)
        }

        func cutNotices(readInFull tool: String) -> [String] {
            order.map { field in
                Notice.clipped(field: field, width: widths[field] ?? 0, tool: tool)
                    + " The longest here holds \(longest[field] ?? 0) characters."
            }
        }
    }

    static func page(
        of rows: [Value], total: Int, limit: Int, offset: Int, things: String, heading: [String],
        clips: [(field: String, width: Int)], notices: [String], readInFull tool: String = "",
        numberedFrom first: Int? = nil
    ) -> String {
        ToolStandard.fitting(limit) { size in
            let page = Array(rows.prefix(size)).enumerated().map { index, row -> Value in
                guard let first, case .object(var fields) = row else { return row }
                fields["item"] = .int(first + index)
                return .object(fields)
            }
            let position = Notice.page(offset: offset, count: page.count, total: total, things: things)
            var clipper = Clipper()
            let lines = page.map { row -> String in
                var clipped = row
                for clip in clips { clipped = clipper.clip(clipped, field: clip.field, width: clip.width) }
                return "  " + compact(clipped)
            }
            let text = (heading + lines).joined(separator: "\n")
            return ToolStandard.withNotices(notices + [position].compactMap { $0 } + clipper.cutNotices(readInFull: tool), text)
        }
    }

    public func status(
        binaryPath: String, facts: Value, folders: [ReachableFolder] = Folders.reachable()
    ) -> String {
        var text = "Media scope: this server \(Folders.summary(folders)), fixed by the App Sandbox, and nothing else.\n\n"
        text += Self.block([
            ("binary", binaryPath), ("process", "pid \(ProcessInfo.processInfo.processIdentifier)"),
        ])
        text += "\n\nFolders:\n"
        text += folders.map { folder in
            let privacy = folder.isProtectedByPrivacy ? "macOS asks for permission on first use" : "macOS asks for no permission"
            return "  \(folder.path) — \(folder.access), \(privacy)"
        }.joined(separator: "\n")
        text += """


            Every tool that writes makes a NEW file in ~/Downloads and never overwrites. Nothing was opened to produce \
            this text, so it shows no permission dialog and cannot say whether macOS lets this server into a folder. A tool \
            that opens a file reports a refusal with the folder named; then open System Settings → Privacy & Security → \
            Files & Folders → apple-media-mcp and turn the folder on (add the server with + first if it is not listed). It \
            takes effect at once. Before macOS 27.3 that list cannot be edited, and the only way is Full Disk Access, which \
            is the whole disk.

            """
        text += "\n" + Self.compact(facts)
        return text
    }

    public func asset(
        _ listing: AssetListing, path: String, limit: Int, offset: Int, notices: [String]
    ) -> String {
        let total = listing.tracks.count
        let rows = Array(listing.tracks.dropFirst(offset))
        return Self.page(
            of: rows, total: total, limit: limit, offset: offset, things: "tracks",
            heading: ["asset \(path):", "  " + Self.compact(listing.asset), "tracks (\(total)):"],
            clips: [], notices: notices)
    }

    public func metadata(
        _ listing: MetadataListing, path: String, limit: Int, offset: Int, notices: [String]
    ) -> String {
        let formats = "availableMetadataFormats: " + Self.compact(.array(listing.availableFormats.map { .string($0) }))
        guard !listing.items.isEmpty else {
            return ToolStandard.withNotices(notices, "No metadata items in \(path).\n" + formats)
        }
        return Self.page(
            of: Array(listing.items.dropFirst(offset)), total: listing.items.count, limit: limit,
            offset: offset, things: "metadata items", heading: [formats, "items:"],
            clips: [("value", ToolCatalog.metadataValueWidth)], notices: notices,
            readInFull: "media_list_metadata with item=<the row's item> (and character_offset, max_characters)",
            numberedFrom: offset + 1)
    }

    public func chapters(
        _ listing: ChapterListing, path: String, limit: Int, offset: Int, notices: [String]
    ) -> String {
        let locales = "availableChapterLocales: " + Self.compact(.array(listing.availableLocales.map { .string($0) }))
        guard !listing.chapters.isEmpty else {
            return ToolStandard.withNotices(notices, "No chapters in \(path).\n" + locales)
        }
        return Self.page(
            of: Array(listing.chapters.dropFirst(offset)), total: listing.chapters.count, limit: limit,
            offset: offset, things: "chapters", heading: [locales, "chapters:"],
            clips: [("title", ToolCatalog.chapterTitleWidth)], notices: notices,
            readInFull: "media_list_chapters with item=<the row's item> (and character_offset, max_characters)",
            numberedFrom: offset + 1)
    }

    public func captions(
        _ rows: [Value], path: String, limit: Int, offset: Int, notices: [String]
    ) -> String {
        guard !rows.isEmpty else { return ToolStandard.withNotices(notices, "No captions in \(path).") }
        return Self.page(
            of: Array(rows.dropFirst(offset)), total: rows.count, limit: limit, offset: offset,
            things: "captions", heading: ["captions:"],
            clips: [("text", ToolCatalog.captionTextWidth)], notices: notices,
            readInFull: "media_read_captions with item=<the row's item> (and character_offset, max_characters)",
            numberedFrom: offset + 1)
    }

    public func selection(
        _ group: Value, limit: Int, offset: Int, notices: [String]
    ) -> String {
        guard case .object(var fields) = group, case .array(let options)? = fields["options"] else {
            return ToolStandard.withNotices(notices, Self.compact(group))
        }
        fields["options"] = nil
        return Self.page(
            of: Array(options.dropFirst(offset)), total: options.count, limit: limit, offset: offset,
            things: "options", heading: [Self.compact(.object(fields)), "options:"], clips: [], notices: notices)
    }

    public func presets(
        _ listing: ExportPresetListing, path: String, limit: Int, offset: Int, notices: [String]
    ) -> String {
        var heading: [String] = []
        if let detail = listing.detail { heading.append("preset: " + Self.compact(detail)) }
        heading.append("presets:")
        return Self.page(
            of: Array(listing.presets.dropFirst(offset)), total: listing.presets.count, limit: limit,
            offset: offset, things: "presets", heading: heading, clips: [], notices: notices)
    }

    public func started(tool: String, id: String, output: String, notices: [String]) -> String {
        ToolStandard.withNotices(
            notices,
            "Started \(tool) as the export job \(URL(fileURLWithPath: output).lastPathComponent), writing \(output). It runs in this server process: "
                + "its exportID is \(id). Collect it with media_get_export, stop it with media_cancel_export.")
    }

    public func jobs(
        _ snapshots: [JobSnapshot], window: Arguments.Window?, limit: Int, offset: Int, notices: [String]
    ) -> String {
        guard !snapshots.isEmpty else {
            return ToolStandard.withNotices(notices, "No export has been started in this server process.")
        }
        let rows = snapshots.map(Self.jobJSON)
        if let window, let row = rows.first {
            return Self.whole(row, field: "error", heading: "export:", window: window, notices: notices)
        }
        return Self.page(
            of: Array(rows.dropFirst(offset)), total: rows.count, limit: limit,
            offset: offset, things: "exports", heading: ["exports, newest first:"],
            clips: [("error", ToolCatalog.jobErrorWidth)], notices: notices,
            readInFull: "media_get_export with exportID (and character_offset, max_characters)")
    }

    static func whole(
        _ row: Value, field: String, heading: String, window: Arguments.Window, notices: [String]
    ) -> String {
        guard case .object(var fields) = row, case .string(let text)? = fields[field] else {
            return ToolStandard.withNotices(notices, heading + "\n" + compact(row))
        }
        fields[field] = nil
        return ToolStandard.fitting(window.maxCharacters) { size in
            let part = ToolStandard.window(
                of: text, characterOffset: window.characterOffset, maxCharacters: size, label: field)
            let body = [heading, "  " + compact(.object(fields)), "\(field):", part.text].joined(separator: "\n")
            return ToolStandard.withNotices(notices + [part.notice].compactMap { $0 }, body)
        }
    }

    static func jobJSON(_ snapshot: JobSnapshot) -> Value {
        var fields: [String: Value] = [
            "exportID": .string(snapshot.id), "name": .string(snapshot.name), "tool": .string(snapshot.tool),
            "outputURL": .string(snapshot.outputPath),
            "progress": .double((snapshot.progress * 1000).rounded() / 1000),
            "secondsSinceStart": .double((snapshot.startedSeconds * 10).rounded() / 10),
        ]
        switch snapshot.state {
        case .exporting: fields["state"] = .string(snapshot.phase)
        case .completed(let result):
            fields["state"] = .string("completed")
            fields["result"] = result
        case .failed(let message):
            fields["state"] = .string("failed")
            fields["error"] = .string(message)
        case .cancelled: fields["state"] = .string("cancelled")
        }
        if let finished = snapshot.finishedSeconds {
            fields["secondsSinceEnd"] = .double((finished * 10).rounded() / 10)
        }
        return .object(fields)
    }
}
