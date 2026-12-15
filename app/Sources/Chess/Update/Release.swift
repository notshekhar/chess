import Foundation

/// Where this app's releases come from: the same GitHub release and zip that
/// install.sh downloads, so the app and the installer always agree.
struct UpdateSource {
    let repo: String
    let asset: String
    let bundleID: String

    static let app = UpdateSource(repo: "notshekhar/chess", asset: "Chess-macos.zip", bundleID: "app.chess.board")
}

/// A published release: its version and the API links of its zip and checksum.
struct Release: Equatable {
    let version: AppVersion
    let tag: String
    let zip: URL
    let checksum: URL
    let notes: String
    let page: URL?

    /// Reads GitHub's `releases/latest` JSON. Nil when the release lacks the zip
    /// or its `.sha256` — the app never installs something it can't check.
    static func parse(_ data: Data, asset: String) -> Release? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let version = AppVersion(tag),
              let assets = json["assets"] as? [[String: Any]] else { return nil }
        func apiURL(_ name: String) -> URL? {
            assets.first { $0["name"] as? String == name }.flatMap { ($0["url"] as? String).flatMap(URL.init(string:)) }
        }
        guard let zip = apiURL(asset), let checksum = apiURL(asset + ".sha256") else { return nil }
        return Release(version: version, tag: tag, zip: zip, checksum: checksum,
                       notes: (json["body"] as? String) ?? "",
                       page: (json["html_url"] as? String).flatMap(URL.init(string:)))
    }
}

/// A dotted version like `1.0.17` (a leading `v` is fine), compared number by number.
struct AppVersion: Comparable, CustomStringConvertible {
    let parts: [Int]

    init?(_ text: String) {
        let trimmed = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let parts = trimmed.split(separator: ".").map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        self.parts = parts.compactMap { $0 }
    }

    /// The running app's version, stamped into Info.plist from the release tag.
    static var current: AppVersion? {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).flatMap(AppVersion.init)
    }

    static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0, y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }

    var description: String { parts.map(String.init).joined(separator: ".") }
}
