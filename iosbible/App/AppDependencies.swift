import BibleKit
import BibleKitCatalog
import SwiftData
import UIKit

/// Builds the long-lived services and the stores for each feature. The one place that wires
/// concrete implementations to the features' dependency closures.
final class AppDependencies {
    /// Terjemahan Baru: listed in the version picker and downloaded on first launch.
    /// The server serves it but leaves it out of its list, so the app adds it.
    let defaultPreset = VersionPreset(
        locale: "in",
        presetName: "in-tb",
        shortName: "TB",
        longName: "Terjemahan Baru",
        description: "Terjemahan Baru (1974), Lembaga Alkitab Indonesia",
        modifyTime: 0,
        groupOrder: 5
    )

    let library: VersionLibrary
    let modelContainer: ModelContainer
    let markers: MarkerRepository
    let settings: SettingsRepository

    let reader: Store<ReaderFeature>
    let appearance: Store<AppearanceFeature>

    init(
        library: VersionLibrary? = nil,
        modelContainer: ModelContainer? = nil,
        settings: SettingsRepository = SettingsRepository()
    ) {
        let library = library ?? VersionLibrary()
        let modelContainer = modelContainer ?? (try! ModelContainer(for: Marker.self))
        library.additionalPresets = [defaultPreset]
        self.library = library
        self.modelContainer = modelContainer
        self.markers = MarkerRepository(container: modelContainer)
        self.settings = settings

        appearance = Store(
            initialState: AppearanceState(settings: settings.loadSettings()),
            feature: AppearanceFeature(save: settings.save)
        )

        let markers = self.markers
        let preset = defaultPreset
        let status = { LibraryStatus(installed: library.installed, defaultDownload: library.downloads[preset.presetName]) }
        reader = Store(
            initialState: ReaderState(),
            feature: ReaderFeature(dependencies: .init(
                defaultPreset: preset,
                libraryStatus: status,
                observeLibrary: { observationStream(status) },
                openBible: library.open,
                download: library.download,
                chapterMarks: markers.chapterMarks,
                observeMarkers: { observationStream { markers.revision } },
                toggleBookmarks: markers.toggleBookmarks,
                setHighlight: markers.setHighlight,
                settings: settings,
                copy: { UIPasteboard.general.string = $0 }
            ))
        )
    }

    // MARK: Screen stores, created when a sheet opens

    func makeVersionsStore() -> Store<VersionsFeature> {
        let library = self.library
        let snapshot = {
            LibrarySnapshot(
                installed: library.installed,
                catalog: library.catalog,
                downloads: library.downloads,
                isRefreshing: library.isRefreshingCatalog
            )
        }
        return Store(initialState: VersionsState(), feature: VersionsFeature(dependencies: .init(
            snapshot: snapshot,
            observe: { observationStream(snapshot) },
            refreshCatalog: library.refreshCatalog,
            download: library.download,
            cancel: library.cancelDownload,
            clearFailure: library.clearFailure,
            remove: library.remove
        )))
    }

    func makeMarksStore() -> Store<MarksFeature> {
        let markers = self.markers
        return Store(initialState: MarksState(), feature: MarksFeature(dependencies: .init(
            items: markers.items,
            observe: { observationStream { markers.revision } },
            delete: { markers.delete($0.map(\.id)) }
        )))
    }

    func makeShareCardStore(content: ShareCardContent) -> Store<ShareCardFeature> {
        let settings = self.settings
        return Store(initialState: ShareCardState(content: content), feature: ShareCardFeature(dependencies: .init(
            loadStyle: { settings.shareCardStyle },
            saveStyle: settings.saveShareCardStyle,
            shareToInstagram: { png in
                guard let appID = AppConfiguration.facebookAppID else { return false }
                return await InstagramStories.share(png: png, facebookAppID: appID)
            }
        )))
    }

    func makeNoteEditorStore(ari: Ari) -> Store<NoteEditorFeature> {
        let markers = self.markers
        return Store(initialState: NoteEditorState(ari: ari), feature: NoteEditorFeature(dependencies: .init(
            load: markers.note,
            save: { markers.setNote($0, on: $1) }
        )))
    }
}
