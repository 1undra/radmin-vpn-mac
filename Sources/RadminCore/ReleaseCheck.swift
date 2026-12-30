// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Newest release offered by the project's GitHub page.
public struct ReleaseCheck: Equatable, Sendable {
    public let version: String
    public let page: URL

    /// Pre-releases count, since every community build is published as one.
    public static func newer(than current: String, in data: Data, repository: String) -> ReleaseCheck? {
        guard let installed = numbers(current),
              let releases = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        return releases.compactMap { release -> (parts: [Int], check: ReleaseCheck)? in
            guard release["draft"] as? Bool != true, let tag = release["tag_name"] as? String,
                  let link = release["html_url"] as? String, link.hasPrefix("https://github.com/\(repository)/releases/"),
                  let page = URL(string: link) else { return nil }
            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            guard let parts = numbers(version), installed.lexicographicallyPrecedes(parts) else { return nil }
            return (parts, ReleaseCheck(version: version, page: page))
        }.max { $0.parts.lexicographicallyPrecedes($1.parts) }?.check
    }
    private static func numbers(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard (1...4).contains(parts.count), parts.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        return parts.compactMap { $0 } + Array(repeating: 0, count: 4 - parts.count)
    }
}
