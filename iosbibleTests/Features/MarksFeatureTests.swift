import BibleKit
import Testing
@testable import iosbible

@MainActor
struct MarkerRepositoryTests {
    let repo = MarkerRepository.inMemory()
    let v1 = Ari(book: 0, chapter: 1, verse: 1)
    let v2 = Ari(book: 0, chapter: 1, verse: 2)

    @Test func bookmarksToggleAsAGroup() {
        repo.toggleBookmarks([v1])
        repo.toggleBookmarks([v1, v2])   // not all bookmarked → adds v2
        #expect(repo.chapterMarks(v1).bookmarks == [1, 2])
        repo.toggleBookmarks([v1, v2])   // all bookmarked → removes both
        #expect(repo.chapterMarks(v1).bookmarks.isEmpty)
    }

    @Test func oneHighlightPerVerse() {
        repo.setHighlight(.yellow, on: [v1, v2])
        repo.setHighlight(.blue, on: [v1])
        #expect(repo.chapterMarks(v1).highlights == [1: .blue, 2: .yellow])
        #expect(repo.items(.highlight).count == 2)
        repo.setHighlight(nil, on: [v1, v2])
        #expect(repo.items(.highlight).isEmpty)
    }

    @Test func emptyNoteDeletes() {
        repo.setNote("first", on: v1)
        repo.setNote("second", on: v1)
        #expect(repo.note(on: v1) == "second")
        #expect(repo.items(.note).count == 1)
        repo.setNote("   \n", on: v1)
        #expect(repo.items(.note).isEmpty)
    }

    @Test func chapterMarksOnlyCoverThatChapter() {
        repo.toggleBookmarks([Ari(book: 0, chapter: 2, verse: 1)])
        #expect(repo.chapterMarks(v1).bookmarks.isEmpty)
    }

    @Test func revisionChangesOnWrite() {
        let before = repo.revision
        repo.toggleBookmarks([v1])
        #expect(repo.revision == before + 1)
    }
}

@MainActor
struct MarksFeatureTests {
    let repo = MarkerRepository.inMemory()

    private var feature: MarksFeature {
        MarksFeature(dependencies: .init(
            items: repo.items, observe: { AsyncStream { $0.finish() } }, delete: { repo.delete($0.map(\.id)) }
        ))
    }

    @Test func listsByKindAndDeletes() async {
        repo.toggleBookmarks([Ari(book: 0, chapter: 1, verse: 1)])
        repo.setNote("hi", on: Ari(book: 0, chapter: 1, verse: 2))
        var state = MarksState()
        _ = feature.reduce(&state, .start)
        #expect(state.items.count == 1)
        _ = feature.reduce(&state, .selectKind(.note))
        #expect(state.items.map(\.text) == ["hi"])
        _ = await feature.reduce(&state, .delete(state.items)).run()
        #expect(state.items.isEmpty)
        #expect(repo.items(.note).isEmpty)
    }

    @Test func noteEditorLoadsSavesAndDeletes() async {
        let ari = Ari(book: 0, chapter: 1, verse: 3)
        let editor = NoteEditorFeature(dependencies: .init(load: repo.note, save: { repo.setNote($0, on: $1) }))
        var state = NoteEditorState(ari: ari)
        _ = editor.reduce(&state, .load)
        #expect(!state.hasSavedNote)
        _ = editor.reduce(&state, .textChanged("Light"))
        _ = await editor.reduce(&state, .save).run()
        #expect(state.isFinished)
        #expect(repo.note(on: ari) == "Light")

        var reopened = NoteEditorState(ari: ari)
        _ = editor.reduce(&reopened, .load)
        #expect(reopened.hasSavedNote)
        _ = await editor.reduce(&reopened, .delete).run()
        #expect(repo.note(on: ari).isEmpty)
    }
}
