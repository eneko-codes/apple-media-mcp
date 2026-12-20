import Foundation

public enum MediaMCPServer {

    public static let name = "apple-media-mcp"
    public static let version = "1.0.0"

    public static let instructions = """
        Reads and writes audio and video files on this Mac through AVFoundation and AVFAudio. Files \
        only: no network, no camera, no microphone, no speech.

        EVERY NAME IS APPLE'S. Arguments and results use AVFoundation's property names (url, \
        outputURL, trackID, presetName, outputFileType, timeRange, maximumSize, AVFormatIDKey…). A time is \
        a CMTime {value, timescale}: seconds = value / timescale. A time range is {start, duration}. \
        Enumerations use Swift case names.

        FOLDERS. It reads ~/Desktop, ~/Documents, ~/Downloads, ~/Movies, ~/Music and ~/Code, and creates \
        new files only in ~/Downloads. media_status names them and lists the types and presets this Mac supports.

        READING. media_get_asset first: it shows duration, the isPlayable, isReadable, isExportable and \
        isComposable flags, hasProtectedContent (DRM files fail with contentIsProtected) and the tracks. \
        Then media_list_metadata, media_list_chapters, media_list_media_selection and media_read_captions. \
        media_get_video_frame returns one frame inline; media_save_video_frames writes many frames to files. \
        Listings return one page and say in their first lines how many exist and the offset of the next page: limit and offset. \
        A value cut in a row (a metadata value, a chapter title, a caption, a job's failure reason) is read whole with the \
        same tool: item (exportID for a job) with character_offset and max_characters. A number outside its range is moved \
        and reported by the tools that read or play; the tools that write refuse it and state the range. A wrong type or an \
        argument a tool does not list is refused.

        WRITING. Every tool that writes makes a NEW file inside ~/Downloads and never overwrites: a path where anything exists is refused. \
        media_list_export_presets tells which preset and outputFileType suit a file. media_export_asset \
        (transcode, trim, extract audio), media_export_composition (join, retime, mix, crop), media_update_movie \
        (metadata and track settings without re-encoding), media_convert_audio (WAV, AIFF, CAF, FLAC, M4A) and \
        media_render_audio (effects, offline) are JOBS: the call answers at once with an exportID, which is the path of the output file, and the work \
        runs inside this server process; the log holds the start of the job. Collect with media_get_export, stop with media_cancel_export. At most \(ExportJobs.retained) jobs are kept (a new one replaces the oldest finished one) and a job \
        that fails or is cancelled leaves no output file. Jobs end when the server process ends. media_write_captions writes SCC only; AVFoundation has no SRT or WebVTT file type.

        SOUND. media_play_audio and media_control_playback make sound on this Mac; nothing else does.

        A call that runs longer than \(Int(ToolCatalog.callTimeout.components.seconds)) seconds is abandoned; a write may still have been made.
        """

    public static func run(store: any MediaStore = SystemMediaStore()) async {
        Diagnostics.started(version: version)
        await serveStandardStreams(
            handler: handler(tools: MediaTools(store: store), log: CallLog(server: name).append))
    }

    public static func handler(tools: MediaTools, log: @escaping @Sendable (String) -> Void) -> MCPHandler {
        MCPHandler(
            name: name, version: version, instructions: instructions,
            catalog: ToolCatalog.all(), tools: tools, log: log)
    }
}
