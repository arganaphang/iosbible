import Observation
import SwiftUI

/// A screen's logic in MVI form: `reduce` turns the current state and an intent into the next state,
/// and returns any side effect to run. Reducers stay synchronous and free of I/O, so they can be
/// unit-tested by sending intents and checking state.
protocol Feature {
    associatedtype State
    associatedtype Intent

    func reduce(_ state: inout State, _ intent: Intent) -> Effect<Intent>
}

/// Work a reducer asks for: I/O, long-running observation, or follow-up intents.
struct Effect<Intent> {
    typealias Send = (Intent) -> Void
    typealias Operation = (_ send: @escaping Send) async -> Void

    let operations: [Operation]

    static var none: Effect { Effect(operations: []) }

    /// Runs `operation`; it may `send` intents back to the store as results arrive.
    static func run(_ operation: @escaping Operation) -> Effect {
        Effect(operations: [operation])
    }

    /// Sends another intent right after this one is reduced.
    static func send(_ intent: Intent) -> Effect {
        .run { send in send(intent) }
    }

    static func merge(_ effects: Effect...) -> Effect {
        Effect(operations: effects.flatMap(\.operations))
    }
}

/// Holds a feature's state for SwiftUI. Views read `state` and call `send`; nothing else mutates it.
@Observable
final class Store<F: Feature> {
    private(set) var state: F.State

    @ObservationIgnored private let feature: F
    @ObservationIgnored private var tasks: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var nextTaskID = 0

    init(initialState: F.State, feature: F) {
        self.state = initialState
        self.feature = feature
    }

    func send(_ intent: F.Intent) {
        let effect = feature.reduce(&state, intent)
        for operation in effect.operations {
            let id = nextTaskID
            nextTaskID += 1
            tasks[id] = Task { [weak self] in
                await operation { intent in self?.send(intent) }
                self?.tasks[id] = nil
            }
        }
    }

    /// A binding whose writes go through an intent, for controls such as sliders and pickers.
    func binding<Value>(_ get: @escaping (F.State) -> Value, send intent: @escaping (Value) -> F.Intent) -> Binding<Value> {
        Binding(get: { get(self.state) }, set: { self.send(intent($0)) })
    }

    deinit {
        for task in tasks.values { task.cancel() }
    }
}
