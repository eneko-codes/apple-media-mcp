import Foundation
import Synchronization

public final class JobReporter: Sendable {
    private let progress = Mutex((fraction: 0.0, phase: "pending"))

    public init() {}

    public func report(_ value: Double) {
        progress.withLock {
            $0.fraction = Swift.min(Swift.max(value, 0), 1)
            $0.phase = "exporting"
        }
    }

    private let owned = Mutex(false)

    public func claimOutput() {
        owned.withLock { $0 = true }
    }

    public var ownsOutput: Bool { owned.withLock { $0 } }

    public func setPhase(_ phase: String) {
        progress.withLock { $0.phase = phase }
    }

    public var current: Double { progress.withLock { $0.fraction } }
    public var phase: String { progress.withLock { $0.phase } }
}

public enum JobState: Sendable, Equatable {
    case exporting
    case completed(Value)
    case failed(String)
    case cancelled
}

public struct JobSnapshot: Sendable, Equatable {
    public let id: String
    public let tool: String
    public let outputPath: String
    public let state: JobState
    public let progress: Double
    public let phase: String
    public let startedSeconds: Double
    public let finishedSeconds: Double?

    public var name: String { URL(fileURLWithPath: outputPath).lastPathComponent }
}

public final class ExportJobs: Sendable {

    private final class Job: @unchecked Sendable {
        let id: String
        let tool: String
        let outputPath: String
        let reporter = JobReporter()
        let started = ContinuousClock.now
        var finished: ContinuousClock.Instant?
        var state: JobState = .exporting
        var task: Task<Void, Never>?

        init(id: String, tool: String, outputPath: String) {
            self.id = id
            self.tool = tool
            self.outputPath = outputPath
        }
    }

    private struct Registry {
        var order: [String] = []
        var jobs: [String: Job] = [:]
    }

    public static let retained = 50

    private let registry = Mutex(Registry())
    private let removePartialOutput: @Sendable (String) -> Void

    public init(removePartialOutput: @escaping @Sendable (String) -> Void = { _ in }) {
        self.removePartialOutput = removePartialOutput
    }

    public func start(tool: String, job prepared: PreparedJob) throws -> String {
        let id = prepared.output.path
        let job = Job(id: id, tool: tool, outputPath: prepared.output.path)
        var full = false
        let busy = registry.withLock { registry -> Bool in
            if let earlier = registry.jobs[id] {
                guard earlier.state != .exporting else { return true }
                registry.order.removeAll { $0 == id }
                registry.jobs[id] = nil
            }
            if registry.order.count >= Self.retained {
                guard let oldest = registry.order.first(where: { registry.jobs[$0]?.state != .exporting }) else {
                    full = true
                    return false
                }
                registry.order.removeAll { $0 == oldest }
                registry.jobs[oldest] = nil
            }
            registry.order.append(id)
            registry.jobs[id] = job
            return false
        }
        guard !busy else { throw ToolError.outputInUse(path: prepared.output.path) }
        guard !full else { throw ToolError.tooManyJobs(limit: Self.retained) }
        let removal = removePartialOutput
        let task = Task {
            let outcome: JobState
            do {
                let result = try await prepared.work(job.reporter)
                outcome = .completed(result)
            } catch is CancellationError {
                if job.reporter.ownsOutput { removal(job.outputPath) }
                outcome = .cancelled
            } catch {
                if job.reporter.ownsOutput { removal(job.outputPath) }
                if Task.isCancelled {
                    outcome = .cancelled
                } else {
                    let message = (error as? ToolError)?.message ?? ToolError.storeFailure(error.localizedDescription).message
                    outcome = .failed(message)
                }
            }
            self.registry.withLock { _ in
                if job.state == .exporting {
                    job.state = outcome
                    job.finished = ContinuousClock.now
                }
            }
        }
        registry.withLock { _ in job.task = task }
        return id
    }

    public func cancel(_ id: String, expectedName: String) async throws -> JobSnapshot {
        let job = try registry.withLock { registry -> Job in
            guard let job = registry.jobs[id] else { throw ToolError.unknownExport(id) }
            return job
        }
        let present = Self.snapshot(job).name
        func comparable(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        guard comparable(present) == comparable(expectedName) else {
            throw ToolError.nameMismatch(expected: expectedName, present: present)
        }
        let task = registry.withLock { _ in job.task }
        task?.cancel()
        await task?.value
        return snapshot(of: job)
    }

    public func snapshots(matching id: String?) throws -> [JobSnapshot] {
        try registry.withLock { registry in
            if let id {
                guard let job = registry.jobs[id] else { throw ToolError.unknownExport(id) }
                return [Self.snapshot(job)]
            }
            return registry.order.reversed().compactMap { registry.jobs[$0] }.map(Self.snapshot)
        }
    }

    private func snapshot(of job: Job) -> JobSnapshot {
        registry.withLock { _ in Self.snapshot(job) }
    }

    private static func snapshot(_ job: Job) -> JobSnapshot {
        let now = ContinuousClock.now
        func seconds(_ duration: Duration) -> Double {
            Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        }
        let progress: Double
        if case .completed = job.state { progress = 1 } else { progress = job.reporter.current }
        return JobSnapshot(
            id: job.id, tool: job.tool, outputPath: job.outputPath, state: job.state,
            progress: progress, phase: job.reporter.phase, startedSeconds: seconds(now - job.started),
            finishedSeconds: job.finished.map { seconds(now - $0) })
    }
}
