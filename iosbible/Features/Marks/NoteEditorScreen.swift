import BibleKit
import SwiftUI

/// Edits the user's note on one verse.
struct NoteEditorScreen: View {
    @State private var store: Store<NoteEditorFeature>
    let reference: String
    let verseText: String
    let onClose: () -> Void
    @FocusState private var focused: Bool

    init(store: Store<NoteEditorFeature>, reference: String, verseText: String, onClose: @escaping () -> Void) {
        _store = State(initialValue: store)
        self.reference = reference
        self.verseText = verseText
        self.onClose = onClose
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(verseText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Section("Note") {
                    TextEditor(text: store.binding({ $0.text }, send: NoteEditorIntent.textChanged))
                        .frame(minHeight: 180)
                        .focused($focused)
                }
                if store.state.hasSavedNote {
                    Section {
                        Button("Delete Note", role: .destructive) { store.send(.delete) }
                    }
                }
            }
            .navigationTitle(reference)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onClose)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { store.send(.save) }
                }
            }
            .task {
                store.send(.load)
                focused = true
            }
            .onChange(of: store.state.isFinished) { if store.state.isFinished { onClose() } }
        }
    }
}
