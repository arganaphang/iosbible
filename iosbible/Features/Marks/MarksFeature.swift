import BibleKit
import Foundation

struct MarksState: Equatable {
    var kind: MarkerKind = .bookmark
    var items: [MarkerItem] = []
    var hasStarted = false
}

enum MarksIntent {
    case start
    case reload
    case selectKind(MarkerKind)
    case delete([MarkerItem])
}

/// The My Marks list: bookmarks, highlights or notes, newest first.
struct MarksFeature: Feature {
    struct Dependencies {
        var items: (MarkerKind) -> [MarkerItem]
        var observe: () -> AsyncStream<Int>
        var delete: ([MarkerItem]) -> Void
    }

    let dependencies: Dependencies

    func reduce(_ state: inout MarksState, _ intent: MarksIntent) -> Effect<MarksIntent> {
        let deps = dependencies
        switch intent {
        case .start:
            guard !state.hasStarted else { return .none }
            state.hasStarted = true
            state.items = deps.items(state.kind)
            return .run { send in for await _ in deps.observe() { send(.reload) } }
        case .reload:
            state.items = deps.items(state.kind)
            return .none
        case .selectKind(let kind):
            state.kind = kind
            state.items = deps.items(kind)
            return .none
        case .delete(let items):
            let ids = Set(items.map(\.id))
            state.items.removeAll { ids.contains($0.id) }
            return .run { _ in deps.delete(items) }
        }
    }
}

struct NoteEditorState: Equatable {
    let ari: Ari
    var text = ""
    /// Whether a note already existed when the editor opened.
    var hasSavedNote = false
    var isFinished = false
}

enum NoteEditorIntent {
    case load
    case textChanged(String)
    case save
    case delete
}

/// Edits the user's note on one verse. Saving empty text deletes the note.
struct NoteEditorFeature: Feature {
    struct Dependencies {
        var load: (Ari) -> String
        var save: (String, Ari) -> Void
    }

    let dependencies: Dependencies

    func reduce(_ state: inout NoteEditorState, _ intent: NoteEditorIntent) -> Effect<NoteEditorIntent> {
        let deps = dependencies
        let ari = state.ari
        switch intent {
        case .load:
            state.text = deps.load(ari)
            state.hasSavedNote = !state.text.isEmpty
            return .none
        case .textChanged(let text):
            state.text = text
            return .none
        case .save:
            let text = state.text
            state.isFinished = true
            return .run { _ in deps.save(text, ari) }
        case .delete:
            state.text = ""
            state.isFinished = true
            return .run { _ in deps.save("", ari) }
        }
    }
}
