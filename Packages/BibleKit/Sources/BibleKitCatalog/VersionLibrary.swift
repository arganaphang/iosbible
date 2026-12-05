import BibleKit
import Foundation
import Observation

/// A Bible version stored on this device.
public struct InstalledVersion: Codable, Hashable, Sendable, Identifiable {
    public let presetName: String
    public let shortName: String?
    public let longName: String
    public let locale: String?
    public let modifyTime: Int
    public let filename: String
    public let installedAt: Date

    public var id: String { presetName }
    public var displayShortName: String { shortName ?? presetName }
}

/// Keeps the list of installed versions, the downloadable catalog, and running downloads.
///
/// Files live in `directory` as `<preset_name>.yes` (decompressed), with `installed.json`
/// as the manifest and `catalog.json` caching the last fetched version list.
@MainActor
@Observable
public final class VersionLibrary {
    public enum DownloadState: Equatable, Sendable {
        /// 0...1, or nil while the size is unknown.
        case downloading(progress: Double?)
        case installing
        case failed(String)
    }

    public private(set) var installed: [InstalledVersion] = []
    /// The server's list plus `additionalPresets`.
    public var catalog: VersionCatalog { baseCatalog.adding(additionalPresets) }
    /// Versions to list even though the server's list leaves them out.
    public var additionalPresets: [VersionPreset] = []
    private var baseCatalog: VersionCatalog
    public private(set) var downloads: [String: DownloadState] = [:]
    public private(set) var isRefreshingCatalog = false

    public let directory: URL
    public let client: CatalogClient

    @ObservationIgnored private var catalogModifyTime = 0
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]

    public static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Bibles", directoryHint: .isDirectory)
    }

    public init(directory: URL = VersionLibrary.defaultDirectory, client: CatalogClient = CatalogClient()) {
        self.directory = directory
        self.client = client
        self.baseCatalog = .bundled
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        loadManifest()
        loadCachedCatalog()
    }

    // MARK: Installed versions

    public func fileURL(for version: InstalledVersion) -> URL {
        directory.appending(path: version.filename)
    }

    public func installedVersion(named presetName: String) -> InstalledVersion? {
        installed.first { $0.presetName == presetName }
    }

    public func open(_ version: InstalledVersion) throws -> Bible {
        try Bible(contentsOf: fileURL(for: version))
    }

    /// True when the catalog lists a newer build of this version.
    public func hasUpdate(_ version: InstalledVersion) -> Bool {
        guard version.modifyTime != 0, let preset = catalog.preset(named: version.presetName) else { return false }
        return preset.modifyTime > version.modifyTime
    }

    public func remove(_ version: InstalledVersion) {
        try? FileManager.default.removeItem(at: fileURL(for: version))
        installed.removeAll { $0.presetName == version.presetName }
        saveManifest()
    }

    // MARK: Catalog

    /// Fetches the version list when the server has a newer one. Keeps the current list on failure.
    public func refreshCatalog() async throws {
        guard !isRefreshingCatalog else { return }
        isRefreshingCatalog = true
        defer { isRefreshingCatalog = false }
        guard let (fresh, modifyTime) = try await client.fetchCatalog(ifNewerThan: catalogModifyTime) else { return }
        baseCatalog = fresh
        catalogModifyTime = modifyTime
        if let data = try? JSONEncoder().encode(CachedCatalog(modifyTime: modifyTime, catalog: fresh)) {
            try? data.write(to: directory.appending(path: "catalog.json"), options: .atomic)
        }
    }

    // MARK: Downloads

    /// Starts downloading a preset (or re-downloading it as an update). Progress is in `downloads`.
    public func download(_ preset: VersionPreset) {
        guard tasks[preset.presetName] == nil else { return }
        downloads[preset.presetName] = .downloading(progress: nil)
        tasks[preset.presetName] = Task { [weak self] in
            guard let self else { return }
            do {
                let data = try await self.fetch(preset)
                self.downloads[preset.presetName] = .installing
                let version = try await Self.install(data, preset: preset, directory: self.directory)
                self.installed.removeAll { $0.presetName == version.presetName }
                self.installed.append(version)
                self.saveManifest()
                self.downloads[preset.presetName] = nil
            } catch is CancellationError {
                self.downloads[preset.presetName] = nil
            } catch {
                self.downloads[preset.presetName] = .failed(error.localizedDescription)
            }
            self.tasks[preset.presetName] = nil
        }
    }

    public func cancelDownload(_ presetName: String) {
        tasks[presetName]?.cancel()
    }

    public func clearFailure(_ presetName: String) {
        if case .failed = downloads[presetName] { downloads[presetName] = nil }
    }

    private func fetch(_ preset: VersionPreset) async throws -> Data {
        var request = URLRequest(url: client.downloadURL(for: preset.presetName))
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        let name = preset.presetName
        let file = try await Self.download(request, session: client.session) { [weak self] fraction in
            Task { @MainActor in
                if case .downloading = self?.downloads[name] {
                    self?.downloads[name] = .downloading(progress: fraction)
                }
            }
        }
        defer { try? FileManager.default.removeItem(at: file) }
        return try Data(contentsOf: file)
    }

    /// Downloads to a temporary file, reporting progress from the task's `Progress`.
    private nonisolated static func download(
        _ request: URLRequest,
        session: URLSession,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let box = TaskBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, any Error>) in
                let task = session.downloadTask(with: request) { location, response, error in
                    if let error {
                        continuation.resume(throwing: (error as? URLError)?.code == .cancelled ? CancellationError() : error)
                        return
                    }
                    if let http = response as? HTTPURLResponse, !(200 ..< 300).contains(http.statusCode) {
                        continuation.resume(throwing: CatalogError.http(http.statusCode))
                        return
                    }
                    guard let location else {
                        continuation.resume(throwing: URLError(.cannotOpenFile))
                        return
                    }
                    // The system deletes `location` when this handler returns, so move it first.
                    let kept = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
                    do {
                        try FileManager.default.moveItem(at: location, to: kept)
                        continuation.resume(returning: kept)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
                box.observation = task.progress.observe(\.fractionCompleted) { p, _ in
                    if p.totalUnitCount > 0 { progress(p.fractionCompleted) }
                }
                box.task = task
                task.resume()
            }
        } onCancel: {
            box.task?.cancel()
        }
    }

    /// Decompresses, validates and stores the file off the main actor.
    @concurrent
    private static func install(_ data: Data, preset: VersionPreset, directory: URL) async throws -> InstalledVersion {
        let yes: Data
        let bible: Bible
        do {
            yes = try Gzip.decompressIfNeeded(data)
            bible = try Bible(data: yes)
        } catch {
            throw CatalogError.invalidFile(error.localizedDescription)
        }
        let filename = preset.presetName.replacingOccurrences(of: "/", with: "_") + ".yes"
        try yes.write(to: directory.appending(path: filename), options: .atomic)
        return InstalledVersion(
            presetName: preset.presetName,
            shortName: bible.info.shortName ?? preset.shortName,
            longName: bible.info.longName ?? preset.longName,
            locale: bible.info.locale ?? preset.locale,
            modifyTime: preset.modifyTime,
            filename: filename,
            installedAt: .now
        )
    }

    // MARK: Persistence

    private final class TaskBox: @unchecked Sendable {
        var task: URLSessionDownloadTask?
        var observation: NSKeyValueObservation?
    }

    private struct CachedCatalog: Codable {
        let modifyTime: Int
        let catalog: VersionCatalog
    }

    private var manifestURL: URL { directory.appending(path: "installed.json") }

    private func loadManifest() {
        guard let data = try? Data(contentsOf: manifestURL),
              let list = try? JSONDecoder().decode([InstalledVersion].self, from: data) else { return }
        installed = list.filter { FileManager.default.fileExists(atPath: fileURL(for: $0).path) }
    }

    private func saveManifest() {
        guard let data = try? JSONEncoder().encode(installed) else { return }
        try? data.write(to: manifestURL, options: .atomic)
    }

    private func loadCachedCatalog() {
        guard let data = try? Data(contentsOf: directory.appending(path: "catalog.json")),
              let cached = try? JSONDecoder().decode(CachedCatalog.self, from: data),
              !cached.catalog.presets.isEmpty else { return }
        baseCatalog = cached.catalog
        catalogModifyTime = cached.modifyTime
    }
}
