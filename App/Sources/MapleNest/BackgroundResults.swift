import MapleNestEngine
import Observation

/// Runs slow engine work (the Stress Test, the optimizer's side-by-side) off the main thread and keeps
/// the results for the last few inputs, so several screens can read them without blocking a redraw.
@MainActor @Observable
final class BackgroundResults<Input: Equatable & Sendable, Output: Sendable> {
    private var results: [(input: Input, output: Output)] = []
    @ObservationIgnored private var waiting: [Input] = []
    @ObservationIgnored private var running: Input?
    @ObservationIgnored private let work: @Sendable (Input) -> Output
    /// How many inputs to remember: enough for the main plan and its Scenarios side by side.
    @ObservationIgnored var capacity = 8

    init(_ work: @escaping @Sendable (Input) -> Output) {
        self.work = work
    }

    /// The result for `input`, or nil while it is still running (it starts if it hasn't).
    func result(for input: Input) -> Output? {
        if let found = results.first(where: { $0.input == input }) { return found.output }
        request(input)
        return nil
    }

    private func request(_ input: Input) {
        guard running != input, !waiting.contains(input) else { return }
        waiting.append(input)
        // A burst of edits queues many inputs; only the newest few are still worth running.
        if waiting.count > capacity { waiting.removeFirst(waiting.count - capacity) }
        // Start on the next turn of the run loop, never while a view is being drawn.
        Task { self.startNext() }
    }

    private func startNext() {
        guard running == nil, let input = waiting.popLast() else { return }
        running = input
        let work = self.work
        Task {
            let output = await Task.detached(priority: .userInitiated) { work(input) }.value
            results.append((input, output))
            if results.count > capacity { results.removeFirst(results.count - capacity) }
            running = nil
            startNext()
        }
    }
}

/// What a Stress Test runs: the plan and the Withdrawal Strategy its Projection follows.
struct StressTestInput: Equatable, Sendable {
    let plan: Plan
    let strategy: WithdrawalStrategy
}

/// One Spouse's CPP and OAS timing grid is keyed by the plan and which Spouse.
struct TimingGridInput: Equatable, Sendable {
    let plan: Plan
    let spouse: Int
}

/// Opportunities are keyed by the plan and its timing grids, which they reuse.
struct OpportunitiesInput: Equatable, Sendable {
    let plan: Plan
    let grids: [TimingGrid]
}
