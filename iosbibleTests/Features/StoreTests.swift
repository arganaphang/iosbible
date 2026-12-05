import SwiftUI
import Testing
@testable import iosbible

@MainActor
struct StoreTests {
    struct Counter: Feature {
        enum Intent { case add(Int), addLater(Int) }
        func reduce(_ state: inout Int, _ intent: Intent) -> Effect<Intent> {
            switch intent {
            case .add(let n):
                state += n
                return .none
            case .addLater(let n):
                return .run { send in send(.add(n)) }
            }
        }
    }

    @Test func effectsFeedIntentsBackIntoTheStore() async {
        let store = Store(initialState: 0, feature: Counter())
        store.send(.add(2))
        #expect(store.state == 2)
        store.send(.addLater(3))
        for _ in 0 ..< 10 where store.state != 5 { await Task.yield() }
        #expect(store.state == 5)
    }

    @Test func bindingSendsIntent() {
        let store = Store(initialState: 0, feature: Counter())
        let binding = store.binding({ $0 }, send: { .add($0) })
        binding.wrappedValue = 4
        #expect(store.state == 4)
    }
}
