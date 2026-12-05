import BibleKitCatalog
import SwiftUI

/// Installed versions and the downloadable catalog.
struct VersionsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store: Store<VersionsFeature>
    let currentPresetName: String?
    let onSelect: (InstalledVersion) -> Void

    init(store: Store<VersionsFeature>, currentPresetName: String?, onSelect: @escaping (InstalledVersion) -> Void) {
        _store = State(initialValue: store)
        self.currentPresetName = currentPresetName
        self.onSelect = onSelect
    }

    private var state: VersionsState { store.state }
    private var catalog: VersionCatalog { state.library.catalog }

    var body: some View {
        let installed = state.installed
        let sections = state.sections
        NavigationStack {
            List {
                if !installed.isEmpty {
                    Section("On This Device") {
                        ForEach(installed) { version in
                            InstalledVersionRow(
                                version: version,
                                language: VersionSections.languageName(version.locale, catalog: catalog),
                                isCurrent: version.presetName == currentPresetName,
                                update: state.hasUpdate(version) ? catalog.preset(named: version.presetName) : nil,
                                download: state.library.downloads[version.presetName],
                                send: store.send,
                                onSelect: { onSelect(version); dismiss() }
                            )
                        }
                        .onDelete { offsets in store.send(.remove(offsets.map { installed[$0] })) }
                    }
                }

                ForEach(sections, id: \.title) { section in
                    Section(section.title) {
                        ForEach(section.presets) { preset in
                            PresetRow(
                                preset: preset,
                                language: VersionSections.languageName(preset.locale, catalog: catalog),
                                download: state.library.downloads[preset.presetName],
                                send: store.send
                            )
                        }
                    }
                }

                #if DEBUG
                DeveloperSection(state: state, send: store.send)
                #endif

                if let error = state.refreshError {
                    Section {
                        Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(.secondary)
                    } footer: {
                        Text("Showing the list saved on this device. Pull down to try again.")
                    }
                }
            }
            .overlay {
                if !state.query.isEmpty, installed.isEmpty, sections.isEmpty {
                    ContentUnavailableView.search(text: state.query)
                }
            }
            .searchable(text: store.binding({ $0.query }, send: VersionsIntent.queryChanged), prompt: "Name or language")
            .navigationTitle("Versions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                if state.library.isRefreshing {
                    ToolbarItem(placement: .topBarLeading) { ProgressView() }
                }
            }
            .task { store.send(.start) }
            .refreshable { store.send(.refresh) }
        }
    }
}

private struct InstalledVersionRow: View {
    let version: InstalledVersion
    let language: String?
    let isCurrent: Bool
    /// The newer preset when an update is available.
    let update: VersionPreset?
    let download: VersionLibrary.DownloadState?
    let send: (VersionsIntent) -> Void
    let onSelect: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onSelect) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(version.longName).foregroundStyle(.primary)
                        Text([version.displayShortName, language].compactMap { $0 }.joined(separator: " · "))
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

            if let update {
                DownloadControl(
                    state: download,
                    idleTitle: "Update",
                    accessibilityName: update.longName,
                    onStart: { send(.download(update)) },
                    onCancel: { send(.cancelDownload(update.presetName)) }
                )
            }
        }
    }
}

private struct PresetRow: View {
    let preset: VersionPreset
    let language: String?
    let download: VersionLibrary.DownloadState?
    let send: (VersionsIntent) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(preset.longName)
                Text([preset.shortName, language].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let description = preset.description, description != preset.longName {
                    Text(description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if case .failed(let message) = download {
                    Text(message).font(.footnote).foregroundStyle(.red)
                }
            }
            Spacer(minLength: 0)
            DownloadControl(
                state: download,
                idleTitle: "Get",
                accessibilityName: preset.longName,
                onStart: { send(.download(preset)) },
                onCancel: { send(.cancelDownload(preset.presetName)) }
            )
        }
    }
}

/// Download button that turns into progress while the file downloads.
struct DownloadControl: View {
    let state: VersionLibrary.DownloadState?
    let idleTitle: LocalizedStringKey
    let accessibilityName: String
    let onStart: () -> Void
    let onCancel: () -> Void

    var body: some View {
        switch state {
        case .downloading(let progress):
            Button(action: onCancel) {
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
            .accessibilityValue(progress.map { String(localized: "\(Int($0 * 100)) percent") } ?? String(localized: "Starting"))
        case .installing:
            ProgressView()
                .frame(width: 28, height: 28)
                .accessibilityLabel("Installing")
        case .failed:
            Button("Retry", action: onStart)
                .buttonStyle(.bordered)
                .controlSize(.small)
        case nil:
            Button(idleTitle, action: onStart)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Download \(accessibilityName)")
        }
    }
}

#if DEBUG
/// Debug builds only: download a version by its preset code, including ones the list leaves out.
private struct DeveloperSection: View {
    let state: VersionsState
    let send: (VersionsIntent) -> Void

    var body: some View {
        let code = state.normalizedCode
        let isInstalled = state.library.installed.contains { $0.presetName == code }
        let download = state.library.downloads[code]
        Section {
            HStack {
                TextField("Version code, e.g. en-kjv", text: Binding(get: { state.code }, set: { send(.codeChanged($0)) }))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { send(.downloadCode) }
                if download != nil {
                    DownloadControl(
                        state: download, idleTitle: "Get", accessibilityName: code,
                        onStart: { send(.downloadCode) }, onCancel: { send(.cancelDownload(code)) }
                    )
                } else {
                    Button("Get") { send(.downloadCode) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(code.isEmpty || isInstalled)
                }
            }
            if case .failed(let message) = download {
                Text(message).font(.footnote).foregroundStyle(.red)
            } else if isInstalled {
                Text("Already on this device.").font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Developer")
        } footer: {
            Text("Debug builds only. Names come from the downloaded file.")
        }
    }
}
#endif
