import Observation

/// Turns an expression over `@Observable` objects into a stream of its values. The stream yields the
/// current value first, then each new value after a change. Used by effects to watch repositories.
func observationStream<Value: Sendable>(_ value: @escaping @MainActor @Sendable () -> Value) -> AsyncStream<Value> {
    AsyncStream { continuation in
        let task = Task { @MainActor in
            for await next in Observations(value) {
                continuation.yield(next)
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}
