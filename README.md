<p align="center">
  <img src="Resources/icon.png" width="128" height="128" alt="apple-media-mcp icon: a play triangle over a film strip">
</p>

# apple-media-mcp

A local MCP server, written in Swift on Apple's AVFoundation and AVFAudio, that lets Claude work with audio and video files: inspect them, take frames out of them, export, join and retime them, convert and process audio, write captions and play a sound. It ships as a Claude extension, and each of its 19 tools is a permission switch in Claude.

*Files only. No network, no camera, no microphone, no speech.* Everything runs through AVFoundation and AVFAudio: no media parsing of its own and no third-party library.

Not affiliated with or endorsed by Apple Inc.

## Tools

| Tool | Effect | What it does |
|---|---|---|
| `media_status` | read | Reports the folders this server reads, the one it creates files in and the program's path, and the content types, movie types and export presets AVFoundation supports on this Mac. |
| `media_get_asset` | read | Loads one audio or video file as an AVURLAsset: duration, isPlayable, isReadable, isExportable, isComposable, hasProtectedContent, track groups and a page of tracks with their format, size, frame rate, characteristics and language. |
| `media_list_metadata` | read | Lists the AVMetadataItem rows of a file or one of its tracks, by format: identifier, key space, language, data type, time and value. |
| `media_list_chapters` | read | Lists a file's chapters (time range and title) for one of the chapter locales it offers. |
| `media_list_media_selection` | read | Lists the alternate audio, subtitle or visual options of a file (AVMediaSelectionGroup), with the default option. |
| `media_read_captions` | read | Reads the captions of a caption track (WebVTT, CEA-608) as text and time range, with AVAssetReader's caption provider. |
| `media_get_video_frame` | read | Decodes one video frame with AVAssetImageGenerator and returns it as an inline JPEG, with the time it was actually taken at. |
| `media_save_video_frames` | create | Decodes up to 100 video frames and writes each as a new PNG, JPEG or HEIC file in a folder inside `~/Downloads`. |
| `media_list_export_presets` | read | Lists which AVAssetExportSession presets suit a file, with the file types and the estimated size of one preset. |
| `media_export_asset` | create | Starts a job that exports a file, or a time range of it, with an export preset: transcode, trim, extract audio or change container. Writes a new file. |
| `media_export_composition` | create | Starts a job that joins segments of several files, retimes them, mixes audio and lays out video layers (crop, transform, opacity), then exports. Writes a new file. |
| `media_update_movie` | create | Starts a job that copies a QuickTime movie into a new file, replacing metadata and track settings (transform, enabled, alternate group, language, associations) without re-encoding. |
| `media_write_captions` | create | Writes a Scenarist closed caption (SCC) file from a list of captions. |
| `media_convert_audio` | create | Starts a job that converts an audio file to WAV, AIFF, CAF, M4A or FLAC with AVAudioConverter: format, sample rate, channels, bit depth, bit rate. Writes a new file. |
| `media_render_audio` | create | Starts a job that renders an audio file offline through AVAudioEngine effects (time pitch, varispeed, equalizer, reverb, delay, distortion). Writes a new file; nothing is played. |
| `media_get_export` | read | Reports the jobs started by the export, update, convert and render tools: pending, waiting, exporting with progress, completed, failed or cancelled. |
| `media_cancel_export` | update | Cancels a running job, named by its `exportID` and checked against `expected_name` and `confirm`, and deletes the partial file it created. |
| `media_play_audio` | update | Plays an audio file aloud on this Mac with AVAudioPlayer. It is audible. |
| `media_control_playback` | update | Pauses, stops, resumes, reads the state of, sets the volume of (with a fade) or seeks the audio that media_play_audio started. Changes are audible. |

Arguments and results carry AVFoundation's own names (`url`, `outputURL`, `trackID`, `presetName`, `outputFileType`, `timeRange`, `maximumSize`, `AVFormatIDKey`). A time is a CMTime `{"value": 3, "timescale": 2}`, which is 1.5 seconds. Every listing returns one page and says how to reach the rest.

### Values a page clips

A page clips a metadata value to 200 characters, a chapter title to 200, a caption to 300 and a job's failure reason to 800, and says so before the data. Every row of `media_list_metadata`, `media_list_chapters` and `media_read_captions` carries an `item` number; pass it back as `item` to the same tool to read that one whole, in windows of `max_characters` (10000 by default, at most 20000) from `character_offset`. `media_get_export` with an `exportID` does the same for a failure reason. `item` cannot be combined with `limit` or `offset`.

### Numbers outside their range

The tools that read or play (the listings, `media_get_video_frame`, `media_play_audio`, `media_control_playback`, `media_get_export`) move a number outside its range to the nearest allowed value and say which was used. The tools that write (export, composition, update, convert, render, captions and `media_save_video_frames`) refuse it and state the range, so nothing is written with a value that was not asked for. Every schema states each range and which of the two happens.

### Jobs

`media_export_asset`, `media_export_composition`, `media_update_movie`, `media_convert_audio` and `media_render_audio` answer at once with an `exportID`, which is the path of the output file: the work runs inside the server process, so it can outlast the time a single call may take. `media_get_export` reports `pending`, `waiting`, `exporting` with its progress, `completed` with the output path and size, `failed` with the reason, or `cancelled`. `media_cancel_export` stops a job, refusing without `confirm` or when its `expected_name` is not the output file's name, and deletes the partial file it made; a job that fails or is cancelled removes its output too, but only a file it created itself, never one that already existed. At most 50 jobs are kept: a new job replaces the oldest finished one, and is refused while 50 are all still running. Asking for an `exportID` that is unknown, or that was replaced, is an error. The log holds the start of a job; its end is read with `media_get_export`. Jobs end when the server process ends; AVFoundation's resumable export is not used.

### Nothing is overwritten

Every tool that writes makes a new file at a path where nothing exists, inside `~/Downloads`. A job refuses a second job for the same output while the first runs.

## Install

### Requirements

- An Apple silicon Mac on macOS 27 or later
- Xcode 27 (Swift 6)
- A code-signing identity. Ad-hoc signing works too, but then macOS asks for folder permission again after every rebuild. See what you have with `security find-identity -v -p codesigning`.

### Build and install

Run `./scripts/pack.sh` from the repository folder. It builds the release binary for Apple silicon, signs it with the entitlements in `Resources/entitlements.plist` and the identity named in `MCPB_SIGN_IDENTITY` (ad hoc when unset), checks the sandbox and the tools, and writes `dist/apple-media-mcp.mcpb`. The icon is drawn for this server with Icon Composer: `Resources/icon.icon` is the source and `Resources/icon.png` its render. Open that file with Claude Desktop: double-click it, or choose Settings › Extensions › Advanced settings › Install Extension.

## What it can reach

The server runs inside the macOS App Sandbox, and the sandbox, not the server's own code, decides which files it can reach. It has no setting for folders.

A Finder alias given as a file or a folder is followed to its original, and the result says so. An original that is gone or that the server cannot read fails the call. An alias that already stands at `outputURL` is never followed, so nothing is written through it.

- It can read `~/Desktop`, `~/Documents`, `~/Downloads`, `~/Movies`, `~/Music` and `~/Code`.
- It creates new files only in `~/Downloads`, through the standard entitlement `com.apple.security.files.downloads.read-write`. `~/Movies` and `~/Music` are read through `com.apple.security.assets.movies.read-only` and `com.apple.security.assets.music.read-only`; Desktop, Documents and Code are read-only home-relative exceptions.
- It never overwrites or deletes a file, and never changes its source.
- It has no network, camera or microphone entitlement and sends no Apple event. Playing sound needs no entitlement.

The permission macOS asks for is the Files & Folders one, the first time a call reaches `~/Desktop`, `~/Documents` or `~/Downloads`. `~/Movies`, `~/Music` and `~/Code` are not protected by macOS and ask for nothing. If the answer was no, turn the folder on under System Settings → Privacy & Security → Files & Folders → `apple-media-mcp` (add the server with + first if it is not listed); it takes effect at once. Before macOS 27.3 that list cannot be edited, and the only way is Full Disk Access, which is the whole disk.

An error says which of two things refused a path. A refusal by macOS (the sandbox or the privacy permission) names the folders above and says what to do. An ordinary permission error (the file's own mode) says so, and System Settings is not the fix. A tool that writes checks that it can create its output before it starts a job. `media_status` opens no folder, so it never shows a permission dialog, and the server shows none at launch either.

## Log

Every call is logged to `~/Library/Logs/codes.eneko.mcp/apple-media-mcp-<date>.jsonl`, one JSON object a line, readable by your account only and kept for 90 days. A line holds the time, the server and its version, the tool, its effect, the kind of object, the file name and path of each file named in the call (names cut to 60 characters), how many there were, the outcome, the kind of error and the duration. A job is logged when it starts; whether it finished is read with `media_get_export`. A line never holds metadata, captions, audio or the value of any other argument.

## Known limits

- **iTT and other caption files are not written.** `media_write_captions` writes SCC only: AVAssetWriter refuses text input for the iTT file type on this Mac (an exception, so it is not attempted), and `AVFileType` has no SRT or WebVTT. `useDropFrameTimeCode` and the frame duration of the time code are not offered: the writer's input does not take caption settings.
- **`media_read_captions` reads caption tracks** (WebVTT, CEA-608). A QuickTime text track, such as a chapter track, cannot be read as captions.
- **Limits that protect AVFoundation.** A composition lasts at most 86400 seconds, retimings included, a video frame at least 1/1000 of a second, a caption must end by 359999 seconds (the last SCC time code) and captions may not overlap. A volume point may not lie strictly inside a volume ramp of the same track: AVFoundation raises an exception for it, which would end the server. A caption whose text CEA-608 cannot carry in the time given makes the writer produce nothing; that is reported as an error.
- **`media_render_audio` renders mono or stereo.** A channel count with no standard AVAudioFormat (3 or more) is refused, and asking for 1 channel from a stereo source fails inside AVAudioEngine (checked by running it).
- **`AVAssetExportPresetPassthrough` is accepted although `allExportPresets()` does not list it on this Mac**; the compatibility check decides whether it suits a file.
- **`media_get_asset` does not report `mediaExtensionProperties`**: AVFoundation does not offer it as a loadable track property. HDR and stereo multiview video appear as media characteristics.
- **Audio effects and conversions are checked by running them with generated files.** `mp3` is not an offered encoder. Opus needs 8000, 12000, 16000, 24000 or 48000 Hz and a CAF file. `dither` applies to 16-bit integer PCM only.
- **`media_update_movie` copies the sample data** into the new file, so it takes as long as a copy. Metadata arrays replace the source's items.
- **Not exercised here:** `media_play_audio` and `media_control_playback` make sound and were never run against the real player, only against a fake store in the unit tests. Custom `MediaExtension` readers are not registered, so containers they add stay unreadable. DRM-protected files fail with `contentIsProtected`.
- **Run against the packed server, signed with the Developer ID, on invented audio files** in folders under `~/Code`, `~/Movies` and `~/Music`: reads in all three, the refusal of a write into a read-only folder with the folder named, an unknown argument and an unknown job. **Run in a copy signed ad hoc** with one read-write folder in place of `~/Downloads`: `media_convert_audio` and `media_export_asset` each wrote a file inside the sandbox. `com.apple.security.assets.movies.read-only` and `com.apple.security.assets.music.read-only` were seen working. Not run: a read or a write in `~/Desktop`, `~/Documents` or `~/Downloads`, so the macOS permission dialog, the refusal of a denied folder and `com.apple.security.files.downloads.read-write` were not seen working; the other tools that write were run only in the unit tests, outside the sandbox.
- **Jobs do not survive the process.** Closing Claude Desktop stops them.

## Development

```bash
swift build
swift test
```

Most tests run against an in-memory fake store, and a held job or call is released by the test, never waited for by the clock. `FolderTests` holds the entitlements, the usage descriptions and the manifest to what this README says. `SystemStoreTests` drives the real AVFoundation store, including every call that could raise an Objective-C exception, on invented audio, video, chapter and caption files that `Fixtures.swift` generates into a temporary folder and never anywhere else; it makes no sound.
