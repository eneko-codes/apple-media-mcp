# CLAUDE.md

Guidance for Claude Code (claude.ai/code) when working in this repository.

## What this is

A local MCP server (Swift 6, stdio transport) over AVFoundation and AVFAudio, for audio and video files only: no network, no camera, no microphone, no speech. **No third-party dependency**: `Package.swift` lists none, and `CatalogueTests` fails if one appears. Adding a package needs the owner's say-so.

**`MCPServer.swift`, `Value.swift`, `ToolStandard.swift`, `UserHome.swift`, `scripts/check-sandbox.sh` and the tests `MCPProtocolTests.swift`, `ToolStandardTests.swift` and `UserHomeTests.swift` are copied unchanged into every one of the owner's MCP servers** (the test files differ only in their `@testable import`). A change to one is made to every copy in the same piece of work.

## Data rule

Tests run against `FakeMediaStore`, whose held jobs and calls a test releases through `Gate` instead of waiting on the clock, and `SystemStoreTests` runs the real store on invented files that `Fixtures.swift` generates into a temporary folder; neither touches real media. A live check of the signed binary uses invented files in a folder of its own under `~/Code`. `media_play_audio` and `media_control_playback` are never run: they make sound.

## Architecture

**The seam is `MediaStore`.** `MediaTools` (`Dispatch.swift`) parses and validates arguments, checks scope, pages and renders; `SystemMediaStore` (and its extensions) is the only code that calls AVFoundation. Results cross the seam as `Value` rows with Apple's own names.

**Folders.** They are the sandbox's: `Folders` names the six, `FolderTests` holds them to the entitlements, and no code limits a path. `PathScope` only canonicalises, opens a source to tell which refusal it was (`EPERM` is macOS, `EACCES` the file's own mode) and, for an output, checks that it does not exist and that it can be created, by creating and removing it, so a refusal comes before a job starts. `ScopedPath` and `WriteScopedPath` can only be made there, so a read path can never be passed where a write path is required. `PathScope` also follows Finder aliases with `FinderAlias`, before canonicalising, in every `url` and `outputDirectory` and in the parent folders of an `outputURL`; an alias at the output name is never followed, and an `exportID` is matched as given. Every write goes through `newOutput`, and the store checks again before writing.

**Objects.** The objects of a call are the `url`, `outputURL`, `outputDirectory` and `exportID` it names, found in the arguments, nested ones included, by `MediaTools.files`, by file name and path.

**Jobs.** Exports, movie updates, conversions and renders are `PreparedJob`s: the store validates everything it can, then returns work that `ExportJobs` runs in a `Task`. A job is named by the path of its output file: that path is its `exportID`, a new job at the path of a finished one replaces it, and one at the path of a running one is refused. `media_get_export` reads the registry, `media_cancel_export` cancels the task after comparing `expected_name` with the output file's name, and a failed or cancelled job's partial output is removed, but only after the job claimed it (`JobReporter.claimOutput`, called once the existence check passed), so a file the job did not create is never deleted. A task cancelled whose work failed with another error still ends `cancelled`. `ExportJobs.retained` jobs are kept: a new one replaces the oldest finished one and is refused when all are running. Jobs die with the process.

**Objective-C exceptions kill the server** and Swift cannot catch them. Everything known to raise one is validated first: caption writer inputs, `audioMix` with `audioTrackGroupHandling`, overlapping volume ramps, a volume point strictly inside a ramp (found by running it: `AVMutableAudioMixInputParameters` raises, at either end it does not), malformed metadata identifiers (resolved with `AVMetadataItem.keySpace(forIdentifier:)`), times with a zero timescale, composition tracks that do not exist, effect values out of range, caption settings. A new AVFoundation call needs the same check before it ships, and a row in the list of `SystemStoreTests.exceptionsAreRefused` that sends it a bad value; a raised exception ends the test process, which is the failure.

**Deprecated in macOS 27, do not use:** `exportAsynchronously`, `status`, `error`, `outputURL`, `outputFileType` and `cancelExport` of `AVAssetExportSession`; `AVMutableVideoComposition`; the reader and writer caption adaptors; `startReading` and `startWriting`; `AVAudioEngine.connect(_:to:format:)` (use `connectNode`); `AVAudioPlayerNode.play()` (use `playAudio()`). `CatalogueTests` bans the ones it can.

**Specification versus SDK.** `media_get_asset` reports HDR and stereo through `mediaCharacteristics` because the SDK has no `containsHDRVideo` property. `mediaExtensionProperties` is not loadable. iTT output and the SCC time code settings are not offered because the writer raises an exception for them.

## Tool standard

Sizes, ranges, defaults and time limits are constants in `ToolCatalog`, quoted by interpolation in the schemas. `BoundsTests` holds every bound to that. A value a row clips is read whole through `item`, `character_offset` and `max_characters` of the same tool (`exportID` for a job). Quantities that read or play are moved and reported; quantities of a tool that writes are refused with their range: `ToolCatalog` adds the sentence to each schema property from its `moves` flag. A tool bounds its own result; the guard in `MCPServer.swift` only catches one that forgot. A call is abandoned at `ToolCatalog.callTimeout`; `media_save_video_frames` stops starting frames earlier and says how many were not attempted.

## Version

Three files carry it and must agree: `extension/manifest.json`, `MediaMCPServer.version` in `Server.swift` and `CFBundleShortVersionString` in `Resources/Info.plist`; `CatalogueTests` checks them. Update the tool descriptions, manifest `tools` and `long_description` and `README.md` together with behaviour.

## Commands

```bash
swift build
swift test
./scripts/pack.sh
```

## Diagnostics

Logs go to stderr through `Diagnostics`. stdout is the JSON-RPC stream: never `print`. Log a fixed event, the tool name, the error's kind and a duration, never an argument, a path or a description.
