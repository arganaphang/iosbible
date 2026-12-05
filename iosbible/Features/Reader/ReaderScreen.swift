import BibleKit
import BibleKitCatalog
import SwiftUI

/// The main screen. Renders `ReaderState` and the appearance settings, and turns taps into intents.
struct ReaderScreen: View {
    let reader: Store<ReaderFeature>
    let appearance: Store<AppearanceFeature>
    let dependencies: AppDependencies

    private var state: ReaderState { reader.state }
    private var style: ReaderStyle { appearance.state.style }

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
                .toolbar(state.selection.isEmpty ? .visible : .hidden, for: .bottomBar)
                .toolbarBackground(
                    style.theme == .system ? AnyShapeStyle(.bar) : AnyShapeStyle(style.theme.background),
                    for: .navigationBar
                )
                .safeAreaInset(edge: .bottom) { selectionBar }
                .animation(.snappy(duration: 0.25), value: state.selection.isEmpty)
        }
        .preferredColorScheme(style.theme.colorScheme)
        .sheet(item: destination, content: sheet)
        .alert("Something went wrong", isPresented: errorBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(state.errorMessage ?? "")
        }
        .task { reader.send(.start) }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if let chapter = state.chapter {
            ChapterView(
                chapter: chapter,
                pericopes: state.pericopes,
                marks: state.marks,
                selection: state.selection,
                scrollTarget: state.scrollTarget,
                style: style,
                onToggleVerse: { reader.send(.toggleVerse($0)) },
                onStudyNote: { reader.send(.present(.studyNote($0))) },
                onSwipe: { reader.send($0 ? .goToNextChapter : .goToPreviousChapter) },
                onScrollTargetHandled: { reader.send(.scrollTargetHandled) }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { appearance.send(.pinchChanged($0.magnification)) }
                    .onEnded { _ in appearance.send(.pinchEnded) }
            )
        } else {
            WelcomeView(
                versionName: dependencies.defaultPreset.longName,
                download: state.defaultDownload,
                onDownload: { reader.send(.downloadDefault) },
                onChooseVersion: { reader.send(.present(.versions)) }
            )
        }
    }

    @ViewBuilder private var selectionBar: some View {
        if !state.selection.isEmpty {
            SelectionBar(
                reference: state.selectionReference,
                selection: state.selectedVerses,
                marks: state.marks,
                send: reader.send
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if state.bible != nil {
            ToolbarItem(placement: .principal) {
                Button { reader.send(.present(.bookPicker)) } label: {
                    HStack(spacing: 4) {
                        Text(state.title).font(.headline)
                        Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    }
                }
                .accessibilityLabel("Go to book and chapter")
                .accessibilityValue(state.title)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(state.version?.displayShortName ?? String(localized: "Versions")) { reader.send(.present(.versions)) }
                .accessibilityLabel("Bible version")
                .accessibilityValue(state.version?.longName ?? String(localized: "None"))
        }
        if state.bible != nil {
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Previous Chapter", systemImage: "chevron.left") { reader.send(.goToPreviousChapter) }
                    .disabled(state.previousChapter == nil)
                Spacer()
                Button("My Marks", systemImage: "bookmark") { reader.send(.present(.marks)) }
                Button("Appearance", systemImage: "textformat") { reader.send(.present(.appearance)) }
                Spacer()
                Button("Next Chapter", systemImage: "chevron.right") { reader.send(.goToNextChapter) }
                    .disabled(state.nextChapter == nil)
            }
        }
    }

    // MARK: Sheets

    private var destination: Binding<ReaderDestination?> {
        Binding(get: { reader.state.destination }, set: { if $0 == nil { reader.send(.dismiss) } })
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { reader.state.errorMessage != nil }, set: { if !$0 { reader.send(.dismissError) } })
    }

    @ViewBuilder private func sheet(_ destination: ReaderDestination) -> some View {
        switch destination {
        case .versions:
            VersionsScreen(
                store: dependencies.makeVersionsStore(),
                currentPresetName: state.version?.presetName,
                onSelect: { reader.send(.openVersion($0)) }
            )
        case .bookPicker:
            if let bible = state.bible {
                BookChapterPicker(bible: bible, current: state.position) { reader.send(.go($0)) }
            }
        case .marks:
            if let bible = state.bible {
                MarksScreen(store: dependencies.makeMarksStore(), bible: bible) { reader.send(.go($0)) }
            }
        case .appearance:
            AppearanceScreen(store: appearance)
                .presentationDetents([.medium, .large])
        case .studyNote(let note):
            if let bible = state.bible {
                StudyNoteSheet(bible: bible, note: note, style: style) { reader.send(.go($0)) }
                    .presentationDetents([.medium, .large])
            }
        case .shareCard(let content):
            ShareCardScreen(
                store: dependencies.makeShareCardStore(content: content),
                instagramAvailable: AppConfiguration.facebookAppID != nil
            )
        case .noteEditor(let ari):
            if let bible = state.bible {
                NoteEditorScreen(
                    store: dependencies.makeNoteEditorStore(ari: ari),
                    reference: bible.reference(ari),
                    verseText: bible.verse(ari).map(VerseFormatter.plainText) ?? "",
                    onClose: { reader.send(.dismiss) }
                )
            }
        }
    }
}
