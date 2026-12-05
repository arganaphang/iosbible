import BibleKitCatalog
import Foundation

/// The version library as the Versions screen sees it.
struct LibrarySnapshot: Equatable, Sendable {
    var installed: [InstalledVersion] = []
    var catalog = VersionCatalog.empty
    var downloads: [String: VersionLibrary.DownloadState] = [:]
    var isRefreshing = false
}

struct VersionsState {
    var library = LibrarySnapshot()
    var query = ""
    var refreshError: String?
    /// Debug builds: preset code typed into the Developer section.
    var code = ""
    var hasStarted = false

    var installed: [InstalledVersion] {
        library.installed.filter { VersionSections.matches(query, $0.longName, $0.shortName, $0.locale) }
    }

    var sections: [VersionSection] {
        VersionSections.make(catalog: library.catalog, installed: library.installed, query: query)
    }

    func hasUpdate(_ version: InstalledVersion) -> Bool {
        guard version.modifyTime != 0, let preset = library.catalog.preset(named: version.presetName) else { return false }
        return preset.modifyTime > version.modifyTime
    }

    var normalizedCode: String { code.trimmingCharacters(in: .whitespaces).lowercased() }

    /// The preset for the typed code, taken from the list when known.
    var presetForCode: VersionPreset {
        library.catalog.preset(named: normalizedCode) ?? VersionPreset(
            locale: "", presetName: normalizedCode, shortName: nil, longName: normalizedCode,
            description: nil, modifyTime: 0, groupOrder: 0
        )
    }
}

enum VersionsIntent {
    case start
    case libraryChanged(LibrarySnapshot)
    case refresh
    case refreshFinished(error: String?)
    case queryChanged(String)
    case download(VersionPreset)
    case cancelDownload(String)
    case remove([InstalledVersion])
    case codeChanged(String)
    case downloadCode
}

struct VersionsFeature: Feature {
    struct Dependencies {
        var snapshot: () -> LibrarySnapshot
        var observe: () -> AsyncStream<LibrarySnapshot>
        var refreshCatalog: () async throws -> Void
        var download: (VersionPreset) -> Void
        var cancel: (String) -> Void
        var clearFailure: (String) -> Void
        var remove: (InstalledVersion) -> Void
    }

    let dependencies: Dependencies

    func reduce(_ state: inout VersionsState, _ intent: VersionsIntent) -> Effect<VersionsIntent> {
        let deps = dependencies
        switch intent {
        case .start:
            guard !state.hasStarted else { return .none }
            state.hasStarted = true
            state.library = deps.snapshot()
            return .merge(
                .run { send in for await snapshot in deps.observe() { send(.libraryChanged(snapshot)) } },
                .send(.refresh)
            )

        case .libraryChanged(let snapshot):
            state.library = snapshot
            return .none

        case .refresh:
            return .run { send in
                do {
                    try await deps.refreshCatalog()
                    send(.refreshFinished(error: nil))
                } catch {
                    send(.refreshFinished(error: String(localized: "Couldn’t update the version list: \(error.localizedDescription)")))
                }
            }

        case .refreshFinished(let error):
            state.refreshError = error
            return .none

        case .queryChanged(let query):
            state.query = query
            return .none

        case .download(let preset):
            return .run { _ in
                deps.clearFailure(preset.presetName)
                deps.download(preset)
            }

        case .cancelDownload(let name):
            return .run { _ in deps.cancel(name) }

        case .remove(let versions):
            return .run { _ in versions.forEach(deps.remove) }

        case .codeChanged(let code):
            state.code = code
            return .none

        case .downloadCode:
            let code = state.normalizedCode
            guard !code.isEmpty, !state.library.installed.contains(where: { $0.presetName == code }) else { return .none }
            return .send(.download(state.presetForCode))
        }
    }
}

/// A titled group of downloadable versions.
struct VersionSection: Equatable {
    let title: String
    let presets: [VersionPreset]
}

/// Builds the "Available" part of the version list. Pure, so it is easy to test.
enum VersionSections {
    /// Server-defined groups first (Recommended, English, …), then one section per language.
    /// Installed and hidden versions are left out.
    static func make(catalog: VersionCatalog, installed: [InstalledVersion], query: String) -> [VersionSection] {
        let installedNames = Set(installed.map(\.presetName))
        let presets = catalog.visiblePresets.filter {
            !installedNames.contains($0.presetName) && matches(query, $0.longName, $0.shortName, $0.locale, $0.description)
        }
        func sorted(_ list: [VersionPreset]) -> [VersionPreset] {
            list.sorted { $0.longName.localizedCaseInsensitiveCompare($1.longName) == .orderedAscending }
        }
        let grouped = Dictionary(grouping: presets) { catalog.groupTitle(for: $0.groupOrder) != nil ? $0.groupOrder : nil }
        let named = grouped.compactMap { order, list in order.map { ($0, list) } }
            .sorted { $0.0 < $1.0 }
            .map { VersionSection(title: catalog.groupTitle(for: $0.0)!, presets: sorted($0.1)) }
        let byLanguage = Dictionary(grouping: grouped[nil] ?? []) { languageName($0.locale, catalog: catalog) ?? $0.locale }
            .sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
            .map { VersionSection(title: $0.key, presets: sorted($0.value)) }
        return named + byLanguage
    }

    /// True when the query is empty or any field (or the language name of a locale field) contains it.
    static func matches(_ query: String, _ fields: String?...) -> Bool {
        guard !query.isEmpty else { return true }
        return fields.contains { $0?.localizedCaseInsensitiveContains(query) ?? false }
            || fields.contains { field in
                field.flatMap { Locale.current.localizedString(forLanguageCode: $0) }?
                    .localizedCaseInsensitiveContains(query) ?? false
            }
    }

    static func languageName(_ locale: String?, catalog: VersionCatalog) -> String? {
        guard let locale, !locale.isEmpty else { return nil }
        return catalog.localeDisplay?[locale] ?? Locale.current.localizedString(forLanguageCode: locale)
    }
}
