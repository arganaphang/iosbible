import BibleKit
import BibleKitCatalog
import SwiftData
import SwiftUI

struct ReaderView: View {
    @Environment(ReaderModel.self) private var model
    @AppStorage("reader.theme") private var theme = ReaderTheme.system
    @AppStorage("reader.font") private var font = ReaderFont.newYork
    @AppStorage("reader.textSize") private var textSize = 19.0
    @AppStorage("reader.lineSpacing") private var lineSpacing = 0.35
    @Query private var markers: [Marker]
    @Environment(\.modelContext) private var context

    @State private var showingVersions = false
    @State private var showingPicker = false
    @State private var showingMarkers = false
    @State private var showingAppearance = false
    @State private var note: NoteReference?
    @State private var editingNote: NoteTarget?
    @State private var selection: Set<Int> = []
    /// Live pinch scale; folded into `textSize` when the pinch ends.
    @State private var pinchScale = 1.0

    private var style: ReaderStyle {
        let range = ReaderStyle.textSizeRange
        return ReaderStyle(
            theme: theme,
            font: font,
            textSize: min(max(textSize * pinchScale, range.lowerBound), range.upperBound),
            lineSpacing: lineSpacing
        )
    }

    private var marks: ChapterMarks { ChapterMarks(markers, chapter: model.position) }

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
                .toolbar(selection.isEmpty ? .visible : .hidden, for: .bottomBar)
                .toolbarBackground(theme == .system ? AnyShapeStyle(.bar) : AnyShapeStyle(theme.background), for: .navigationBar)
                .safeAreaInset(edge: .bottom) {
                    if !selection.isEmpty, let bible = model.bible, let chapter = model.chapter {
                        SelectionBar(
                            bible: bible,
                            chapter: chapter,
                            versionName: model.version?.displayShortName ?? "",
                            selection: $selection,
                            marks: marks,
                            onNote: { editingNote = NoteTarget(ari: $0) }
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.snappy(duration: 0.25), value: selection.isEmpty)
        }
        .preferredColorScheme(theme.colorScheme)
        .sheet(isPresented: $showingVersions) {
            VersionsView()
        }
        .sheet(isPresented: $showingPicker) {
            if let bible = model.bible {
                BookChapterPicker(bible: bible, current: model.position) { ari in
                    model.go(to: ari)
                    showingPicker = false
                }
            }
        }
        .sheet(isPresented: $showingMarkers) {
            if let bible = model.bible {
                MarkersView(bible: bible) { ari in
                    showingMarkers = false
                    model.go(to: ari)
                }
            }
        }
        .sheet(isPresented: $showingAppearance) {
            AppearanceView()
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $note) { note in
            if let bible = model.bible {
                NoteSheet(bible: bible, note: note, style: style) { target in
                    self.note = nil
                    model.go(to: target)
                }
                .presentationDetents([.medium, .large])
            }
        }
        .sheet(item: $editingNote) { target in
            if let bible = model.bible {
                NoteEditor(
                    ari: target.ari,
                    reference: bible.reference(target.ari),
                    verseText: bible.verse(target.ari).map(VerseFormatter.plainText) ?? ""
                )
                .onDisappear { selection.removeAll() }
            }
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        #if DEBUG
        // Launch with `-debug.download <preset_name>` to start a download without tapping.
        .task {
            if let name = UserDefaults.standard.string(forKey: "debug.download"),
               model.library.installedVersion(named: name) == nil,
               let preset = model.library.catalog.preset(named: name) {
                model.library.download(preset)
            }
            // `-debug.select 3,4` pre-selects verses; `-debug.seedMarks YES` adds sample marks to Genesis 1.
            if let list = UserDefaults.standard.string(forKey: "debug.select") {
                selection = Set(list.split(separator: ",").compactMap { Int($0) })
            }
            // `-debug.show appearance|marks|versions` opens that screen.
            switch UserDefaults.standard.string(forKey: "debug.show") {
            case "appearance": showingAppearance = true
            case "marks": showingMarkers = true
            case "versions": showingVersions = true
            default: break
            }
            if UserDefaults.standard.bool(forKey: "debug.seedMarks"), markers.isEmpty {
                let store = MarkerStore(context: context)
                store.setHighlight(.yellow, on: [Ari(book: 0, chapter: 1, verse: 1)])
                store.setHighlight(.green, on: [Ari(book: 0, chapter: 1, verse: 3), Ari(book: 0, chapter: 1, verse: 4)])
                store.toggleBookmarks([Ari(book: 0, chapter: 1, verse: 2)])
                store.setNote("Terang adalah ciptaan pertama.", on: Ari(book: 0, chapter: 1, verse: 3))
            }
        }
        #endif
        .onChange(of: model.library.installed) {
            model.openFirstIfNeeded()
            model.reloadIfUpdated()
        }
        .onChange(of: model.position) { selection.removeAll() }
    }

    @ViewBuilder private var content: some View {
        if let chapter = model.chapter, let bible = model.bible {
            ChapterView(
                bible: bible,
                chapter: chapter,
                pericopes: model.pericopes,
                style: style,
                marks: marks,
                selection: $selection,
                onNote: { note = $0 },
                onSwipe: { forward in
                    if let target = forward ? model.nextChapter : model.previousChapter {
                        model.go(to: target)
                    }
                }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { pinchScale = $0.magnification }
                    .onEnded { _ in
                        textSize = style.textSize.rounded()
                        pinchScale = 1
                    }
            )
        } else {
            WelcomeView { showingVersions = true }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if model.bible != nil {
            ToolbarItem(placement: .principal) {
                Button { showingPicker = true } label: {
                    HStack(spacing: 4) {
                        Text(model.title).font(.headline)
                        Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    }
                }
                .accessibilityLabel("Go to book and chapter")
                .accessibilityValue(model.title)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(model.version?.displayShortName ?? "Versions") { showingVersions = true }
                .accessibilityLabel("Bible version")
                .accessibilityValue(model.version?.longName ?? "None")
        }
        if model.bible != nil {
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Previous Chapter", systemImage: "chevron.left") {
                    if let target = model.previousChapter { model.go(to: target) }
                }
                .disabled(model.previousChapter == nil)
                Spacer()
                Button("My Marks", systemImage: "bookmark") { showingMarkers = true }
                Button("Appearance", systemImage: "textformat") { showingAppearance = true }
                Spacer()
                Button("Next Chapter", systemImage: "chevron.right") {
                    if let target = model.nextChapter { model.go(to: target) }
                }
                .disabled(model.nextChapter == nil)
            }
        }
    }
}

struct NoteTarget: Identifiable {
    let ari: Ari
    var id: Int { ari.rawValue }
}

struct NoteReference: Identifiable, Hashable {
    enum Kind { case footnote, xref }
    let kind: Kind
    let verse: Ari
    let field: Int

    var id: Int { verse.field(field) << 1 | (kind == .xref ? 1 : 0) }
    var arif: Int { verse.field(field) }
}

struct WelcomeView: View {
    @Environment(ReaderModel.self) private var model
    let showVersions: () -> Void

    var body: some View {
        let name = ReaderModel.defaultPreset.longName
        switch model.defaultDownloadState {
        case .downloading(let progress):
            ContentUnavailableView {
                Label("Downloading \(name)", systemImage: "arrow.down.circle")
            } description: {
                VStack(spacing: 12) {
                    Text("This happens once. After that you can read offline.")
                    if let progress {
                        ProgressView(value: progress).frame(maxWidth: 240)
                    } else {
                        ProgressView()
                    }
                }
            }
        case .installing:
            ContentUnavailableView {
                Label("Preparing \(name)", systemImage: "book.closed")
            } description: {
                ProgressView()
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn’t Download \(name)", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { model.downloadDefault() }
                    .buttonStyle(.borderedProminent)
                Button("Choose Another Version", action: showVersions)
            }
        case nil:
            ContentUnavailableView {
                Label("No Bible Yet", systemImage: "book.closed")
            } description: {
                Text("Download a version to start reading. It stays on this device, so you can read offline.")
            } actions: {
                Button("Download \(name)") { model.downloadDefault() }
                    .buttonStyle(.borderedProminent)
                Button("Choose Another Version", action: showVersions)
            }
        }
    }
}
