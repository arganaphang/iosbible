import BibleKit
import BibleKitCatalog
import SwiftUI

struct VersionsView: View {
    @Environment(ReaderModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var refreshError: String?

    private var library: VersionLibrary { model.library }

    var body: some View {
        NavigationStack {
            List {
                if !installed.isEmpty {
                    Section("On This Device") {
                        ForEach(installed) { version in
                            InstalledRow(version: version, isCurrent: version.presetName == model.version?.presetName)
                        }
                        .onDelete { offsets in
                            for i in offsets { model.remove(installed[i]) }
                        }
                    }
                }

                ForEach(availableSections, id: \.title) { section in
                    Section(section.title) {
                        ForEach(section.presets) { preset in
                            PresetRow(preset: preset)
                        }
                    }
                }

                #if DEBUG
                AddByCodeSection()
                #endif

                if let refreshError {
                    Section {
                        Label(refreshError, systemImage: "wifi.exclamationmark")
                            .foregroundStyle(.secondary)
                    } footer: {
                        Text("Showing the list saved on this device. Pull down to try again.")
                    }
                }
            }
            .overlay {
                if !query.isEmpty, installed.isEmpty, availableSections.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, prompt: "Name or language")
            .navigationTitle("Versions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                if library.isRefreshingCatalog {
                    ToolbarItem(placement: .topBarLeading) { ProgressView() }
                }
            }
            .task { await refresh() }
            .refreshable { await refresh() }
        }
    }

    private func refresh() async {
        do {
            try await library.refreshCatalog()
            refreshError = nil
        } catch {
            refreshError = "Couldn’t update the version list: \(error.localizedDescription)"
        }
    }

    // MARK: Data

    private var installed: [InstalledVersion] {
        library.installed.filter { matches($0.longName, $0.shortName, $0.locale) }
    }

    private struct PresetSection {
        let title: String
        let presets: [VersionPreset]
    }

    /// Server-defined groups first (Recommended, English, …), then one section per language.
    private var availableSections: [PresetSection] {
        let catalog = library.catalog
        let installedNames = Set(library.installed.map(\.presetName))
        let presets = catalog.visiblePresets.filter {
            !installedNames.contains($0.presetName) && matches($0.longName, $0.shortName, $0.locale, $0.description)
        }
        func sorted(_ list: [VersionPreset]) -> [VersionPreset] {
            list.sorted { $0.longName.localizedCaseInsensitiveCompare($1.longName) == .orderedAscending }
        }
        let grouped = Dictionary(grouping: presets) { catalog.groupTitle(for: $0.groupOrder) != nil ? $0.groupOrder : nil }
        let named = grouped.compactMap { order, list in order.map { ($0, list) } }
            .sorted { $0.0 < $1.0 }
            .map { PresetSection(title: catalog.groupTitle(for: $0.0)!, presets: sorted($0.1)) }
        let byLanguage = Dictionary(grouping: grouped[nil] ?? []) { languageName($0.locale, catalog: catalog) ?? $0.locale }
            .sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
            .map { PresetSection(title: $0.key, presets: sorted($0.value)) }
        return named + byLanguage
    }

    private func matches(_ fields: String?...) -> Bool {
        guard !query.isEmpty else { return true }
        return fields.contains { $0?.localizedCaseInsensitiveContains(query) ?? false }
            || fields.contains { field in
                field.flatMap { Locale.current.localizedString(forLanguageCode: $0) }?
                    .localizedCaseInsensitiveContains(query) ?? false
            }
    }
}

func languageName(_ locale: String?, catalog: VersionCatalog) -> String? {
    guard let locale else { return nil }
    return catalog.localeDisplay?[locale] ?? Locale.current.localizedString(forLanguageCode: locale)
}

private struct InstalledRow: View {
    @Environment(ReaderModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let version: InstalledVersion
    let isCurrent: Bool

    var body: some View {
        let library = model.library
        let preset = library.catalog.preset(named: version.presetName)
        HStack(spacing: 12) {
            Button {
                model.open(version)
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(version.longName).foregroundStyle(.primary)
                        Text([version.displayShortName, languageName(version.locale, catalog: library.catalog)]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isCurrent {
                        Image(systemName: "checkmark")
                            .foregroundStyle(.tint)
                            .accessibilityLabel("Current version")
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if let preset, library.hasUpdate(version) {
                DownloadControl(preset: preset, idleTitle: "Update")
            }
        }
    }
}

private struct PresetRow: View {
    @Environment(ReaderModel.self) private var model
    let preset: VersionPreset

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(preset.longName)
                Text([preset.shortName, languageName(preset.locale, catalog: model.library.catalog)]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let description = preset.description, description != preset.longName {
                    Text(description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if case .failed(let message) = model.library.downloads[preset.presetName] {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            Spacer(minLength: 0)
            DownloadControl(preset: preset, idleTitle: "Get")
        }
    }
}

/// Download button that turns into progress while the file downloads.
private struct DownloadControl: View {
    @Environment(ReaderModel.self) private var model
    let preset: VersionPreset
    let idleTitle: LocalizedStringKey

    var body: some View {
        let library = model.library
        switch library.downloads[preset.presetName] {
        case .downloading(let progress):
            Button {
                library.cancelDownload(preset.presetName)
            } label: {
                ZStack {
                    if let progress {
                        ProgressView(value: progress).progressViewStyle(.circular)
                    } else {
                        ProgressView()
                    }
                    Image(systemName: "stop.fill").font(.system(size: 8))
                }
                .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel download")
            .accessibilityValue(progress.map { "\(Int($0 * 100)) percent" } ?? "Starting")
        case .installing:
            ProgressView()
                .frame(width: 28, height: 28)
                .accessibilityLabel("Installing")
        case .failed:
            Button("Retry") { library.download(preset) }
                .buttonStyle(.bordered)
                .controlSize(.small)
        case nil:
            Button(idleTitle) { library.download(preset) }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Download \(preset.longName)")
        }
    }
}

#if DEBUG
/// Debug builds only: download a version by its preset code, including ones the list leaves out.
/// Only use this for versions you have the right to download.
private struct AddByCodeSection: View {
    @Environment(ReaderModel.self) private var model
    @State private var code = ""

    private var trimmed: String { code.trimmingCharacters(in: .whitespaces).lowercased() }

    var body: some View {
        let library = model.library
        Section {
            HStack {
                TextField("Version code, e.g. en-kjv", text: $code)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit(start)
                if library.downloads[trimmed] != nil {
                    DownloadControl(preset: preset, idleTitle: "Get")
                } else {
                    Button("Get", action: start)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(trimmed.isEmpty || library.installedVersion(named: trimmed) != nil)
                }
            }
            if case .failed(let message) = library.downloads[trimmed] {
                Text(message).font(.footnote).foregroundStyle(.red)
            } else if library.installedVersion(named: trimmed) != nil {
                Text("Already on this device.").font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Developer")
        } footer: {
            Text("Debug builds only. Names come from the downloaded file.")
        }
    }

    private var preset: VersionPreset {
        model.library.catalog.preset(named: trimmed) ?? VersionPreset(
            locale: "", presetName: trimmed, shortName: nil, longName: trimmed,
            description: nil, modifyTime: 0, groupOrder: 0
        )
    }

    private func start() {
        guard !trimmed.isEmpty, model.library.installedVersion(named: trimmed) == nil else { return }
        model.library.clearFailure(trimmed)
        model.library.download(preset)
    }
}
#endif
