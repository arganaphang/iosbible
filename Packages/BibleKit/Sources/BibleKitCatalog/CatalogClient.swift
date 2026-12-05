import Foundation

/// A downloadable Bible version from the Alkitab version list.
public struct VersionPreset: Codable, Hashable, Sendable, Identifiable {
    public let locale: String
    public let presetName: String
    public let shortName: String?
    public let longName: String
    public let description: String?
    /// Unix seconds; a newer value than the installed copy means an update is available.
    public let modifyTime: Int
    public let groupOrder: Int
    public let hidden: Bool?

    public var id: String { presetName }

    enum CodingKeys: String, CodingKey {
        case locale, shortName, longName, description, modifyTime, hidden
        case presetName = "preset_name"
        case groupOrder = "group_order"
    }

    public init(locale: String, presetName: String, shortName: String?, longName: String,
                description: String?, modifyTime: Int, groupOrder: Int, hidden: Bool? = nil) {
        self.locale = locale
        self.presetName = presetName
        self.shortName = shortName
        self.longName = longName
        self.description = description
        self.modifyTime = modifyTime
        self.groupOrder = groupOrder
        self.hidden = hidden
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        locale = try c.decode(String.self, forKey: .locale)
        presetName = try c.decode(String.self, forKey: .presetName)
        shortName = try c.decodeIfPresent(String.self, forKey: .shortName)
        longName = try c.decode(String.self, forKey: .longName)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        modifyTime = try c.decodeIfPresent(Int.self, forKey: .modifyTime) ?? 0
        groupOrder = try c.decodeIfPresent(Int.self, forKey: .groupOrder) ?? 0
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden)
    }
}

/// The full version list (upstream `VersionConfigJson`).
public struct VersionCatalog: Codable, Hashable, Sendable {
    public let presets: [VersionPreset]
    /// Locale code → display name, for locales whose name is not obvious.
    public let localeDisplay: [String: String]?
    /// Group order (as string) → section title, e.g. "5" → "Disarankan / Recommended".
    public let groupOrderDisplay: [String: String]?

    public init(presets: [VersionPreset], localeDisplay: [String: String]? = nil, groupOrderDisplay: [String: String]? = nil) {
        self.presets = presets
        self.localeDisplay = localeDisplay
        self.groupOrderDisplay = groupOrderDisplay
    }

    public static let empty = VersionCatalog(presets: [])

    enum CodingKeys: String, CodingKey {
        case presets
        case localeDisplay = "locale_display"
        case groupOrderDisplay = "group_order_display"
    }

    /// Presets that are meant to be listed.
    public var visiblePresets: [VersionPreset] { presets.filter { $0.hidden != true } }

    public func preset(named name: String) -> VersionPreset? { presets.first { $0.presetName == name } }

    public func groupTitle(for order: Int) -> String? { groupOrderDisplay?[String(order)] }

    /// A copy that also lists `extra` presets the list does not already have.
    public func adding(_ extra: [VersionPreset]) -> VersionCatalog {
        let known = Set(presets.map(\.presetName))
        let missing = extra.filter { !known.contains($0.presetName) }
        guard !missing.isEmpty else { return self }
        return VersionCatalog(presets: missing + presets, localeDisplay: localeDisplay, groupOrderDisplay: groupOrderDisplay)
    }

    /// The list shipped inside this package, used until a fresh one is fetched.
    public static let bundled: VersionCatalog = {
        guard let url = Bundle.module.url(forResource: "version_config", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(VersionCatalog.self, from: data)
        else { return VersionCatalog(presets: [], localeDisplay: nil, groupOrderDisplay: nil) }
        return catalog
    }()
}

/// Fetches the version list and builds download URLs, using the same server as Alkitab for Android.
public struct CatalogClient: Sendable {
    public var serverHost: URL
    /// Sent as `packageName`; the server picks which list to return from it.
    public var packageName: String
    public var session: URLSession

    public init(serverHost: URL = URL(string: "https://api.alkitab.app")!,
                packageName: String = "yuku.alkitab",
                session: URLSession = .shared) {
        self.serverHost = serverHost
        self.packageName = packageName
        self.session = session
    }

    struct ModifyTimeResponse: Decodable {
        let success: Bool
        let modifyTime: Int?
        let downloadUrl: String?
        let message: String?
    }

    /// Returns the latest list, or nil when the server's list is not newer than `knownModifyTime`.
    public func fetchCatalog(ifNewerThan knownModifyTime: Int = 0) async throws -> (catalog: VersionCatalog, modifyTime: Int)? {
        var components = URLComponents(url: serverHost.appending(path: "versions/list_modify_time"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "packageName", value: packageName)]
        let (data, _) = try await session.data(from: components.url!)
        let info = try JSONDecoder().decode(ModifyTimeResponse.self, from: data)
        guard info.success, let modifyTime = info.modifyTime, let listURL = info.downloadUrl.flatMap(URL.init(string:)) else {
            throw CatalogError.server(info.message ?? "The version list is unavailable.")
        }
        if knownModifyTime != 0, knownModifyTime >= modifyTime { return nil }
        let (listData, _) = try await session.data(from: listURL)
        let catalog = try JSONDecoder().decode(VersionCatalog.self, from: listData)
        guard !catalog.presets.isEmpty else { throw CatalogError.server("The version list is empty.") }
        return (catalog, modifyTime)
    }

    /// Where a preset's `.yes` (served gzip-compressed) is downloaded from.
    public func downloadURL(for presetName: String) -> URL {
        var components = URLComponents(url: serverHost.appending(path: "versions/get_yes"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "preset_name", value: presetName)]
        return components.url!
    }
}

public enum CatalogError: LocalizedError, Sendable {
    case server(String)
    case http(Int)
    case invalidFile(String)

    public var errorDescription: String? {
        switch self {
        case .server(let message): message
        case .http(let code): "The server answered with status \(code)."
        case .invalidFile(let detail): "The downloaded file is not a usable Bible: \(detail)"
        }
    }
}
